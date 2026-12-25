"""Generates the game's 3D models with Blender and exports them as glTF.

Run with Blender's Python module:  pip install bpy && python tools/build_models.py
The exported .glb files in assets/ are committed, so the web build does not need Blender.
"""
import math
import os

import bpy

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")


def material(name, rgb, metallic=0.0, roughness=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return m


def finish(obj, mat, smooth=True):
    obj.data.materials.append(mat)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj


def build_rocket():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    white = material("Hull", (0.72, 0.72, 0.74), roughness=0.22)
    red = material("Trim", (0.8, 0.08, 0.06), metallic=0.6, roughness=0.25)
    dark = material("Engine", (0.55, 0.56, 0.6), metallic=1.0, roughness=0.3)
    glass = material("Window", (0.1, 0.45, 0.9), metallic=0.9, roughness=0.05)

    # Blender is Z-up; the glTF exporter converts to Godot's Y-up.
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.5, depth=1.8, location=(0, 0, 1.3))
    finish(bpy.context.object, white)
    bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=0.5, radius2=0.0, depth=0.9, location=(0, 0, 2.65))
    finish(bpy.context.object, red)
    bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=0.42, radius2=0.28, depth=0.35, location=(0, 0, 0.25))
    finish(bpy.context.object, dark)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.2, location=(0, -0.42, 1.7))
    bpy.context.object.scale = (1, 0.45, 1)
    finish(bpy.context.object, glass)
    for i in range(3):
        a = i * math.tau / 3
        bpy.ops.mesh.primitive_cube_add(size=1, location=(math.cos(a) * 0.62, math.sin(a) * 0.62, 0.7))
        fin = bpy.context.object
        fin.scale = (0.5, 0.06, 0.7)
        fin.rotation_euler = (0, 0, a)
        finish(fin, red, smooth=False)

    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "rocket.glb"), export_apply=True)


if __name__ == "__main__":
    build_rocket()
