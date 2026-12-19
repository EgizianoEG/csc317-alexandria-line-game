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
    extra=[] if i==1 else [
        (161,5.07,90),(221,4.45,90),(251,3.99,90)]
    for j,(x,z,yaw) in enumerate(extra):
        key=f'Power/Support{j}'
        prop(s,key,'catenary_mast_side' if i==1 else 'catenary_mast_center',(x,0,z),yaw)
        solid(s,key,(.32,5.5,.32),(0,2.75,0))

def ficus(s,path,pos,seed):
    # A short clear trunk and several interlocking crowns, kept below balconies.
    s.group(path,pos,(0,seed*47,0))
    s.cyl(path+'/Trunk',(0,1.24,0),.155,2.48,'Bark',top=.085,segments=9)
    solid(s,path,(.26,2.6,.26),(0,1.3,0))
    for i in range(6):
        t=i*math.tau/5
        r=.68 if i<5 else 0
        x,z=math.cos(t)*r,math.sin(t)*r
        y=3.04+.13*((seed+i)%3) if i<5 else 3.86
        s.beam(path+f'/Limb{i}',(0,1.85,0),(x,y-.25,z),.055,'Bark')
        s.node(path+f'/Leaves{i}','MeshInstance3D',{
            'script':s.ext('Script',SCRIPT+'ficus.gd'),
            'material_override':s.materials['Foliage']},(x,y,z),(i*8,seed*31,0))

def edge(s,name,a,b,z,side,width,trees=False,drift=0,rail=False):
    # Split at driveways and crossings. No anchors span an opening.
    path='Edges/'+name
    points=[(a,z,0,0),(b,z+drift,0,0)]
    # Only turn at openings. Keep segment seams and adjoining walks straight.
    radius=0 if rail else min(2.6,width-.35)
    start=radius if a not in (0,-161,-245) else 0
    end=radius if b not in (0,-161,300) else 0
    s.node(path,'Path3D',{'script':s.ext('Script',SCRIPT+'street_edge.gd'),'curve':curve(s,points),
                         'metadata/street_edge':'true',
                         'metadata/returns':vec([start,end,side])})
    n=math.ceil(b-a)
    def anchor(key,t,span=0):
        return s.node(path+'/'+key,'Node3D',{'metadata/fraction':t,'metadata/span':span})
    length=math.hypot(b-a,drift)
    count=math.ceil(length-start-end)
    cuts=[start+(length-start-end)*i/count for i in range(count+1)]
    if start:
        cuts=[start*(1-math.cos(i*math.pi/12)) for i in range(6)]+cuts
    if end:
        cuts.extend(length-end+end*math.sin(i*math.pi/12) for i in range(1,7))
    for i,(lo,hi) in enumerate(zip(cuts,cuts[1:])):
        root=anchor(f'Bay{i:03}',(lo+hi)/2/length,(hi-lo)/length)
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
                ficus(s,anchor('Tree'+str(i),(i+.22)/count)+'/FicusNitida',
                      (0,.18,side*.84),i)

