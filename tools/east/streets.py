"""Seed eastern street scenes. Normal rebuilds mount the authored scenes unchanged."""
from pathlib import Path
import math
import json
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'raml'))
from scene import Scene, vec
from rail import curve

PROPS = 'res://assets/models/world/props/'
FENCE = 'res://assets/models/world/raml/street/fence.obj'
SCRIPT = 'res://scripts/world/east/'

def solid(s, name, size, center):
    s.node(name+'/Body','StaticBody3D',{'collision_layer':25,'collision_mask':0})
    props = {'shape':s.sub('BoxShape3D',{'size':vec(size)})} if size else {}
    s.node(name+'/Body/Shape','CollisionShape3D',props,center)

def prop(s, path, model, xyz, yaw=0, scale=1):
    s.node(path,'MeshInstance3D',{'mesh':s.ext('ArrayMesh',PROPS+model+'.res'),
           'scale':vec([scale]*3),'visibility_range_end':160},xyz,(0,yaw,0))
    if model in ('corridor_streetlamp','date_palm'):
        w = .34 if model=='date_palm' else .17
        solid(s,path,(w,4,w),(0,2,0))
    elif model.startswith('parked_car'):
        solid(s,path,(1.75,1.4,4.3),(0,.7,0))

def power(s,i):
    file=next(Path('assets/map_data/compiled').glob(f'seg_0{i}*.placements.json'))
    for j,mast in enumerate(json.loads(file.read_text(encoding='utf8'))['catenary_masts']):
        x,_,z=mast['pos_xyz']
        x,z=x-349.392,z+215.122
        u,v=x*.885133-z*.465337,z*.885133+x*.465337
        suffix='center' if mast['kind']=='center_twin_cantilever' else 'side'
        name=f'Power/Mast{j}'
        prop(s,name,'catenary_mast_'+suffix,(u,0,v),math.degrees(mast['yaw_rad']-.48401558))
        solid(s,name,(.32,5.5,.32),(0,2.75,0))
    # Fill the gaps either side of the station canopies.
    extra=[(-112,.33,90),(-82,9.28,-90),(-51,9.45,-90)] if i==1 else [
        (161,5.07,90),(221,4.45,90),(251,3.99,90)]
    for j,(x,z,yaw) in enumerate(extra):
        key=f'Power/Support{j}'
        prop(s,key,'catenary_mast_side' if i==1 else 'catenary_mast_center',(x,0,z),yaw)
        solid(s,key,(.32,5.5,.32),(0,2.75,0))

def edge(s,name,a,b,z,side,width,trees=False,drift=0,rail=False):
    # Split at driveways and crossings. No anchors span an opening.
    path='Edges/'+name
    points=[(a,z,0,0),(b,z+drift,0,0)]
    s.node(path,'Path3D',{'script':s.ext('Script',SCRIPT+'street_edge.gd'),'curve':curve(s,points),
                         'metadata/street_edge':'true'})
    n=math.ceil(b-a)
    def anchor(key,t,span=0):
        return s.node(path+'/'+key,'Node3D',{'metadata/fraction':t,'metadata/span':span})
    for i in range(n):
        root=anchor(f'Bay{i:03}',(i+.5)/n,1/n)
        for part,l,r,h,material in [('Curb',0,.23,.19,['Coal','Ochre'][i%2]),
                                    ('Paving',.23,width,.18,'Pavers' if not rail else 'Stone')]:
            key=root+'/'+part
            s.node(key,'MeshInstance3D',{'script':s.ext('Script','res://scripts/world/raml/rail_surface.gd'),
                    'metadata/section':vec([min(l*side,r*side),max(l*side,r*side),h]),
                    'material_override':s.materials[material],'cast_shadow':0})
            solid(s,key,None,(0,0,0))
    if rail:
        count=max(1,round((b-a)/2.5))
        for i in range(count):
            p=anchor('Rail'+str(i),(i+.5)/count,1/count)+'/Panel'
            s.node(p,'MeshInstance3D',{'mesh':s.ext('Mesh',FENCE),'visibility_range_end':130,
                'material_override':s.materials['Iron']},(0,.19,side*.115))
            solid(s,p,None,(0,.49,0))
    elif b-a>9:
        count=math.ceil((b-a)/25)
        for i in range(count):
            prop(s,anchor('Light'+str(i),(i+.5)/count)+'/Lamp','corridor_streetlamp',
                 (0,.18,side*.52),180 if side>0 else 0)
            if trees and (b-a)/count>12:
                prop(s,anchor('Tree'+str(i),(i+.22)/count)+'/Palm','date_palm',
                     (0,.18,side*.84),i*73,.84+i%3*.08)

