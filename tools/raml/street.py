"""Station forecourt, streets, transit furniture and the exterior fence line."""
from math import atan2, degrees, dist, ceil, cos, sin, radians
from rail import routes, sample
from scene import vec

PROPS = "res://assets/models/world/props/"
FENCE = "res://assets/models/world/raml/street/fence.obj"


def build(s):
    asphalt = s.mat("Weathered asphalt", "9d9b96", 1, pbr="asphalt", tile=5)
    paving = s.mat("Warm granite", "fff0d8", .82, pbr="paving", tile=3)
    brick = s.mat("Fired pavers", "df9a78", .92, pbr="paving", tile=1.65)
    border = s.mat("Rose granite", "985b47", .71, pbr="limestone", tile=1.6)
    edge = [s.mat("Ochre paint","ffca37", .89,pbr="plaster",tile=1.2),
            s.mat("Tar paint","302f31", .83,pbr="plaster",tile=1.2)]
    white = s.mat("Crosswalk", "fffce6", .76,pbr="plaster",tile=2)
    metal = s.mat("Graphite enamel","44484b",.44,.46)
    iron = s.mat("Fence enamel","676b6e",.53,.38)
    copper = s.mat("Brass","c59254",.36,.65)
    glass = s.mat("Opal","fff1cd",.3,emission=.38)
    wood = s.mat("Teak","994e28",.68)
    lines = routes()

    def slab(path,x1,x2,z1,z2,mat,top=.2,depth=.24):
        s.box(path,((x1+x2)/2,top-depth/2,(z1+z2)/2),(x2-x1,depth,z2-z1),mat,collision=True)

    def curb(path,a,b,width=.24,height=.20,fence=False):
        # Local +X runs along the stones. Fences are specified by street boundary,
        # never by which side of an individual track is being drawn.
        length = dist(a,b)
        s.group(path,(a[0],0,a[1]),(0,-degrees(atan2(b[1]-a[1],b[0]-a[0])),0))
        count = ceil(length/1.04)
        step = length/count
        for i in range(count):
            s.box(f"{path}/Stone{i:03}",((i+.5)*step,height/2,0),
                  (step-.003,height,width),edge[i%2])
        if fence:
            bays = round(length/2.5)
            for i in range(bays):
                s.node(f"{path}/Railing{i:02}", "MeshInstance3D",
                       {"mesh":s.ext("Mesh",FENCE), "material_override":iron,
                        "scale":vec([length/bays/2.5,1,1]),"visibility_range_end":165},
                       ((i+.5)*length/bays,height,0),groups=["raml_street_fence"])
            s.box(path+"/EndPost",(length,.68,0),(.09,.96,.09),iron)
            s.node(path+"/Barrier","StaticBody3D",{"collision_layer":9})
            s.node(path+"/Barrier/Shape","CollisionShape3D",
                   {"shape":s.sub("BoxShape3D",{"size":vec([length,1.15,.1])})},(length/2,.575,0))

    def prop(path,name,pos,rot=0,scale=1):
        s.node(path,"MeshInstance3D",{"mesh":s.ext("ArrayMesh",PROPS+name+".res"),
               "scale":vec([scale]*3),"visibility_range_end":155},pos,(0,rot,0))

    slab("Carriageway/Precinct",-108,110,-39,41,asphalt,0,.04)
    # Extend pavement to the edges of the adjoining map without raising the track.
    for i,(a,b,z1,z2) in enumerate([(-318,-244,-58,-19),(-244,-108,-31,-5),(110,168,-11,10)]):
        slab("Carriageway/Approach"+str(i),a,b,z1,z2,asphalt,-.001,.039)

    slab("Forecourt/Plaza",-45.5,-.5,-8,15.05,paving)
    slab("Forecourt/WestWalk",-47.15,-45.5,-8,15.05,brick)
    s.instance("Platforms/Ends","res://scenes/world/raml/platform_ends.tscn")
    slab("Platforms/Bahri",-.5,50,-8,-1.47,brick)
    slab("Platforms/Saad",-.5,50,5.47,11.53,brick)
    for i,z in enumerate([-7.98,-1.47,5.47,11.53]):
        curb("Platforms/Coping"+str(i),(-.5,z),(50,z),.24,.207)
    for i,z in enumerate([-7.55,-2.1,6.1,10.9]):
        s.box("Platforms/Inset"+str(i),(24.75,.203,z),(50.5,.006,.075),white)
    for i,z in enumerate([-6.65,-6.38,11.9,12.17]):
        s.box("Forecourt/Inlay"+str(i),(-19,.202,z),(36,.004,.09),border)
    for i,x in enumerate([-35.7,-35.43,-14.35,-14.08]):
        s.box("Forecourt/Return"+str(i),(x,.202,2.76),(.09,.004,18.44),border)
    # Outer curbs end before the crossings. The entire interior stays open.
    curb("Boundaries/Saad",(-.5,15),(80,15),.5,.2,True)
    curb("Boundaries/Plaza",(-47.15,15),(-.5,15),.32,.205)
    curb("Boundaries/Mural",(-47.15,-8),(-47.15,15))
    curb("Boundaries/NorthPlaza",(-47.15,-8),(-.5,-8),.24,.205)
    curb("Boundaries/Eskandar",(-23,-16.35),(53,-16.35),.5,.2,True)
    curb("Boundaries/EskandarWest",(-43,-18.35),(-23,-16.35),.5,.2,True)
    curb("Boundaries/EskandarEast",(53,-16.35),(82,-12.9),.5,.2,True)
    curb("Boundaries/HotelSide",(-103,-26.25),(-68,-22.65),.5,.2,True)
    curb("Boundaries/HotelReturn",(-103,-16.6),(-68,-13.1),.5,.2,True)
    s.instance("Squares","res://scenes/world/raml/squares.tscn")
    for name,x1,x2,z,sign in [('BahriWest',-45,25,-27,1),('BahriEast',32,84,-27,1),
                              ('SaadWest',-45,0,28,-1),('SaadEast',9,84,28,-1),
                              ('Cecil',-103,-68,-35,1)]:
        ze=z+sign*1.7
        slab('Walks/'+name,x1,x2,min(z,ze),max(z,ze),brick)
        curb('Curbs/'+name,(x1,ze),(x2,ze),.27,.205)
        for x,side in [(x1,'Left'),(x2,'Right')]:
            if x==84: # The arc and return are built in squares.py.
                continue
            zo=z-sign*11
            slab('Walks/'+name+side,x-(0 if side=='Right' else 1.6),
                 x+(0 if side=='Left' else 1.6),min(ze,zo),max(ze,zo),brick)
            xc=x+(-1.6 if side=='Left' else 1.6)
            curb('Curbs/'+name+side,(xc,ze),(xc,zo))
    # Oblique Safiya median, bordered on both sides. Separate islands at rail crossing.
    for i,(start,end) in enumerate([(-8.2,11.8),(29,40),(-38,-28)]):
        name=f"Safiya/Island{i}"
        s.group(name,(-56+.09*start,0,start),(0,5.14,0))
        length=end-start
        slab(name+"/Pavers",-.73,.73,0,length,brick,.18)
        for side in [-1,1]:
            curb(name+("/West" if side<0 else "/East"),(.74*side,0),(.74*side,length))
        for j,z in enumerate([0,length]):
            curb(name+"/Tip"+str(j),(-.86,z),(.86,z))
        if i==0:
            for j,z in enumerate([4,14]):
                prop(name+"/Palm"+str(j),"date_palm",(0,.18,z),j*85,.8)

    def zebra(name,x,z,count,angle=0):
        s.group("Crossings/"+name,(x,.008,z),(0,angle,0))
        for i in range(count):
            s.box(f"Crossings/{name}/Stripe{i:02}",(0,0,(i-(count-1)/2)*.88),(3.15,.012,.44),white)
    for name,x,z,n,a in [('Plaza',-39,20.75,12,0),('Station',-5,20.75,12,0),
                         ('Saad',82,20.75,12,0),('Bahri',81,-18.8,12,0),
                         ('Hotel',-70,-27.55,11,0),('SafiyaSouth',-55.5,13.8,18,90),
                         ('East',94,15,13,90),
                         ('West',94,-12,15,90),('NorthShops',28.5,-30,6,90),
                         ('SouthShops',4.5,30,8,90)]:
        zebra(name,x,z,n,a)
    for i in range(20):
        x=-34+5.8*i
        if abs(x+5)>3:
            s.box(f"Markings/Saad{i}",(x,.006,20.8),(2.6,.009,.12),white)
        s.box(f"Markings/Eskandar{i}",(x,.006,-21.15),(2.6,.009,.12),white)
    for i,x in enumerate(range(-43,0,2)):
        if abs(x+39)>2 and abs(x+5)>2:
            prop(f"Forecourt/Bollard{i}","bollard",(x,.2,14.52))
    for i,(x,z) in enumerate([(-30,-4.75),(-18,10),(-31,10),(-18,-4.75)]):
        p=f"Forecourt/Garden{i}"
        s.group(p,(x,.2,z),(0,180 if z<0 else 0,0))
        s.box(p+"/Stone",(0,.25,0),(3.25,.5,1.22),paving,collision=True)
        s.box(p+"/Lip",(0,.525,0),(3.34,.09,1.31),border)
        s.box(p+"/Soil",(0,.571,0),(3.04,.01,1.06),edge[1])
        for j in range(5):
            prop(p+f"/Shrub{j}","park_shrub",((j-2)*.57,.57,0),j*65,.48)
        for j in [-1,1]:
            s.box(p+f"/Leg{j}",(j,.2,-.89),(.12,.4,.47),metal)
        for j in range(4):
            s.box(p+f"/Slat{j}",(0,.441,-.73-j*.12),(2.56,.069,.104),wood)

    for i,(x,z) in enumerate([(-34,-6.9),(-24,-6.9),(-14,-6.9),(-34,13.4),(-24,13.4),(-14,13.4)]):
        p=f"Lanterns/Standard{i}"
        s.group(p,(x,.2,z))
        s.cyl(p+"/Base",(0,.29,0),.19,.58,metal,top=.104)
        s.cyl(p+"/Stem",(0,2,0),.076,3.1,metal,top=.046)
        for j,y in enumerate([.57,.75,2.85,3.37,3.55]):
            s.cyl(p+f"/Ring{j}",(0,y,0),.095,.065,copper)
        for sign in [-1,1]:
            q=p+("/East" if sign>0 else "/West")
            s.beam(q+"/Brace",(0,2.94,0),(.44*sign,3.46,0),.028,metal)
            s.beam(q+"/Bracket",(0,3.47,0),(.54*sign,3.47,0),.04,metal)
            s.cyl(q+"/Glass",(.54*sign,3.73,0),.106,.46,glass,top=.197,segments=6)
            s.cyl(q+"/Hood",(.54*sign,4.04,0),.235,.17,metal,top=.04,segments=6)
            s.cyl(q+"/Finial",(.54*sign,4.17,0),.045,.109,copper,top=.008)
            for j in range(6):
                u,v=cos(radians(60*j)),sin(radians(60*j))
                s.beam(q+f"/Rib{j}",(.54*sign+.106*u,3.5,.106*v),
                       (.54*sign+.197*u,3.96,.197*v),.012,metal)
        if i==1:
            s.node(p+"/Light","OmniLight3D",{"light_color":"Color(1, 0.72, 0.38, 1)",
               "light_energy":.85,"omni_range":6.8,"distance_fade_enabled":"true",
               "distance_fade_begin":42},(0,3.7,0))
    for row,(z,sign) in enumerate([(-25.7,1),(26.7,-1)]):
        for i,x in enumerate([-43,-23,-3,17,37,57,77]):
            p=f"Streetlights/Row{row}/Lamp{i}"
            s.group(p,(x,.2,z),(0,0 if sign>0 else 180,0))
            s.cyl(p+"/Foot",(0,.4,0),.135,.8,metal,top=.09)
            s.cyl(p+"/Pole",(0,3.84,0),.087,6.3,iron,top=.045)
            s.beam(p+"/Elbow",(0,6.95,0),(0,7.31,.48),.047,iron)
            s.beam(p+"/Arm",(0,7.31,.48),(0,7.49,1.7),.042,iron)
            s.box(p+"/Head",(0,7.47,1.77),(.34,.13,.78),metal)
            s.box(p+"/Lens",(0,7.39,1.77),(.29,.052,.69),glass)
    for i,x in enumerate([-32,-24,-16,8,18,25,44,50,63,71]):
        name = "parked_car_taxi" if i in (0,4,6,9) else "parked_car_sedan"
        z = 25 if i%3 or x==25 else -24
        prop(f"Parking/Car{i}",name,(x,0,z),90 if z>0 else -90)
    sign = s.mat("Enamel station map", "ffffff", .46,
                 texture="res://assets/textures/world/sign_raml_station.png")
    for i,z in enumerate([-4.025,8.025]):
        for j,x in enumerate([8.6,36.6]):
            name=f"Signs/Platform{i}_{j}"
            s.group(name,(x,3.34,z),(0,90,0))
            s.box(name+"/Frame",(0,0,0),(2.52,.68,.092),metal)
            for k in [-1,1]:
                s.box(name+f"/Hanger{k}",(.97*k,.50,0),(.04,.33,.04),iron)
                s.quad(name+f"/Face{k}",(0,0,.047*k),(2.42,.605),sign,(0,90-90*k,0))
    overhead(s, lines, iron, metal, glass)


