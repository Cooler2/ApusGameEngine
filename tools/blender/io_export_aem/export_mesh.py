"""Extract evaluated geometry in right-handed Z-up game coordinates."""

from collections import defaultdict
from math import isfinite
from struct import pack, unpack
import os
import re
from pathlib import Path, PureWindowsPath
from tempfile import TemporaryDirectory

from .materials import read_material
from .writer import MAX_POSITION, Mesh, write_aem


def hierarchy(root):
    return [root, *root.children_recursive]


def selection(context):
    roots = [o for o in context.selected_objects if o.type in {"EMPTY", "MESH"}]
    if len(roots) == 1 and roots[0].type == "EMPTY":
        return mesh_objects(hierarchy(roots[0])), roots[0]
    meshes = mesh_objects(roots)
    if len(roots) == 1:
        return meshes, roots[0]
    # Selecting the parent along with its children should keep the same pivot.
    parents = {o.parent for o in meshes}
    if len(parents) == 1 and all(o.type == "MESH" or o in parents for o in roots):
        return meshes, parents.pop()
    return meshes, None


def export_frame(root, depsgraph):
    if root is None:
        return None
    if depsgraph.objects.get(root.name) is None:
        raise ValueError(f"{root.name}: include the origin in the active View Layer")
    world = root.evaluated_get(depsgraph).matrix_world
    # Remove only the rigid pose. Keep scale, shear and reflections in geometry.
    if not isfinite(world.determinant()) or world.determinant() == 0:
        raise ValueError(f"{root.name}: invalid origin transform")
    location, rotation, _ = world.decompose()
    frame = rotation.inverted().to_matrix().to_4x4()
    frame.translation = -(frame.to_3x3() @ location)
    return frame


def selected_levels(context, use_lod_collections, space):
    if not use_lod_collections:
        meshes, root = selection(context)
        return [(0.0, meshes)], resolve_root(context, space, root)

    numbered = {}
    for collection in context.scene.collection.children:
        match = re.fullmatch(r"LOD(0|[1-9][0-9]*)", collection.name)
        if match:
            numbered[int(match[1])] = collection
    if not numbered or sorted(numbered) != list(range(len(numbered))):
        raise ValueError("Create contiguous scene-root collections named LOD0, LOD1, and so on")
    levels = []
    previous = 2.0
    for index in range(len(numbered)):
        collection = numbered[index]
        default = 0.0 if index == len(numbered) - 1 else 0.5 ** (index + 1)
        threshold = collection.get("aem_min_screen_height", default)
        if not isinstance(threshold, (float, int)) or not 0 <= threshold <= 1:
            raise ValueError(f"{collection.name}: aem_min_screen_height must be a number in [0, 1]")
        threshold = unpack("<f", pack("<f", threshold))[0]
        if threshold >= previous or (index == len(numbered) - 1 and threshold != 0):
            raise ValueError("LOD thresholds must strictly descend to zero")
        objects = mesh_objects(collection.all_objects)
        if not objects:
            raise ValueError(f"{collection.name}: no mesh objects")
        levels.append((threshold, objects))
        previous = threshold
    return levels, resolve_root(context, space, None)


def resolve_root(context, space, auto_root):
    if space == "AUTO":
        return auto_root
    if space == "WORLD":
        return None
    if space != "LOCAL" or context.active_object is None:
        raise ValueError("Local coordinates require an active object")
    return context.active_object


def mesh_objects(objects):
    return sorted({obj for obj in objects if obj.type == "MESH"}, key=lambda obj: obj.name_full)


def finite(values, label):
    values = tuple(values)
    if not all(isfinite(value) for value in values):
        raise ValueError(f"Non-finite {label}")
    return values


def unit_normal(value, label):
    normalized = value.normalized()
    if not isfinite(normalized.length_squared) or normalized.length_squared == 0:
        raise ValueError(f"Invalid {label}")
    return normalized


def quantize_rgba(value):
    return tuple(round(255 * min(1.0, max(0.0, component))) for component in finite(value, "color"))


