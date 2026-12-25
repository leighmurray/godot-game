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
    """A faceted gem: a six-sided double pyramid, centred on the origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=2, radius=0.35)
    gem = bpy.context.object
    gem.scale = (1, 1, 1.6)
    shade(gem, material("Crystal", (0.15, 0.85, 0.95), metallic=0.4, roughness=0.08, glow=0.6), smooth=False)
    export("crystal.glb")


def build_gate():
    """The finish gate: an upright ring to roll through, standing on the origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    gold = material("Gate", (1.0, 0.72, 0.2), metallic=1.0, roughness=0.25, glow=0.25)
    bpy.ops.mesh.primitive_torus_add(major_radius=1.7, minor_radius=0.16, major_segments=48, minor_segments=12,
                                     location=(0, 0, 1.55), rotation=(math.pi / 2, 0, 0))
    shade(bpy.context.object, gold, smooth=True)
    export("gate.glb")


if __name__ == "__main__":
    build_crystal()
    build_gate()