def overhead(s, lines, iron, wire, porcelain):
    # Span wires at street edges avoid masts between the rails or in the crossings.
    sites = [-314,-286,-257,-229,-200,-174,-148,-122,-96,-69,-42,-21,
             .6,12,30,48,65,82,103,120,136,152,166]
    for i,x in enumerate(sites):
        tracks = [sample(p,x) for p in lines.values() if p[0][0]<=x<=p[-1][0]]
        low, high = min(tracks), max(tracks)
        left = low-2.4
        right = 15 if 0<x<=80 else high+2.5
        p=f"Power/Span{i:02}"
        for label,z in (("North",left),("South",right)):
            q=p+"/"+label
            s.group(q,(x,0,z))
            s.cyl(q+"/Base",(0,.52,0),.155,1.04,iron,top=.116)
            s.cyl(q+"/Mast",(0,4,0),.111,6.25,iron,top=.078)
            s.cyl(q+"/Collar",(0,6.61,0),.133,.13,wire)
            s.cyl(q+"/Cap",(0,7.18,0),.104,.14,iron,top=.026)
            end=z+(.43 if label=="North" else -.43)
            s.beam(q+"/Insulator",(0,6.61,0),(0,6.61,end-z),.048,porcelain)
        s.beam(p+"/Tie",(x,6.61,left),(x,6.61,right),.015,wire)

    for edge,knots in lines.items():
        name="Contact/"+edge.split("__")[-1]
        a,b=knots[0][0],knots[-1][0]
        anchors=[a]+[x for x in sites if a<x<b]+[b]
        for i,(x0,x1) in enumerate(zip(anchors,anchors[1:])):
            p=f"{name}/Section{i:02}"
            z0,z1=sample(knots,x0),sample(knots,x1)
            if x0 in sites:
                s.beam(p+"/Anchor",(x0,5.62,z0),(x0,6.61,z0),.015,wire)
            steps=max(1,ceil((x1-x0)/5))
            start=(x0,5.62,z0)
            top=(x0,6.61,z0)
            for k in range(1,steps+1):
                t=k/steps
                x=x0+(x1-x0)*t
                z=sample(knots,x)
                end=(x,5.62,z)
                y=6.61-1.65*t*(1-t)
                s.beam(p+f"/Contact{k}",start,end,.014,wire)
                s.beam(p+f"/Messenger{k}",top,(x,y,z),.012,wire)
                if k<steps:
                    s.beam(p+f"/Dropper{k}",end,(x,y,z),.009,wire)
                start=end
                top=(x,y,z)



