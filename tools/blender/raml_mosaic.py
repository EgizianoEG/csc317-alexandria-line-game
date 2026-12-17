"""Editable bowed Safiya elevation, in metres. Run in Blender with --factory-startup."""
from pathlib import Path
from math import sqrt
import bpy
import bmesh

out = Path(__file__).resolve().parents[2]/"assets/models/world/raml/urban"
source = out/"source"
source.mkdir(exist_ok=True)
(source/".gdignore").touch()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

# 54 cm crown across the full facade, with eased corner returns.
def depth(x):
    tip = max(0, abs(x)-8.12)
    return .54*(1-(x/9.2)**2) - .94 + sqrt(max(.0001,.94**2 - (.82*tip)**2))


def strip(name, half, bottom, top, offset, back=None):
    verts, faces = [], []
    steps = 112
    for i in range(steps+1):
        x = half*(2*i/steps-1)
        d = depth(x)+offset
        inner = back if back is not None else d-.035
        for z,h in [(d,bottom),(d,top),(inner,top),(inner,bottom)]:
            verts.append((x,-z,h))
        if i:
            for j in range(4):
                a = 4*(i-1)+j
                b = 4*(i-1)+(j+1)%4
                faces.append((a,a+4,b+4,b))
    faces += [(0,1,2,3),tuple(range(steps*4+3,steps*4-1,-1))]
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    uv=mesh.uv_layers.new(name="Front")
    for polygon in mesh.polygons:
        for index in polygon.loop_indices:
            v=mesh.vertices[mesh.loops[index].vertex_index].co
            uv.data[index].uv=(.5+.5*v.x/half,(v.z-bottom)/(top-bottom))
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active=obj
    bpy.ops.wm.obj_export(filepath=str(out/(name+".obj")),export_selected_objects=True,
                          export_materials=False,export_uv=True)


strip("StreetWall",9.21,.20,3.75,0,-1.05)
strip("Harbour",8.94,.564,3.564,.044)
strip("Sill",9.22,.20,.564,.085,-.98)
strip("Trim",9.23,3.564,3.698,.092,-.98)
strip("RoofRim",9.24,3.698,3.812,.115,-1.05)
strip("StreetParapet",9.18,3.812,4.696,-.034,-.97)
strip("ParapetCap",9.23,4.696,4.8,.028,-1.01)
bpy.ops.wm.save_as_mainfile(filepath=str(source/"safiya.blend"),compress=True)
