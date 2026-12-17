"""Author a 2.5 m bay of the street railing from Station-Right-Rear-Elevation-street-side-1."""
import bpy
import math
from pathlib import Path

OUT = Path(__file__).resolve().parents[2]/'assets/models/world/raml/street'
src = OUT/'source'
src.mkdir(parents=True,exist_ok=True)
(src/'.gdignore').touch()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

def bar(x,z,w,h,d):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x,0,z))
    obj=bpy.context.object
    obj.dimensions=(w,d,h)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if d > .03:
        bevel=obj.modifiers.new('Soft iron edges','BEVEL')
        bevel.width=.002
        bevel.segments=1

for z,h,d in [(.115,.04,.045),(.685,.055,.05),(.866,.06,.07)]:
    bar(0,z,2.5,h,d)
for x in (-1.21,):
    bar(x,.47,.095,.94,.115)
    bar(x,.04,.156,.08,.18)
    bar(x,.94,.15,.042,.16)
    bar(x,.974,.105,.026,.115)
for i in range(12):
    x=-.93+.171*i
    bpy.ops.mesh.primitive_torus_add(major_radius=.255,minor_radius=.011,
        major_segments=20,minor_segments=4,location=(x,(-1)**i*.011,.397),
        rotation=(math.pi/2,0,0))
for i in range(12):
    x=-1.14+.20*i
    for dx,z,w,h in [(0,.77,.014,.13),(.06,.819,.124,.014),(.12,.79,.014,.07),(.09,.757,.069,.014)]:
        bar(x+dx,z,w,h,.022)
bpy.ops.wm.save_as_mainfile(filepath=str(src/'fence.blend'))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.convert(target='MESH')
bpy.ops.object.join()
bpy.context.object.name="StreetRailing"
bpy.ops.wm.obj_export(filepath=str(OUT/'fence.obj'),export_materials=False,export_uv=False)

