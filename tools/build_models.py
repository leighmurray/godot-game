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
    """A glowing amber gem with bright edges, centred on the origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = material("CrystalBody", (1.0, 0.5, 0.02), roughness=0.15, glow=0.75)
    edges = material("CrystalEdges", (1.0, 0.95, 0.55), glow=1.0)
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


def rounded_box(size, location, mat, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=True, scale=True)
    mod = obj.modifiers.new("Round", "BEVEL")
    mod.width = bevel
    mod.segments = 4
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return shade(obj, mat, smooth=True)


def join(objs, name, pivot=(0, 0, 0)):
    """Joins parts that were modelled around the origin, then hangs them from a pivot point."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = name
    objs[0].location = pivot
    return objs[0]


def build_robot():
    """Zip, the robot who runs inside the ball. It faces +Y (Godot's forward) and fits a 0.45 radius.
    The arms and legs are separate parts with their pivots at the joints, so main.gd can swing them."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    shell = material("Shell", (0.85, 0.88, 1.0), roughness=0.3, glow=0.12)
    dark = material("Joint", (0.05, 0.05, 0.12), metallic=0.5, roughness=0.3)
    cyan = material("Cyan", (0.1, 0.95, 1.0), glow=1.0)
    pink = material("Pink", (1.0, 0.12, 0.55), glow=1.0)

    parts = [rounded_box((0.25, 0.19, 0.2), (0, 0, -0.1), shell, 0.06),
             rounded_box((0.16, 0.08, 0.13), (0, -0.12, -0.09), dark, 0.025),       # backpack
             rounded_box((0.10, 0.02, 0.07), (0, -0.165, -0.09), pink, 0.008),
             rounded_box((0.40, 0.29, 0.25), (0, 0, 0.13), shell, 0.095),           # head
             rounded_box((0.30, 0.03, 0.14), (0, 0.14, 0.13), dark, 0.012),         # visor
             rounded_box((0.41, 0.05, 0.03), (0, -0.03, 0.13), cyan, 0.01)]         # headband light
    for x in (-0.075, 0.075):
        parts.append(rounded_box((0.045, 0.02, 0.075), (x, 0.158, 0.135), cyan, 0.008))       # eyes
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.013, depth=0.12, location=(x * 1.4, 0, 0.30))
        parts.append(shade(bpy.context.object, dark, smooth=True))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.036, location=(x * 1.4, 0, 0.37))
        parts.append(shade(bpy.context.object, pink, smooth=True))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True)
    join(parts, "Body")
    for side, x in (("L", -1), ("R", 1)):
        join([rounded_box((0.075, 0.075, 0.15), (0, 0, -0.07), dark, 0.03),
              rounded_box((0.10, 0.15, 0.06), (0, 0.025, -0.165), cyan, 0.025)], "Leg" + side, (x * 0.075, 0, -0.18))
        join([rounded_box((0.065, 0.065, 0.16), (0, 0, -0.07), dark, 0.028),
              rounded_box((0.085, 0.085, 0.07), (0, 0, -0.16), shell, 0.03)], "Arm" + side, (x * 0.165, 0, -0.03))
    export("robot.glb")


def build_bumper():
    """A pinball bumper, standing on the origin."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    dark = material("BumperBody", (0.06, 0.05, 0.14), metallic=0.5, roughness=0.2)
    pink = material("BumperGlow", (1.0, 0.1, 0.5), glow=1.0)
    cyan = material("BumperTop", (0.15, 0.95, 1.0), glow=1.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.7, depth=0.95, location=(0, 0, 0.475))
    shade(bpy.context.object, dark, smooth=False)
    for z, major, minor, mat in ((0.12, 0.72, 0.05, pink), (0.5, 0.74, 0.09, pink), (0.95, 0.45, 0.05, cyan)):
        bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=40,
                                         minor_segments=10, location=(0, 0, z))
        shade(bpy.context.object, mat, smooth=True)
    export("bumper.glb")


if __name__ == "__main__":
    build_crystal()
    build_gate()
    build_robot()
    build_bumper()