def color_attribute(mesh, materials, export_colors, warn):
    """Choose the color attribute exported as vertex colors, or None."""
    used = {info.color_attribute for info in materials if info.color_attribute is not None}
    if not export_colors:
        if used:
            warn("a material uses vertex colors, but Vertex Colors is off in the export settings")
        return None
    attributes = mesh.color_attributes
    names = {name or attributes.default_color_name or attributes.active_color_name for name in used}
    if len(names) > 1:
        raise ValueError(f"materials use different color attributes {sorted(names)}; AEM stores one per mesh")
    name = names.pop() if names else attributes.default_color_name or attributes.active_color_name
    if not name:
        return None
    attribute = attributes.get(name)
    if attribute is None:
        if used:
            raise ValueError(f"a material uses missing color attribute {name}")
        return None
    return attribute


def mesh_attributes(mesh, material_by_face):
    active_uv = mesh.uv_layers.active
    uv0_name = active_uv.name if active_uv is not None else ""
    uv1_name = next((layer.name for layer in mesh.uv_layers if layer.name != uv0_name), "")
    needs_tangents = any(
        role == "normal" for info in material_by_face.values() for role, _ in info.hints
    )
    if needs_tangents and not uv0_name:
        raise ValueError("A normal map requires an active UV layer")
    has_ngons = any(len(polygon.vertices) > 4 for polygon in mesh.polygons)
    if needs_tangents and has_ngons:
        raise ValueError("Add a Triangulate modifier before exporting a normal-mapped mesh with n-gons")
    has_tangents = bool(uv0_name) and not has_ngons
    if has_tangents:
        mesh.calc_tangents(uvmap=uv0_name)
    # calc_tangents can reallocate the corner attributes, invalidating previous layer handles.
    return mesh.uv_layers.get(uv0_name), mesh.uv_layers.get(uv1_name), has_tangents


def export_geometry(obj, depsgraph, scale, add_binding, options):
    if depsgraph.objects.get(obj.name) is None:
        raise ValueError(f"{obj.name}: include the object in the active View Layer before exporting")
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh(preserve_all_data_layers=True, depsgraph=depsgraph)
    try:
        return gather_geometry(evaluated, mesh, scale, add_binding, options)
    except (ValueError, RuntimeError, OverflowError) as exc:
        raise ValueError(f"{obj.name}: {exc}") from exc
    finally:
        evaluated.to_mesh_clear()


def gather_geometry(obj, mesh, scale, add_binding, options):
    skin = options.skin_groups.get(obj.name)
    matrix = obj.matrix_world
    if options.frame is not None:
        matrix = options.frame @ matrix
    linear = matrix.to_3x3()
    determinant = linear.determinant()
    if not isfinite(determinant) or determinant == 0:
        raise ValueError("Cannot export a non-finite or singular transform")
    mirrored = determinant < 0
    normal_matrix = linear.inverted().transposed()
    mesh.calc_loop_triangles()
    if not mesh.loop_triangles:
        raise ValueError("No triangles after evaluating modifiers")

    material_by_face = {}
    for mat_index in sorted({triangle.material_index for triangle in mesh.loop_triangles}):
        if mat_index < len(obj.material_slots):
            material = obj.material_slots[mat_index].material
        else:
            material = mesh.materials[mat_index] if mat_index < len(mesh.materials) else None
        material_by_face[mat_index] = read_material(
            material, options.export_dir, options.warn, options.double_sided)
    uv0, uv1, has_tangents = mesh_attributes(mesh, material_by_face)
    # Chosen after calc_tangents, which can reallocate the attribute handles.
    color = color_attribute(mesh, material_by_face.values(), options.export_colors,
                            lambda text: options.warn(f"{obj.name}: {text}"))
    binding_indices = {index: add_binding(info) for index, info in material_by_face.items()}

    result = Mesh(obj.name_full)
    pooled = {}
    groups = defaultdict(list)
    for triangle in mesh.loop_triangles:
        binding = binding_indices[triangle.material_index]
        loops = triangle.loops
        if mirrored:
            loops = (loops[0], loops[2], loops[1])
        for loop_index in loops:
            loop = mesh.loops[loop_index]
            position = finite((matrix @ mesh.vertices[loop.vertex_index].co) * scale, "position")
            if any(abs(component) > MAX_POSITION for component in position):
                raise ValueError("Position exceeds the AEM bounds limit")
            normal = unit_normal(normal_matrix @ mesh.corner_normals[loop_index].vector, "corner normal")
            uvs = []
            for layer in (uv0, uv1):
                if layer is not None:
                    u, v = layer.uv[loop_index].vector
                    uvs.append(finite((u, 1 - v), "UV"))
            tangent = ()
            if has_tangents:
                direction = linear @ loop.tangent
                direction -= normal * direction.dot(normal)
                if direction.length_squared == 0:
                    direction = normal.orthogonal()
                direction = unit_normal(direction, "corner tangent")
                # Blender uses cross(N,T). The engine uses cross(T,N)
                # with reversed V, so only a spatial mirror changes the sign.
                sign = -1 if loop.bitangent_sign < 0 else 1
                tangent = (*direction, -sign if mirrored else sign)
            rgba = ()
            if color is not None:
                index = loop.vertex_index if color.domain == "POINT" else loop_index
                # sRGB-encoded RGB with linear alpha, as Blender displays the attribute.
                rgba = quantize_rgba(color.data[index].color_srgb)
            influences = ()
            if skin is not None:
                influences = vertex_weights(mesh.vertices[loop.vertex_index], skin)
            key = (position, tuple(normal), tuple(uvs), tangent, rgba, influences)
            index = pooled.get(key)
            if index is None:
                index = len(result.positions)
                pooled[key] = index
                result.positions.append(position)
                if influences:
                    result.skin.append(influences)
                result.normals.append(tuple(normal))
                if uv0 is not None:
                    result.uv0.append(uvs[0])
                if uv1 is not None:
                    result.uv1.append(uvs[1])
                if has_tangents:
                    result.tangents.append(tangent)
                if color is not None:
                    result.colors.append(rgba)
            groups[binding].append(index)
    for binding, indices in sorted(groups.items()):
        result.parts.append((len(result.indices), len(indices), binding))
        result.indices.extend(indices)
    return result


