"""Seed the editable Qaaed Ibrahim kit once with Blender -b -P tools/east/mosque.py.

Use the embedded Publish_selection.py for subsequent edits. Passing -- --reset
to the seed deliberately replaces the parts library. Generate initial placements
separately using python -B tools/east/mosque_scene.py.
All dimensions in metres are proportions estimated from the project photos.
"""
from math import cos, sin, pi
from pathlib import Path
import sys

import bpy
import bmesh

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/world/east/mosque"
SOURCE = OUT / "source"
if SOURCE.exists() and "--reset" not in sys.argv:
    raise RuntimeError("Existing mosque. Edit the .blend and .tscn directly.")
SOURCE.mkdir(parents=True, exist_ok=True)
(SOURCE / ".gdignore").touch()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

# Flat front profiles facing local Godot +Z. Disconnected ribbons, leaves,
# muntins etc. can be selected with L in Blender's mesh edit mode.
verts, faces = [], []


def relief(points, depth=.08, z=0):
    n, start = len(points), len(verts)
    for d in (z, z + depth):
        verts.extend((x, -d, y) for x, y in points)
        faces.append(tuple(range(len(verts)-n, len(verts))))
    for i in range(n):
        a, b = start+i, start+(i+1) % n
        faces.append((a, b, b+n, a+n))


def ribbon(a, b, depth=.08, z=0):
    relief(a + b[::-1], depth, z)


def bar(x, y, w, h, angle=0, depth=.08, z=0):
    relief([(x+u*w*cos(angle)-v*h*sin(angle), y+u*w*sin(angle)+v*h*cos(angle))
            for u, v in [(-.5,-.5),(.5,-.5),(.5,.5),(-.5,.5)]], depth, z)


def arc(radius, x=0, y=0, count=32, span=2*pi, start=0):
    return [(x+radius*cos(start+i*span/count), y+radius*sin(start+i*span/count))
            for i in range(count+1)]


def ring(r, w, x=0, y=0, count=32, depth=.05, z=0):
    for a in (0, pi):
        ribbon(arc(r,x,y,count,pi,a), arc(r-w,x,y,count,pi,a), depth, z)


def part(name, bevel=0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    verts.clear()
    faces.clear()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    uv = mesh.uv_layers.new(name="Metres")
    for poly in mesh.polygons:
        axis = max(range(3), key=lambda i: abs(poly.normal[i]))
        for i in poly.loop_indices:
            v = mesh.vertices[mesh.loops[i].vertex_index].co
            uv.data[i].uv = v[int(axis == 0)], v[2-int(axis == 2)]
    index = len(bpy.data.objects)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = ((index%5)*10, -(index//5)*4, 0)
    if bevel:
        mod = obj.modifiers.new("Soft arris", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.harden_normals = True
        obj.modifiers.new("Planar normals", "WEIGHTED_NORMAL")


def arch(r, spring, base=0):
    # Three linked lobes, including vertical jambs.
    side = [(1,0),(.98,.18),(.91,.33),(.8,.44),(.64,.5),
            (.62,.66),(.55,.77),(.42,.86),(.35,.87),(.33,1.02),
            (.26,1.15),(.13,1.26),(0,1.31)]
    left = [(-r,base)] + [(-r*x,spring+r*y) for x,y in side]
    return left + [(-x,y) for x,y in left[-2::-1]]


def stars(rows, pitch, width):
    for j, nx in enumerate(rows):
        for i in range(nx):
            x, y = (i-(nx-1)/2)*pitch, (j+.5)*pitch
            # Interlocking eight-point stars made of two square frames.
            for k in range(8):
                a = k*pi/4
                bar(x+.35*pitch*cos(a), y+.35*pitch*sin(a),
                    width,.72*pitch,a, width, (k%2)*.005)


relief(arch(.57,3.85))
part("lancet")
for r,z in [(1.65,.04),(1.47,.11),(1.07,.03),(.7,.14)]:
    ribbon(arch(r,4), arch(r-.09,4), .1, z)
for s in (-1,1):
    for i in range(11):
        ring(.14,.04,s*1.24,.2+i*.35,4,.07,.07)
part("lancet_carving")
stars([3]*11+[2,1],.34,.032)
part("window_screen")
for r,z in [(1.86,0),(2.05,.12),(2.65,.14),(2.85,.02)]:
    ribbon(arch(r,9.1),arch(r-.13,9.1),.15,z)
for s in (-1,1):
    for j in range(18):
        ring(.21,.05,2.3*s,.24+j*.5,4,.09,.1)
part("portal_reveal")
relief(arch(1.72,9.1,5.0),.08)
part("transom")
stars([7]*9+[6,4,3,2],.48,.042)
part("portal_screen")
for i in range(4):
    x = (i-1.5)*.78
    for j in range(3):
        y = .68+j*1.35
        bar(x,y,.69,1.24)
        ring(.28,.055,x,y,4,.07,.08)
part("coffered_door")
for i in range(7):
    x = (i-3)*1.08
    relief([(x+u,v) for u,v in [(-.5,0),(-.5,.49),(-.32,.63),(-.46,.72),
                                (-.46,.96),(-.3,1.08),(-.24,1.3),(0,1.4),
                                (.24,1.3),(.3,1.08),(.46,.96),(.46,.72),
                                (.32,.63),(.5,.49),(.5,0)]],.43)
part("portal_crown",.025)
for i in range(18):
    x = (i-8.5)*.4
    relief([(x-.19,0),(x-.14,-.33),(x,-.65),(x+.14,-.33),(x+.19,0)],.35)
part("corbels",.016)
ring(1.155,.085)
ring(.7,.05)
for i in range(12):
    a = i*pi/6
    bar(.88*cos(a),.88*sin(a),.42,.046,a)
bar(-.31,.16,.76,.1,-.48,.06,.055)
bar(.15,.39,.89,.072,1.2,.05,.118)
relief(arc(.12)[:-1],.2)
part("dial")
ring(.66,.1,count=24)
part("finial_ring")

for j in range(8):
    bar(0, j*.15+.075, 6.4-j*.36, .15, depth=2.5-j*.26, z=0)
part("marble_stair",.015)

publish = '''import bpy
from pathlib import Path
kit = Path(bpy.data.filepath).parent.parent
parts = [o for o in bpy.context.selected_objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for obj in parts:
    origin = obj.location.copy()
    obj.select_set(True)
    obj.location = (0, 0, 0)
    bpy.context.view_layer.update()
    try:
        bpy.ops.wm.obj_export(filepath=str(kit / (obj.name + ".obj")),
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
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "mosque_parts.blend"))
exec(publish)