def villa(s):
    from squares import garden, surface, rounded
    # Both plots share the angle of the road separating them.
    plaza=s.group('BahriPlaza',(-160,0,-47),(0,14,0))
    surface(s,plaza+'/Terrace',rounded(-35,35,-38,0,3),'Stone',.60)
    for side in (-1,1):
        for row in range(2):
            a,b=(-32,-3) if side<0 else (3,32)
            c,d=(-35,-21) if row==0 else (-17,-3)
            root=plaza+f'/Garden{side}_{row}'
            surface(s,root+'/Grass',rounded(a,b,c,d,2.6),'Turf',.66)
            for k in range(4):
                ficus(s,root+f'/Fig{k}',(a+4+7*k,.66,(c+d)/2+(-1)**k*2),k+row)
            for k in range(2):
                x=a+8+13*k
                z=d+.56 if row==0 else c-.56
                s.box(root+f'/Bench{k}',(x,.83,z),(2.4,.46,.57),'Brick',collision=True)
    # Three treads plus the terrace landing give four 15 cm rises.
    for i in range(3):
        h=.15*(i+1)
        u=(2.5-i)*.4
        s.box(plaza+f'/StreetStep{i}',(0,h/2,u),(6,h,.4),'Pavers',collision=True)
        s.box(plaza+f'/VillaStep{i}',(35+u,h/2,-19),(.4,h,4),'Pavers',collision=True)

    # Face the new terrace across the cross street, with the house behind its garden.
    lot=s.group('Frontages/BahriVilla',(-118,0,-76),(0,-76,0))
    home=s.group(lot+'/Residence',(0,0,-17))
    def box(name,pos,size,mat='Ivory',solid=False):
        s.box(home+'/'+name,pos,size,mat,collision=solid)
    surface(s,lot+'/Ground',rounded(-23,23,-59,0,2),'Pavers',.16)
    for sign in [-1,1]:
        a,b=(-22,-3) if sign<0 else (3,22)
        garden(s,lot+'/Court'+str(sign),a,b,-32,-.3,.18)
    box('FrontWalk',(0,.17,8.5),(5.6,.04,17),'Stone')
    box('Main',(0,5.7,-28),(42,11,17),'Sand',True)
    box('Plinth',(0,.64,-27.8),(43,1.1,17.8),'Stone',True)
    for k,(y,w,h,d) in enumerate([(5.6,42.6,.36,17.6),(10.98,43.4,.5,18.4),(11.48,42.6,.56,17.6)]):
        box('Course'+str(k),(0,y,-28),(w,h,d),'Ivory')
    for i in range(13):
        x=(i-6)*3.15
        for level,y in enumerate([3.25,8.15]):
            key=f'Bay{i}/Floor{level}/'
            box(key+'Frame',(x,y,-19.39),(2.14,3.47,.26),'Ivory')
            box(key+'Glass',(x,y,-19.21),(1.73,3,.14),'Glazing')
            box(key+'Mullion',(x,y,-19.11),(.085,3,.09))
            box(key+'Transom',(x,y+.76,-19.11),(1.8,.09,.09))
            box(key+'Sill',(x,y-1.62,-19.23),(2.34,.2,.55),'Stone')
            for side in [-1,1]:
                if i<5:
                    box(key+'Side'+str(side),(21.06*side,y,-21.6-i*3.15),(.14,3,1.65),'Glazing')
    box('Veranda',(0,.62,-17.8),(35,1.14,3.8),'Stone',True)
    for j in range(10):
        x=(j-4.5)*3.65
        name=home+f'/Columns/C{j}'
        s.cyl(name,(x,5.9,-16.6),.39,9.6,'Ivory',top=.31,segments=16)
        solid(s,name,(.74,9.6,.74),(0,0,0))
        for y in [1.39,10.49]:
            box(f'Cap{j}_{int(y)}',(x,y,-16.6),(1.04,.5,1.04),'Stone')
    box('Portico/Beam',(0,10.98,-17.5),(35.3,.68,4.7))
    box('Parapet',(0,11.6,-15.5),(34.8,.73,.36),'Stone')
    for i in range(6):
        h=(i+1)*.17
        box('Stair'+str(i),(0,.16+h/2,-13.975-i*.35),(5.6,h,.35),'Stone',True)
    box('Door',(0,3.27,-19.0),(2.8,4.2,.28),'Bark')
    for side in (-1,1):
        box(f'Portal/Jamb{side}',(side*1.51,3.27,-18.96),(.24,4.25,.46),'Stone')
        box(f'Portal/Pull{side}',(side*.13,2.74,-18.81),(.05,.48,.07),'Grille')
        for i,y in enumerate([1.98,3.47]):
            x=side*.69
            box(f'Portal/Frame{side}_{i}',(x,y,-18.84),(1.1,1.23,.07),'Brick')
            box(f'Portal/Panel{side}_{i}',(x,y,-18.79),(.96,1.09,.05),'Bark' if i==0 else 'Glazing')
    box('Portal/Fanlight',(0,4.73,-18.82),(2.63,.76,.08),'Glazing')
    for i in range(-2,3):
        box(f'Portal/Bar{i}',(.48*i,4.73,-18.76),(.045,.76,.045),'Grille')
    box('Portal/Header',(0,5.38,-18.95),(3.54,.32,.7))
    box('Portico/Frieze',(0,11.15,-15.09),(9.8,1.1,.32),'Stone')
    box('Portico/Lintel',(0,11.83,-15.05),(10.4,.28,.65))
    # A shallow classical pediment above the central bays.
    s.node(home+'/Portico/Pediment','CSGPolygon3D',dict(
        polygon='PackedVector2Array(-5.2,0,5.2,0,0,1.45)',depth=.56,
        material=s.materials['Sand']),(0,11.94,-14.9))
    for side in (-1,1):
        s.box(home+f'/Portico/Rake{side}',(side*2.63,12.7,-15.13),
            (5.64,.21,.84),'Ivory',(0,0,-side*15.58))
    box('EntrancePath',(0,.17,-6.9),(5.6,.04,13.8),'Stone')