class ExportOptions:
    def __init__(self, filepath, export_colors, double_sided):
        self.export_dir = os.path.dirname(os.path.abspath(filepath))
        self.export_colors = export_colors
        self.double_sided = double_sided
        self.warnings = []
        self.frame = None
        self.skin_groups = {}

    def warn(self, text):
        if text not in self.warnings:
            self.warnings.append(text)


def export_aem(context, filepath, use_lod_collections=False, units_per_meter=1.0, export_colors=True,
               double_sided=False, space="WORLD", export_skin=False):
    """Write the selected objects or LOD collections. Returns the list of warnings."""
    if context.mode != "OBJECT":
        raise ValueError("Switch to Object Mode before exporting")
    levels, root = selected_levels(context, use_lod_collections, space)
    if not export_skin:
        return write_asset(context, filepath, levels, root, units_per_meter, export_colors, double_sided)
    rig = None
    groups = {}
    for _, objects in levels:
        for obj in objects:
            mods = [m for m in obj.modifiers if m.show_viewport]
            if not any(m.type == "ARMATURE" for m in mods):
                if obj.parent_type == "BONE":
                    raise ValueError(f"{obj.name}: use vertex groups instead of bone parenting")
                continue
            mod = mods[-1]
            if (mod.type != "ARMATURE" or not mod.object or any(m.type == "ARMATURE" for m in mods[:-1])
                    or mod.use_deform_preserve_volume or mod.use_bone_envelopes or mod.vertex_group
                    or not mod.use_vertex_groups or mod.use_multi_modifier):
                raise ValueError(f"{obj.name}: expected a final linear Armature modifier with vertex groups")
            if rig is not None and rig != mod.object:
                raise ValueError("Select meshes of a single armature")
            rig = mod.object
            groups[obj.name] = obj.vertex_groups
    if not rig or not 1 <= len(rig.data.bones) <= 256:
        raise ValueError("Expected one armature with 1 to 256 bones")
    previous = rig.data.pose_position
    try:
        rig.data.pose_position = "REST"
        context.view_layer.update()
        return write_asset(context, filepath, levels, root, units_per_meter, export_colors, double_sided,
                           skeleton=(rig, groups))
    finally:
        rig.data.pose_position = previous
        context.view_layer.update()


def vertex_weights(vertex, groups):
    pairs = [(groups[g.group], g.weight) for g in vertex.groups if g.group in groups and g.weight > 0]
    if not 1 <= len(pairs) <= 4:
        raise ValueError(f"Vertex {vertex.index} needs 1 to 4 deform weights")
    total = sum(w for _, w in pairs)
    pairs += [(0, 0)] * (4 - len(pairs))
    return tuple(i for i, _ in pairs), finite((w / total for _, w in pairs), "weights")


