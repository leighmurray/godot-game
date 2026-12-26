"""Generates the game's 3D models with Blender and exports them as glTF.

Run with Blender's Python module:  pip install bpy && python tools/build_models.py
The exported .glb files in assets/ are committed, so the web build does not need Blender.
Blender is Z-up; the glTF exporter converts to Godot's Y-up.
"""
import math
import os

import bpy

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")


def material(name, rgb, metallic=0.0, roughness=0.5, glow=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = glow
    return m


def shade(obj, mat, smooth):
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    return obj


def export(name):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_apply=True)


def build_crystal():
    """A dark faceted gem with glowing edges, centred on the origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = material("CrystalBody", (0.35, 0.3, 0.02), metallic=0.6, roughness=0.1, glow=0.35)
    edges = material("CrystalEdges", (1.0, 0.9, 0.25), glow=1.0)
    for mat, wire in ((body, False), (edges, True)):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=3, radius=0.36)
        gem = bpy.context.object
        gem.scale = (1, 1, 1.5)
        bpy.ops.object.transform_apply(scale=True)
        if wire:
            mod = gem.modifiers.new("Edges", "WIREFRAME")
            mod.thickness = 0.045
            mod.offset = 0.0
        shade(gem, mat, smooth=False)
    export("crystal.glb")


def build_gate():
    """The finish gate: two glowing rings to roll through, standing on the origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, rgb, major, minor in (("GateOuter", (0.1, 1.0, 0.85), 1.75, 0.09),
                                    ("GateInner", (1.0, 1.0, 1.0), 1.52, 0.04)):
        bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=64,
                                         minor_segments=10, location=(0, 0, 1.6), rotation=(math.pi / 2, 0, 0))
        shade(bpy.context.object, material(name, rgb, glow=1.0), smooth=True)
    export("gate.glb")


if __name__ == "__main__":
    build_crystal()
    build_gate()
