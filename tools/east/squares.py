"""Small public gardens and rounded sidewalks, generated as editable Godot nodes."""
import math
from pathlib import Path
from streets import Scene, ficus

def surface(s, name, outline, finish, h=.18, collision=True):
    pts=", ".join(f"{x:.5f},{-z:.5f}" for x,z in outline)
    s.node(name,"CSGPolygon3D",dict(polygon=f"PackedVector2Array({pts})",
        depth=h+.04, material=s.materials[finish],use_collision=str(collision).lower(),
        collision_layer=25),(0,h,0),(-90,0,0))

def arc(cx,cz,r,start):
    return [(cx+r*math.cos(math.radians(start+9*i)),cz+r*math.sin(math.radians(start+9*i))) for i in range(11)]

def rounded(a,b,c,d,r):
    return arc(b-r,c+r,r,-90)+arc(b-r,d-r,r,0)+arc(a+r,d-r,r,90)+arc(a+r,c+r,r,180)

def garden(s,name,a,b,c,d,walk=.18):
    # Paved perimeter and a clear central through walk between the beds.
    surface(s,name+'/Walk',rounded(a,b,c,d,1.65),'Pavers',walk)
    if d-c>b-a:
        beds=[(a+1.5,b-1.5,c+1.5,(c+d)/2-1.1),(a+1.5,b-1.5,(c+d)/2+1.1,d-1.5)]
    else:
        beds=[(a+1.5,(a+b)/2-1.1,c+1.5,d-1.5),((a+b)/2+1.1,b-1.5,c+1.5,d-1.5)]
    for k,(l,r,u,v) in enumerate(beds):
        path=name+'/Bed'+str(k)
        surface(s,path+'/Lawn',rounded(l,r,u,v,.85),'Turf',walk+.055)
        count=max(1,round(max(r-l,v-u)/5))
        for i in range(count):
            t=(i+.5)/count
            x=l+(r-l)*(t if r-l>v-u else .5)
            z=u+(v-u)*(.5 if r-l>v-u else t)
            ficus(s,path+'/FicusNitida'+str(i),(x,walk+.055,z),i+3*k)
        x=(l+r)/2
        z=v+.45 if k==0 else u-.45
        if d-c<=b-a: z=v+.43
        s.box(path+'/Seat',(x,walk+.44,z),(2,.10,.48),'Brick',collision=True)
        for j in (-1,1):
            s.box(path+'/Leg'+str(j),(x+j*.73,walk+.19,z),(.2,.4,.42),'Stone')

def raml(s):
    for name,color,pbr in [('Pavers','df9a78','paving'),('Stone','d9c1a2','limestone'),
        ('Turf','729244','grass'),('Brick','995d38','brick'),('Ochre','ffca37','plaster'),('Coal','302f31','plaster')]:
        s.mat(name,color,pbr=pbr,tile=2)
    s.mat('Bark','705a46')
    s.materials['Foliage']=s.sub('StandardMaterial3D',dict(vertex_color_use_as_albedo='true',
        vertex_color_is_srgb='true',roughness=.88,cull_mode=2))
    for name,z,sign in [('Bahri',-27,1),('Saad',28,-1)]:
        def corner(radius):
            return [(84+radius*math.sin(i*math.pi/24),z+sign*(radius+.1)*math.cos(i*math.pi/24)) for i in range(13)]
        surface(s,name+'/Return',[(84,z)]+corner(1.48)+( [(85.48,z-sign*11),(84,z-sign*11)] ),'Pavers',.20)
        inside,outside=corner(1.48),corner(1.72)
        for i in range(4):
            j=3*i
            surface(s,name+'/Arc'+str(i),outside[j:j+4]+inside[j:j+4][::-1],['Coal','Ochre'][i%2],.204)
        for i in range(11):
            a=z-sign*i
            surface(s,name+'/Side'+str(i),[(85.48,a),(85.72,a),(85.72,a-sign),(85.48,a-sign)],['Coal','Ochre'][i%2],.204)
    garden(s,'NorthSquare',98,126,-25,-15.4,.20)
    garden(s,'SouthSquare',97,109.9,16.3,39.8,.20)
    garden(s,'NorthCourt',75,100,-60,-39,.20)
    garden(s,'SouthCourt',71,95,58,68,.20)
    garden(s,'CinemaWalk',124,161,79,91,.20)

if __name__=='__main__':
    s=Scene('Squares')
    raml(s)
    s.save(Path('scenes/world/raml/squares.tscn'))