def street(i):
    s=Scene('QaaedStreet' if i==1 else 'AzaritaStreet')
    s.nodes['.']+='script = '+s.ext('Script',SCRIPT+'street_batch.gd')+'\n'
    for name,color,pbr,tile in [('Road','878887','asphalt',5),('Pavers','daaa89','paving',2),
                ('Stone','cec6ac','limestone',2),('Ochre','f4bb31','plaster',1),
                ('Coal','333237','plaster',1),
                ('Brick','b97559','brick',3),('Turf','729244','grass',3)]:
        s.mat(name,color,pbr=pbr,tile=tile)
    s.mat('Iron','464841',.6,.45)
    s.mat('Bark','705a46')
    s.materials['Foliage']=s.sub('StandardMaterial3D',dict(vertex_color_use_as_albedo='true',
        vertex_color_is_srgb='true',roughness=.88,cull_mode=2))
    from squares import garden
    from frontages import build
    power(s,i)
    def slab(name,x1,x2,z1,z2,h,mat):
        s.box(name,((x1+x2)/2,h/2-.02,(z1+z2)/2),(x2-x1,h+.04,z2-z1),mat,collision=True)
    if i==1:
        slab('Asphalt/Loop',-246,-25,-38,18,0,'Road')
        slab('Asphalt/East',-25,0,-12,18,0,'Road')
        from squares import surface
        # Follow the south edge of the 9 m road around the west corner.
        surface(s,'Plaza/Square',[(-117,-40.4),(-100,-44.75),(-98,-45),
                (-58,-45),(-58,-12),(-117,-12)],'Pavers',.18)
        slab('Plaza/RailLanding',-84,-72,-12,-10,.18,'Pavers')
        # A planted island between the loop and the forecourt, with a clear
        # longitudinal path to the west entrance and gaps to cross the tracks.
        slab('Forecourt/WestPath',-148,-117,-31,-25,.18,'Pavers')
        for j,(a,b,z) in enumerate([(-135,-118,-34),(-141,-118,-22),(-132,-118,-16)]):
            slab(f'Forecourt/Planting{j}',a,b,z-2.2,z+2.2,.19,'Turf')
            for k in range(int((b-a)/4)):
                x=a+2+k*4
                prop(s,f'Forecourt/Palm{j}_{k}','date_palm',(x,.19,z+.6*(-1)**k),
                     75*k+21*j,.71+.11*((j+k)%4))
                prop(s,f'Forecourt/LowPlant{j}_{k}','park_shrub',(x+.9,.19,z-1.4),k*34,.75)
        # One continuous garden, with the central walkway left clear.
        slab('Forecourt/GreenLink',-132,-118,-19.8,-18.2,.19,'Turf')
        surface(s,'Forecourt/WestBorder',[(-148,-31.65),(-135,-35.0),(-135,-31.8),(-118,-31.8),(-118,-31),(-148,-31)],'Turf',.19)
        slab('Forecourt/EastBorder',-141,-118,-25,-24.2,.19,'Turf')
        for x in [-113,-112.6,-100,-99.6,-60]:
            start=max(-44.8,-40.15-(x+117)*.255)
            s.box('Plaza/Inlay/X'+str(x).replace('.','_'),(x,.182,(start-12)/2),(.13,.004,-12-start),'Brick')
        for z in [-43,-42.6,-14,-13.6]:
            start=-105 if z<-40 else -116.5
            s.box('Plaza/Inlay/Z'+str(z).replace('.','_'),((start-58.5)/2,.183,z),(-58.5-start,.004,.13),'Brick')
        # Paired palm gardens flank the western approach, leaving the central axis open.
        for j,z in enumerate([-37.3,-18]):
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
        build(s,mosque=True)
        villa(s)
        garden(s,'Gardens/IslandApproach',-191,-181,19.3,38)
        garden(s,'Gardens/East',-150,-134,37,47)
        garden(s,'Gardens/Loop',-237,-211,-18,-9.5)
        for j,(a,b) in enumerate([(-245,-206),(-192,-161),(-150,-22),(-17,0)]):
            edge(s,'South'+str(j),a,b,15.9,1,[2.1,3.4,4.7,3][j],True)
        for j,(a,b) in enumerate([(-117,-84),(-72,-58),(-55,-26),(-17,0)]):
            edge(s,'North'+str(j),a,b,-10,-1,2,True)
        # Follow both outside edges of the exposed bed. The loop throat,
        # steps, station lip and the asphalt crossing stay open.
        for j,(a,b,z,side,drift) in enumerate([
                (-109,0,1.05,-1,0),(-151,-132,.64,-1,.06),
                (-236,-226,-7.85,-1,.10),(-226,-209,-7.75,-1,2.3),
                (-236,-226,.31,1,.35),(-226,-209,.66,1,2.1),
                (-190,-181,5.05,1,1.02),(-169,-155,7.25,1,.84),
                (-155,-145,8.09,1,-.32),(-145,0,7.77,1,.69)]):
            if j == 1:  # extended Qaed platform occupies this former fence run
                continue
            edge(s,'Boundary'+str(j),a,b,z,side,.45,drift=drift,rail=True)
    else:
        slab('Asphalt/Boulevard',0,300,-12,18,0,'Road')
        slab('Asphalt/ChampollionNorth',191,207,-37,-12,0,'Road')
        slab('Asphalt/ChampollionSouth',191,207,18,48,0,'Road')
        for j,(a,b) in enumerate([(0,10),(19,32),(41,191),(207,300)]):
            edge(s,'North'+str(j),a,b,-10,-1,3.55,True,drift=-1 if a==207 else 0)
        for j,(a,b) in enumerate([(0,86),(96,191),(207,230),(239,256),(264,276),(285,300)]):
            edge(s,'South'+str(j),a,b,14.3 if a>=207 else 15.9,1,2.25 if a>=207 else (5.45 if a==0 else 3.5),True)
        for j,(a,b,z,side,dz) in enumerate([(0,190,1.05,-1,0),(0,135,8.46,1,.72),
                                             (261,300,.16,-1,-.59),(208,300,8.47,1,-1.39)]):
            edge(s,'Boundary'+str(j),a,b,z,side,.45,rail=True,drift=dz)
        garden(s,'Gardens/CollegeApproach',26,43,21.35,36)
        garden(s,'Gardens/CollegeWest',46,84,21.35,28.6)
        garden(s,'Gardens/Champollion',208,235,33,46)
        garden(s,'Gardens/NorthApproach',-14,9,-31,-13.55)
        garden(s,'Gardens/NorthCourt',19,31,-31,-13.55)
        build(s)
    for j,x in enumerate(range(-122 if i==1 else 5,-4 if i==1 else 294,7)):
        if abs(x-199)<13 or 84<x<99 or 228<x<242 or 254<x<267 or 274<x<286:
            continue
        prop(s,'Parking/Auto'+str(j),'parked_car_taxi' if j%4==1 else 'parked_car_sedan',
             (x,0,14.55 if x<207 else 13.15),90)
    return s

if __name__=='__main__':
    out=Path('scenes/world/east' if '--publish' in sys.argv else '.godot/east_review')
    out.mkdir(exist_ok=True,parents=True)
    for i in [1,2]:
        street(i).save(out/f'street_0{i}.tscn')