def export_bones(rig, groups, options, scale):
    world = rig.matrix_world
    if options.frame is not None:
        world = options.frame @ world
    bones = []
    indices = {}
    for bone in rig.data.bones:
        matrix = world @ bone.matrix_local
        axes = matrix.to_3x3()
        if (not axes.is_orthogonal or axes.determinant() < 0
                or any(abs(axis.length - 1) > 1e-5 for axis in axes.col)):
            raise ValueError("Apply armature scale and remove reflections before exporting")
        matrix.translation *= scale
        indices[bone.name] = len(bones)
        parent = indices[bone.parent.name] if bone.parent else -1
        bones.append((bone.name, parent, finite((matrix[r][c] for c in range(4) for r in range(3)), "bind")))
    for name, vertex_groups in groups.items():
        options.skin_groups[name] = {g.index: indices[g.name] for g in vertex_groups
                                     if g.name in indices and rig.data.bones[g.name].use_deform}
    return bones


def write_asset(context, filepath, levels, root, units_per_meter, export_colors, double_sided,
                staging_path=None, skeleton=None):
    if not levels[0][1]:
        raise ValueError("Select at least one mesh object")
    scale = units_per_meter * context.scene.unit_settings.scale_length
    if not isfinite(scale) or scale <= 0:
        raise ValueError("Game units per metre must be finite and positive")
    depsgraph = context.evaluated_depsgraph_get()
    options = ExportOptions(filepath, export_colors, double_sided)
    options.frame = export_frame(root, depsgraph)
    bones = export_bones(*skeleton, options, scale) if skeleton else None
    slots = {}
    bindings = {}

    def add_binding(info):
        slot_index = slots.setdefault(info.slot, len(slots))
        key = (slot_index, info.hints, info.params)
        return bindings.setdefault(key, len(bindings))

    meshes = []
    object_nodes = {}
    lods = []
    for threshold, objects in levels:
        nodes = []
        for obj in objects:
            index = object_nodes.get(obj)
            if index is None:
                index = len(meshes)
                meshes.append(export_geometry(obj, depsgraph, scale, add_binding, options))
                object_nodes[obj] = index
            nodes.append(index)
        lods.append((threshold, nodes))
    write_aem(staging_path or filepath, meshes, slots, bindings, lods, bones)
    return options.warnings


def batch_targets(context, directory, overwrite):
    targets = {}
    for root in context.scene.objects:
        if "aem_export" not in root:
            continue
        name = root["aem_export"]
        if (root.type not in {"EMPTY", "MESH"} or not isinstance(name, str)
                or not name.strip(" .") or name != name.strip() or name.endswith(".")
                or re.search(r'[<>:"/\\|?*\x00-\x1f]', name) or PureWindowsPath(name).is_reserved()):
            raise ValueError(f"{root.name}: set aem_export to a file name on a Mesh or Empty")
        filename = name if name.lower().endswith(".aem") else name + ".aem"
        path = directory / filename
        if filename.casefold() in targets:
            raise ValueError(f"Duplicate aem_export target: {filename}")
        if path.is_symlink() or (path.exists() and (not overwrite or not path.is_file())):
            raise ValueError(f"Cannot overwrite {path}")
        targets[filename.casefold()] = (root, path)
    if not targets:
        raise ValueError("Set the aem_export string property on at least one Mesh or Empty")
    return targets.values()


def export_batch(context, directory, units_per_meter=1.0, export_colors=True, double_sided=False,
                 overwrite=False):
    if context.mode != "OBJECT":
        raise ValueError("Switch to Object Mode before exporting")
    if not directory or not Path(directory).is_dir():
        raise ValueError("Choose an existing export directory")
    targets = batch_targets(context, Path(directory), overwrite)
    warnings = []
    # Validate all assets before replacing any output. Resolve maps against the final folder.
    with TemporaryDirectory(dir=directory, prefix=".aem-") as stage:
        for root, path in targets:
            try:
                messages = write_asset(context, path, [(0.0, mesh_objects(hierarchy(root)))], root,
                                       units_per_meter, export_colors, double_sided, Path(stage) / path.name)
            except ValueError as exc:
                raise ValueError(f"{root.name}: {exc}") from exc
            warnings.extend(f"{path.name}: {message}" for message in messages)
        for _, path in targets:
            source = Path(stage) / path.name
            if overwrite:
                os.replace(source, path)
            elif os.name == "nt":
                os.rename(source, path)
            else:
                os.link(source, path)
    return len(targets), warnings
