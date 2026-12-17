"""Blender background seed for the eastern platform detail library.

blender -b --factory-startup --python tools/east/station_library.py
Use -- --reset only for a deliberate reset. For edits open the .blend, select
any part of the relevant collection and run the embedded Publish_selection.py.
"""
import sys
from pathlib import Path
import bpy
import bmesh

library = Path(__file__).resolve().parents[2] / "assets/models/world/east/station"
source = library / "source"
source.mkdir(parents=True, exist_ok=True)
(source / ".gdignore").touch()
blend = source / "platform_parts.blend"
if blend.exists() and "--reset" not in sys.argv:
    raise FileExistsError(f"Edit {blend} instead of writing over it")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0


def kit(name, x, y):
    global collection
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    collection.instance_offset = (x, y, 0)


def profile(name, points, depth, z=0, bevel=.004):
    # Front elevation in metres, extruded back from the rail-facing side.
    verts = [(x, -d, h) for d in (z-depth/2, z+depth/2) for x, h in points]
    n = len(points)
    faces = [tuple(range(n)), tuple(range(n, 2*n))]
    for i in range(n):
        j = (i+1) % n
        faces.append((i, j, j+n, i+n))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.location = collection.instance_offset
    if bevel:
        edge = obj.modifiers.new("Edge radius", "BEVEL")
        edge.width = bevel
        edge.segments = 2 if bevel > .006 else 1
        edge.harden_normals = True
        obj.modifiers.new("Flat faces", "WEIGHTED_NORMAL")


def block(name, x, y, z, width, height, depth, bevel=.004):
    a, b = width/2, height/2
    profile(name, [(x-a,y-b), (x+a,y-b), (x+a,y+b), (x-a,y+b)], depth, z, bevel)


kit("column", 0, 0)
for i, (base, top, width) in enumerate([
        (0,.16,.46), (.16,.24,.41), (.24,1.11,.35), (1.11,1.16,.38),
        (1.16,2.31,.35), (2.31,2.38,.40), (2.38,2.51,.45), (2.51,2.62,.54)]):
    block("Course",0,(base+top)/2,0,width,top-base,width,.012)

kit("bench", 2, 0)
for x in (-.92,0,.92):
    block("Foot",x,.17,0,.26,.34,.45,.015)
block("Seat",0,.40,0,2.24,.12,.59,.025)
block("Back",0,.72,.225,2.18,.52,.12,.03)

kit("grille", 4, 0)
for x in (-.31,0,.31):
    block("Upright",x,0,0,.017,.80,.022,.001)
for y in (-.30,0,.30):
    block("Cross rail",0,y,-.016,.80,.017,.01,.001)
for s in (-1,1):
    block("Inset",.16*s,0,-.015,.016,.32,.014,.001)
    block("Inset",0,.16*s,-.015,.32,.016,.014,.001)

kit("fence", 6, 0)
for y in (-.35,.35):
    block("Rail",0,y,0,1.76,.035,.032)
for x in (-.44,.44):
    for s in (-1,1):
        block("Outer bar",x+s*.33,0,0,.021,.67,.021,.002)
        block("Inner bar",x+s*.17,0,0,.021,.36,.021,.002)
        block("Inner cross",x,s*.19,0,.36,.02,.021,.002)
    block("Stem",x,0,.015,.023,.67,.023,.002)
    block("Cross",x,0,.015,.66,.023,.023,.002)

kit("shutter", 8, 0)
for i in range(15):
    block("Slat",0,i*.084+.042,0,1.36,.084,.048,.006)
block("Latch",0,.09,-.037,.18,.061,.032)

kit("fascia", 1, 3)
profile("Lozenge", [(-.98,0),(-.88,-.10),(.88,-.10),(.98,0),(.88,.10),(-.88,.10)], .035)

kit("coping", 3, 3)
block("Concrete",0,0,0,.599,.32,.26,.008)

kit("lintel", 6, 3)
profile("Cut corners", [(-1.82,0),(-1.59,.23),(1.59,.23),(1.82,0),(1.82,.42),(-1.82,.42)],.24,bevel=.012)

kit("terrace", 2, 6)
for i in range(8):
    for j in range(5):
        block("Flagstone",(i-3.5)*.5,-.027,(j-2)*.508,.5,.054,.508,.003)

# Write one OBJ per module, with an explicit pivot and a single surface.
# Every detail remains a separately selectable Blender object.
publish = '''import bpy
from pathlib import Path
out = Path(bpy.data.filepath).parent.parent
deps = bpy.context.evaluated_depsgraph_get()
groups = {c for obj in bpy.context.selected_objects for c in obj.users_collection}
for c in groups:
    data = ["o " + c.name]
    offset = 1
    for obj in c.objects:
        if obj.type != "MESH":
            continue
        ev = obj.evaluated_get(deps)
        m = ev.to_mesh()
        m.calc_loop_triangles()
        for v in m.vertices:
            x,y,z = ev.matrix_world @ v.co - c.instance_offset
            data.append(f"v {x:.6f} {z:.6f} {-y:.6f}")
        for f in m.loop_triangles:
            data.append("f " + " ".join(str(i+offset) for i in f.vertices))
        offset += len(m.vertices)
        ev.to_mesh_clear()
    (out / (c.name + ".obj")).write_text(chr(10).join(data)+chr(10),encoding="utf-8")
'''
bpy.data.texts.new("Publish_selection.py").write(publish)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(blend))
exec(publish)
