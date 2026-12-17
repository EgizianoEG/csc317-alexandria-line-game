"""Build the Raml station parts library, in metres.

blender -b -t 4 --factory-startup --python tools/blender/raml_station.py

The .blend is an editable parts sheet. To publish edits from Blender, select the
objects and run the embedded Publish_selection.py. The Godot scene keeps its
placements and material overrides. Rerun this generator only to reset the kit.
"""
from math import cos, sin, pi, radians
from pathlib import Path
import bpy
import bmesh

OUT = Path(__file__).resolve().parents[2] / "assets/models/world/raml/station"
SOURCE = OUT / "source"
SOURCE.mkdir(parents=True, exist_ok=True)
(SOURCE / ".gdignore").touch()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

# Coordinates below are Godot XYZ. Author each part about its local pivot.
vertices, faces = [], []


def prism(points, bottom, top, axis="y"):
    start = len(vertices)
    count = len(points)
    for elevation in [bottom, top]:
        for x, z in points:
            if axis == "z":
                vertices.append((x, -elevation, z))
            else:
                vertices.append((x, -z, elevation))
    faces.append(tuple(range(start, start+count)))
    faces.append(tuple(range(start+count, start+2*count)))
    for i in range(count):
        a, b = start+i, start+(i+1) % count
        faces.append((a, b, b+count, a+count))


def block(x, y, z, width, height, depth):
    u, v = width/2, depth/2
    prism([(x-u, z-v), (x+u, z-v), (x+u, z+v), (x-u, z+v)],
          y-height/2, y+height/2)


def part(name, location, bevel, segments=3):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    vertices.clear()
    faces.clear()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    if bevel:
        edge = obj.modifiers.new("Cast edge", "BEVEL")
        edge.width = bevel
        edge.segments = segments
        edge.limit_method = "ANGLE"
        edge.harden_normals = True
        obj.modifiers.new("Planar normals", "WEIGHTED_NORMAL")
    # UVs remain available for local textures in addition to the triplanar
    # finishes used in the scene.
    uv = mesh.uv_layers.new(name="Meters")
    for p in mesh.polygons:
        normal = max(range(3), key=lambda i: abs(p.normal[i]))
        for i in p.loop_indices:
            v = mesh.vertices[mesh.loops[i].vertex_index].co
            uv.data[i].uv = (v[1 if normal == 0 else 0], v[1 if normal == 2 else 2])


# The diameter meets the straight slab at local X=0. Use a single radius
# from one arm tangent to the other, with no flat segment across the front.
head = [(-8.5*sin(i*pi/192), -8.5*cos(i*pi/192)) for i in range(193)]
prism(head, -.80, 0)
part("canopy_head", (0, 0, .8), 0)

arm = [(0, -2.475), (44.525, -2.475)]
for i in range(1, 41):
    a = i*pi/40
    arm.append((44.525+2.475*sin(a), -2.475*cos(a)))
arm.append((0, 2.475))
prism(arm, -.80, 0)
part("canopy_arm", (0, 6.025, .8), .032)

# Bench seats and low rounded ridge, double sided.
block(0, 0, 0, 3.1, .12, 1.16)
part("marble_seat", (3, 0, .4), .038, 5)
block(0, 0, 0, 3.04, .145, .24)
part("marble_ridge", (3, 0, .52), .064, 6)
block(0, 0, 0, .38, .34, .96)
part("marble_trestle", (3, 0, .17), .013)

# Crown fin, viewed from the side. The top turns back toward the twin poles.
profile = [(-.73, 0), (-.73, 10.56)]
profile += [(-.73+1.46*cos(i*pi/48), 9.1+1.46*sin(i*pi/48)) for i in range(23, -1, -1)]
profile.append((.73, 0))
prism(profile, -.215, .215, axis="z")
part("tower_fin", (6, 0, 0), .016)

# Each tile has rounded corners to catch light through the deep reveal.
for row in range(21):
    for col in range(3):
        block(0, (row-10)*.232, (col-1)*.232, .075, .226, .226)
part("glass_blocks", (8, 0, 2.5), .016, 2)

# The dial faces local +X.
for i in range(60):
    angle = radians(i*6)
    length, width = (.088, .025) if i % 5 == 0 else (.030, .009)
    start = len(vertices)
    block(0, .438-length/2, 0, .009, length, width)
    for j in range(start, len(vertices)):
        x, y, z = vertices[j]
        vertices[j] = (x, y*cos(angle)+z*sin(angle), z*cos(angle)-y*sin(angle))
part("minute_dial", (9, 0, .6), .001, 1)

for i in range(27):
    block(0, .1*i+.05, 0, .075, .097, 2.54)
part("shutter_slats", (10, 0, 0), .011, 2)

for i in range(-5, 6):
    block(0, 0, .162*i, .023, 2.26, .023)
for i in range(-2, 3):
    block(.013, .39*i, 0, .024, .026, 1.86)
part("window_grille", (11, 0, 1.15), .003, 1)

for i in range(31):
    block(0, 0.16+.34*i, 0, .034, .027, .86)
part("tower_rungs", (12, 0, 0), .005, 1)

# Publish by local pivot so moving an asset in the parts sheet has no effect
# on the authored Godot placements. Keep modifiers live in Blender.
publish = '''import bpy
from pathlib import Path
library = Path(bpy.data.filepath).parent.parent
parts = [o for o in bpy.context.selected_objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for obj in parts:
    origin = obj.location.copy()
    obj.select_set(True)
    obj.location = (0, 0, 0)
    bpy.context.view_layer.update()
    try:
        bpy.ops.wm.obj_export(
            filepath=str(library / (obj.name + ".obj")),
            export_selected_objects=True, export_materials=False,
            export_triangulated_mesh=True, apply_modifiers=True,
            forward_axis="NEGATIVE_Z", up_axis="Y")
    finally:
        obj.location = origin
        obj.select_set(False)
for obj in parts:
    obj.select_set(True)
'''
bpy.data.texts.new("Publish_selection.py").write(publish)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "station_parts.blend"))
exec(publish)
