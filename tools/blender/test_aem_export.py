"""Run with blender -b --factory-startup --python-exit-code 1 -P tools/blender/test_aem_export.py."""

from pathlib import Path
from struct import unpack_from
import sys
from tempfile import TemporaryDirectory

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import io_export_aem as addon


def bounds(path):
    data = path.read_bytes()
    offset = unpack_from("<I", data, data.index(b"BBOX") + 4)[0]
    return tuple(round(x, 4) for x in unpack_from("<6f", data, offset))


def select(*objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def reject(directory, overwrite=False):
    try:
        addon.export_mesh.export_batch(bpy.context, directory, overwrite=overwrite)
    except ValueError:
        return
    raise AssertionError("Invalid batch accepted")


def check(directory):
    context = bpy.context
    scene = context.scene
    bpy.ops.object.empty_add(location=(10, 0, 0), rotation=(0, 0, 1.570796327))
    root = context.object
    root["aem_export"] = "assembly"
    parts = []
    for index in range(2):
        bpy.ops.mesh.primitive_cube_add()
        part = context.object
        part.parent = root
        part.location.x = index * 2
        part.scale = (-1, 2, 1)
        parts.append(part)
        level = bpy.data.collections.new(f"LOD{index}")
        scene.collection.children.link(level)
        level.objects.link(part)
    context.view_layer.update()
    path = directory / "single.aem"
    batch = directory / "assembly.aem"
    assert bpy.ops.export_scene.aem_batch(directory=str(directory)) == {"FINISHED"}
    assert bounds(batch) == (-1, -2, -1, 3, 2, 1)
    for selected in [(root,), parts, (root, *parts)]:
        select(*selected)
        assert bpy.ops.export_scene.aem(filepath=str(path)) == {"FINISHED"}
        assert path.read_bytes() == batch.read_bytes()
    select(root)
    addon.export_mesh.export_aem(context, str(path), True, space="AUTO")
    assert bounds(path) == (8, -1, -1, 12, 3, 1)
    assert b"LOD0" in path.read_bytes()
    addon.export_mesh.export_aem(context, str(path), True, space="LOCAL")
    assert bounds(path) == bounds(batch)
    select(parts[1])
    addon.export_mesh.export_aem(context, str(path), space="AUTO")
    assert bounds(path) == (-1, -2, -1, 1, 2, 1)
    reject(directory)
    parts[0]["aem_export"] = "ASSEMBLY.aem"
    reject(directory, True)
    parts[0]["aem_export"] = "../invalid"
    reject(directory, True)
    parts[0]["aem_export"] = "part"
    addon.export_mesh.export_batch(context, directory, overwrite=True)
    assert (directory / "part.aem").exists()


if __name__ == "__main__":
    addon.register()
    try:
        with TemporaryDirectory() as folder:
            check(Path(folder))
    finally:
        addon.unregister()
