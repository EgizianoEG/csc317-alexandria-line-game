"""blender --background --factory-startup --python tools/blender/raml_rail.py

Build the steelwork library. Each asset has its own datum and is exported as
an independent GLB. Retain those origins when re-exporting edited assets.
"""
import math
from pathlib import Path

import bpy


DEST = Path(__file__).resolve().parents[2]/"assets/models/world/raml/rail"
DEST.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0


def finish(name, color, metallic, roughness):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    rgb = [pow(c/255, 2.2) for c in bytes.fromhex(color)]
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs['Base Color'].default_value = [*rgb, 1]
    shader.inputs['Metallic'].default_value = metallic
    shader.inputs['Roughness'].default_value = roughness
    return material


paint = finish("Pewter enamel", "a9b1ae", .34, .48)
brushed = finish("Contact steel", "9b9993", .62, .36)
oxide = finish("Oxidised steel", "674738", .49, .74)
steel = finish("Weathered steel", "52504b", .65, .54)
rubber = finish("Gasket", "292621", .03, .82)


def solid(name, vertices, faces, mat, bevel=.003):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new("Machined edge", 'BEVEL')
        mod.width = bevel
        mod.segments = 3
        mod.harden_normals = True
        obj.modifiers.new("Normals", 'WEIGHTED_NORMAL')
    return obj


def section(name, rings, mat, bevel=.003):
    """Loft profiles in Blender's yz plane along +x."""
    n = len(rings[0][1])
    vertices = [(x, y, z) for x, ring in rings for y, z in ring]
    faces = [tuple(reversed(range(n))), tuple(range(len(vertices)-n, len(vertices)))]
    for row in range(len(rings)-1):
        for i in range(n):
            a, b = row*n+i, row*n+(i+1) % n
            faces.append((a, b, b+n, a+n))
    return solid(name, vertices, faces, mat, bevel)


def rectangle(y, w, low, high):
    return [(y-w/2, low), (y+w/2, low), (y+w/2, high), (y-w/2, high)]


def capsule(width, radius):
    return [(sign*(width/2-radius+radius*math.cos(i*math.pi/16)),
             sign*radius*math.sin(i*math.pi/16))
            for sign in [1, -1] for i in range(-8, 9)]


def export(name):
    bpy.ops.object.select_all(action='DESELECT')
    pieces = [o for o in bpy.context.scene.objects if not o.get("kit")]
    for o in pieces:
        o.select_set(True)
        o["kit"] = name
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.export_scene.gltf(filepath=str(DEST/(name+".glb")), export_format='GLB',
                              use_selection=True, export_apply=True, export_yup=True)
    # Separate the modules on the workbench in the .blend file.
    anchor = bpy.data.objects.new(name, None)
    anchor["kit"] = name
    bpy.context.collection.objects.link(anchor)
    for o in pieces:
        o.parent = anchor
    anchor.location.y = -3*(sum(o.type == 'EMPTY' for o in bpy.context.scene.objects)-1)


# Rounded galvanized beam and socket datums follow Tower_Station_Rear_Inside.jpg.
section("Impact bar", [(-.113, capsule(2.11, .178)), (.113, capsule(2.11, .178))], paint, .014)
section("Rear bumper", [(-.138, capsule(2.05, .15)), (-.114, capsule(2.05, .15))], rubber)
for y in [-.754, .754]:
    for z in [-.079, .079]:
        ring = [(y+.023*math.cos(i*math.pi/3), z+.023*math.sin(i*math.pi/3)) for i in range(6)]
        section("Galvanized bolt", [(.112, ring), (.128, ring)], brushed, .001)
export("headstock")

for title, specs in [
    ("blade", [(-3.2, 0, .065), (-1.5, .03, .055), (0, .105, .009)]),
    ("wing", [(-1.6, -.087, .054), (-1.32, 0, .054), (1.32, 0, .054), (1.6, -.087, .054)]),
    ("connector", [(-.29, 0, .05), (.29, 0, .05)]),
]:
    section("Riser", [(x, rectangle(y, w+.016, -.05, -.002)) for x,y,w in specs], oxide)
    section("Wearing face", [(x, rectangle(y, w, -.002, .004)) for x,y,w in specs], brushed, .001)
    export(title)

section("Frog plate", [(-1.3, rectangle(0, .26, -.055, .001)),
                       (0, rectangle(0, .53, -.055, .001)),
                       (1.3, rectangle(0, .26, -.055, .001))], steel)
for x in [-.98, -.65, .65, .98]:
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=.018, depth=.009,
                                           location=(x, side*.133, .0035))
        bpy.context.object.data.materials.append(brushed)
export("crossing_plate")

# In the source file, select any piece of a module and run Publish_selection.py.
bpy.data.texts.new("Publish_selection.py").write('''import bpy
from pathlib import Path

obj = bpy.context.active_object
while obj.parent:
    obj = obj.parent
target = Path(bpy.data.filepath).parents[1]/(obj["kit"] + ".glb")
offset = obj.location.copy()
try:
    obj.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for part in obj.children_recursive:
        part.select_set(True)
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=str(target), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True)
finally:
    obj.location = offset
''')
source = DEST/"source"/"raml_rail.blend"
source.parent.mkdir(exist_ok=True)
(source.parent/".gdignore").touch()
bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
