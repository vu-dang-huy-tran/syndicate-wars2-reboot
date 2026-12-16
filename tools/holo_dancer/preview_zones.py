# preview_zones.py – Kontrollbild der Kleidungszonen aus holo_dancer.blend (EEVEE, Emission): Haut hell, Stoff dunkel,
# Säume gelb – genau die Schwelle, die holo_dancer.gdshader zieht. Aufruf:
#   blender -b <out>/holo_dancer.blend -P preview_zones.py -- <out_dir>
import bpy
import math
import os
import sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
bodies = sorted([o for o in bpy.data.objects if o.type == 'MESH'], key=lambda o: o.name)
body = bodies[0]

mat = bpy.data.materials.new("zones")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
attr = nt.nodes.new("ShaderNodeAttribute")
attr.attribute_name = "Zone"
sep = nt.nodes.new("ShaderNodeSeparateColor")
nt.links.new(attr.outputs["Color"], sep.inputs["Color"])
cmp_suit = nt.nodes.new("ShaderNodeMath")
cmp_suit.operation = 'GREATER_THAN'
cmp_suit.inputs[1].default_value = 0.5
nt.links.new(sep.outputs["Red"], cmp_suit.inputs[0])
sub = nt.nodes.new("ShaderNodeMath")
sub.operation = 'SUBTRACT'
sub.inputs[1].default_value = 0.5
nt.links.new(sep.outputs["Red"], sub.inputs[0])
ab = nt.nodes.new("ShaderNodeMath")
ab.operation = 'ABSOLUTE'
nt.links.new(sub.outputs[0], ab.inputs[0])
cmp_trim = nt.nodes.new("ShaderNodeMath")
cmp_trim.operation = 'LESS_THAN'
cmp_trim.inputs[1].default_value = 0.022
nt.links.new(ab.outputs[0], cmp_trim.inputs[0])
mix1 = nt.nodes.new("ShaderNodeMix")
mix1.data_type = 'RGBA'
mix1.inputs[6].default_value = (0.95, 0.65, 0.75, 1)   # Haut
mix1.inputs[7].default_value = (0.18, 0.05, 0.25, 1)   # Stoff
nt.links.new(cmp_suit.outputs[0], mix1.inputs[0])
mix2 = nt.nodes.new("ShaderNodeMix")
mix2.data_type = 'RGBA'
nt.links.new(mix1.outputs[2], mix2.inputs[6])
mix2.inputs[7].default_value = (1.0, 0.9, 0.1, 1)      # Saum
nt.links.new(cmp_trim.outputs[0], mix2.inputs[0])
diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
nt.links.new(mix2.outputs[2], diff.inputs["Color"])
out = nt.nodes.new("ShaderNodeOutputMaterial")
nt.links.new(diff.outputs[0], out.inputs[0])
hair = bpy.data.materials.new("hairpv")
hair.diffuse_color = (0.2, 0.7, 1.0, 1)
hair.use_nodes = True
for b in bodies:
    b.data.materials[0] = mat
    b.data.materials[1] = hair

scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 700
scene.render.resolution_y = 1000
world = bpy.data.worlds.new("w") if scene.world is None else scene.world
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[1].default_value = 1.2
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
scene.collection.objects.link(sun)
zmax = max((body.matrix_world @ Vector(c)).z for c in body.bound_box)
cam = bpy.data.objects.new("pv", bpy.data.cameras.new("pv"))
cam.data.type = 'ORTHO'
cam.data.ortho_scale = zmax * 1.08
scene.collection.objects.link(cam)
scene.camera = cam
for n, b in enumerate(bodies):
    for other in bodies:
        other.hide_render = other is not b
    for label, deg in (("front", 0.0), ("q", 35.0), ("back", 180.0)):
        a = math.radians(deg)
        cam.location = (math.sin(a) * 6.0, -math.cos(a) * 6.0, zmax / 2.0)
        cam.rotation_euler = (math.radians(90), 0.0, a)
        scene.render.filepath = os.path.join(OUT, "zones%d_%s.png" % (n, label))
        bpy.ops.render.render(write_still=True)