def platform_ends(s):
    # Both terminal platforms meet the plaza at grade on the west.
    # Return each painted edge away from the rails at the east end.
    brick=s.mat("Brick","df9a78",.92,pbr="paving",tile=1.65)
    stone=s.mat("Stone","fff0d8",.82,pbr="limestone",tile=1.6)
    black=s.mat("Tar","302f31",.83,pbr="plaster",tile=1.2)
    for name,a,b in [("Bahri",-8.10,-1.35),("Saad",5.35,11.65)]:
        s.group(name,(50,0,(a+b)/2))
        half=(b-a)/2
        def arc(side,r):
            return [(r*sin(radians(i*9)),side*(half-.65+r*cos(radians(i*9)))) for i in range(11)]
        def prism(key,points,material,h):
            data=", ".join(f"{x:.6f},{-z:.6f}" for x,z in points)
            s.node(name+"/"+key,"CSGPolygon3D",dict(polygon=f"PackedVector2Array({data})",
                   depth=h+.04, material=material, use_collision="true",collision_layer=9),(0,h,0),(-90,0,0))
        for side in [-1,1]:
            prism("Return"+str(side),arc(side,.65)+arc(side,.41)[::-1],black,.207)
        prism("Landing",arc(-1,.41)+[(.65,-half+.65),(.65,half-.65)]+arc(1,.41)[::-1],brick,.2)
        s.box(name+"/Step",(.84,.05,0),(.38,.10,2*half-1.4),stone,collision=True)