def paint(s,x,z,half):
    for sign in (-1,1):
        for j in range(9):
            s.box(f'Crossings/X{x}/Side{sign}/Stripe{j}',(x+sign*(half-1.35),.009,z+(j-4)*.92),
                  (2.2,.006,.42),'Chalk')

def street(i):
    s=Scene('QaaedStreet' if i==1 else 'AzaritaStreet')
    s.nodes['.']+='script = '+s.ext('Script',SCRIPT+'street_batch.gd')+'\n'
    for name,color,pbr,tile in [('Road','878887','asphalt',5),('Pavers','daaa89','paving',2),
                ('Stone','cec6ac','limestone',2),('Ochre','f4bb31','plaster',1),
                ('Coal','333237','plaster',1),('Chalk','eee3ca','plaster',2),
                ('Brick','b97559','brick',3),('Turf','729244','grass',3)]:
        s.mat(name,color,pbr=pbr,tile=tile)
    s.mat('Iron','464841',.6,.45)
    power(s,i)
    def slab(name,x1,x2,z1,z2,h,mat):
        s.box(name,((x1+x2)/2,h/2-.02,(z1+z2)/2),(x2-x1,h+.04,z2-z1),mat,collision=True)
    if i==1:
        slab('Asphalt/Loop',-246,-25,-38,18,0,'Road')
        slab('Asphalt/East',-25,0,-12,18,0,'Road')
        slab('Plaza/Square',-117,-58,-45,-12,.18,'Pavers')
        slab('Plaza/RailLanding',-84,-72,-12,-10,.18,'Pavers')
        # A planted island between the loop and the forecourt, with a clear
        # longitudinal path to the west entrance and gaps to cross the tracks.
        slab('Forecourt/WestPath',-148,-117,-31,-25,.18,'Pavers')
        for j,(a,b,z) in enumerate([(-148,-118,-34),(-141,-118,-22),(-132,-118,-16)]):
            slab(f'Forecourt/Planting{j}',a,b,z-2.2,z+2.2,.19,'Turf')
            for k in range(int((b-a)/4)):
                x=a+2+k*4
                prop(s,f'Forecourt/Palm{j}_{k}','date_palm',(x,.19,z+.6*(-1)**k),
                     75*k+21*j,.71+.11*((j+k)%4))
                prop(s,f'Forecourt/LowPlant{j}_{k}','park_shrub',(x+.9,.19,z-1.4),k*34,.75)
        for j,(a,b,z) in enumerate([(-148,-118,-36.65),(-141,-118,-19.35),(-132,-118,-13.35)]):
            edge(s,'Planter'+str(j),a,b,z,1 if j==0 else -1,.45,rail=True)
        for x in [-113,-112.6,-100,-99.6,-60]:
            s.box('Plaza/Inlay/X'+str(x).replace('.','_'),(x,.182,-28.5),(.13,.004,33),'Brick')
        for z in [-43,-42.6,-14,-13.6]:
            s.box('Plaza/Inlay/Z'+str(z).replace('.','_'),(-87.5,.183,z),(58,.004,.13),'Brick')
        # Paired palm gardens flank the western approach, leaving the central axis open.
        for j,z in enumerate([-38,-18]):
            slab(f'Garden/Bed{j}',-115,-95,z-3,z+3,.26,'Turf')
            for k in range(5):
                x=-113+k*4
                prop(s,f'Garden/Palms/P{j}_{k}','date_palm',(x,.26,z+(-1)**k),k*62,.79+.095*(k%4))
                prop(s,f'Garden/Hedge/H{j}_{k}','park_shrub',(x,.26,z+(-1)**(k+1)*2),k*32,.88)
        for j,(x,z) in enumerate([(-91,-40),(-92,-16),(-64,-40),(-64,-16),(-69,-12.8),(-87,-12.8)]):
            prop(s,f'Garden/PortalPalms/P{j}','date_palm',(x,.18,z),j*71,.78)
        slab('Island/Garden',-184,-164,-22,-10,.15,'Turf')
        for j,(x,z) in enumerate([(-176,-21),(-168,-20),(-178,-14),(-173,-11),(-183,-16),(-165,-12)]):
            prop(s,f'Island/Palm{j}','date_palm',(x,.15,z),j*74,.95)
        for j in range(6):
            prop(s,f'Island/Shrub{j}','park_shrub',(-182+3*j,.15,-18),60*j,.85)
        for j,(a,b) in enumerate([(-245,-206),(-192,-161),(-150,-22),(-17,0)]):
            edge(s,'South'+str(j),a,b,15.9,1,2.1,True)
        for j,(a,b) in enumerate([(-117,-84),(-72,-58),(-55,-26),(-17,0)]):
            edge(s,'North'+str(j),a,b,-10,-1,2,True)
        for j,(a,b,z,side,drift) in enumerate([(-109,-92,1.05,-1,0),(-38,-27,1.05,-1,0),
                    (-21,0,1.05,-1,0),(-85,0,8.34,1,.12)]):
            edge(s,'Boundary'+str(j),a,b,z,side,.45,drift=drift,rail=True)
        paint(s,-199,0,6)
        paint(s,-155,4,4)
    else:
        slab('Asphalt/Boulevard',0,300,-12,18,0,'Road')
        slab('Asphalt/ChampollionNorth',191,207,-37,-12,0,'Road')
        slab('Asphalt/ChampollionSouth',191,207,18,48,0,'Road')
        for j,(a,b) in enumerate([(0,10),(19,32),(41,191),(207,300)]):
            edge(s,'North'+str(j),a,b,-10,-1,2,True,drift=-1 if a==207 else 0)
        for j,(a,b) in enumerate([(0,86),(96,191),(207,230),(239,256),(264,276),(285,300)]):
            edge(s,'South'+str(j),a,b,15.9,1,2.1,True,drift=-1 if a>=207 else 0)
        for j,(a,b,z,side,dz) in enumerate([(0,190,1.05,-1,0),(0,135,8.46,1,.72),
                                             (261,300,.16,-1,-.59),(208,300,8.47,1,-1.39)]):
            edge(s,'Boundary'+str(j),a,b,z,side,.45,rail=True,drift=dz)
        paint(s,199,4.7,8)
        from frontages import build
        build(s)
    for j,x in enumerate(range(-122 if i==1 else 5,-4 if i==1 else 294,7)):
        if abs(x-199)<13 or 84<x<99 or 228<x<242 or 254<x<267 or 274<x<286:
            continue
        prop(s,'Parking/Auto'+str(j),'parked_car_taxi' if j%4==1 else 'parked_car_sedan',
             (x,0,14.55 if x<207 else 13.5),90)
    return s

if __name__=='__main__':
    out=Path('scenes/world/east' if '--publish' in sys.argv else '.godot/east_review')
    out.mkdir(exist_ok=True,parents=True)
    for i in [1,2]:
        street(i).save(out/f'street_0{i}.tscn')
