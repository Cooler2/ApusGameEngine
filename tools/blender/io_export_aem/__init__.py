"""Export Apus Engine assets from Blender."""
bl_info = {
    "name": "Apus Engine Mesh (.aem)",
    "author": "Apus Software",
    "version": (0, 3, 0),
    "blender": (4, 5, 0),
    "location": "File > Export > Apus Engine Mesh (.aem)",
    "category": "Import-Export",
}

import re

import bpy
from bpy_extras.io_utils import ExportHelper

from .export_mesh import export_aem, export_batch, selection


class AEMSettings:
    units_per_meter: bpy.props.FloatProperty(
        name="Game Units per Metre",
        description="Convert metres to world units",
        default=1.0,
        min=0.000001,
    )
    export_colors: bpy.props.BoolProperty(
        name="Vertex Colors",
        description="Export the color attribute. Materials that use it tint by it; "
                    "otherwise it is data for custom shaders",
        default=True,
    )
    use_double_sided: bpy.props.BoolProperty(
        name="Respect Double-Sided Surfaces",
        description="Mark materials with Backface Culling off as double-sided. "
                    "Otherwise every surface is exported as single-sided",
        default=False,
    )


class AEM_OT_export(AEMSettings, bpy.types.Operator, ExportHelper):
    """Export static or skinned meshes for the experimental AEM runtime."""

    bl_idname = "export_scene.aem"
    bl_label = "Export AEM"
    filename_ext = ".aem"

    filter_glob: bpy.props.StringProperty(default="*.aem", options={"HIDDEN"})
    export_skin: bpy.props.BoolProperty(
        name="Skeleton and weights (AEM 0.2)",
        description="Export one armature in rest position with linear vertex group weights",
        default=False,
    )
    use_lod_collections: bpy.props.BoolProperty(
        name="LOD Collections",
        description="Export scene-root collections named LOD0, LOD1, and so on",
        default=False,
    )
    space: bpy.props.EnumProperty(
        name="Coordinates",
        items=[
            ("AUTO", "Auto", "Use a single object, a shared parent, or the world for LODs and unrelated objects"),
            ("LOCAL", "Local", "Use the active object's origin and axes, keeping physical dimensions"),
            ("WORLD", "World", "Keep scene coordinates"),
        ],
        default="AUTO",
    )

    def invoke(self, context, event):
        # Default to exporting colors only when a mesh that can be exported has them.
        objects = set(selection(context)[0])
        for collection in context.scene.collection.children:
            if re.fullmatch(r"LOD[0-9]+", collection.name):
                objects.update(collection.all_objects)
        self.export_colors = any(obj.type == "MESH" and len(obj.data.color_attributes) > 0 for obj in objects)
        return ExportHelper.invoke(self, context, event)

    def execute(self, context):
        try:
            warnings = export_aem(
                context, self.filepath, self.use_lod_collections, self.units_per_meter, self.export_colors,
                self.use_double_sided, self.space, self.export_skin)
        except (ValueError, RuntimeError, OSError, OverflowError) as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        for warning in warnings:
            self.report({"WARNING"}, warning)
        return {"FINISHED"}


class AEM_OT_batch(AEMSettings, bpy.types.Operator):
    """Export each Mesh or Empty marked with aem_export and its descendants in its own frame"""

    bl_idname = "export_scene.aem_batch"
    bl_label = "Batch Export AEM"
    directory: bpy.props.StringProperty(subtype="DIR_PATH", options={"HIDDEN"})
    overwrite: bpy.props.BoolProperty(name="Overwrite Existing Files", default=False)

    def invoke(self, context, event):
        context.window_manager.fileselect_add(self)
        return {"RUNNING_MODAL"}

    def execute(self, context):
        try:
            count, warnings = export_batch(
                context, bpy.path.abspath(self.directory) if self.directory else "", self.units_per_meter, self.export_colors,
                self.use_double_sided, self.overwrite)
        except (ValueError, RuntimeError, OSError, OverflowError) as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        for warning in warnings:
            self.report({"WARNING"}, warning)
        self.report({"INFO"}, f"Exported {count} AEM assets")
        return {"FINISHED"}


def export_menu(self, _context):
    self.layout.operator(AEM_OT_export.bl_idname, text="Apus Engine Mesh (.aem)")
    self.layout.operator(AEM_OT_batch.bl_idname, text="Apus Engine Batch (.aem)")


def register():
    bpy.utils.register_class(AEM_OT_export)
    bpy.utils.register_class(AEM_OT_batch)
    bpy.types.TOPBAR_MT_file_export.append(export_menu)


def unregister():
    bpy.types.TOPBAR_MT_file_export.remove(export_menu)
    bpy.utils.unregister_class(AEM_OT_batch)
    bpy.utils.unregister_class(AEM_OT_export)
