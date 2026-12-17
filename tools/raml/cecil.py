"""Medium-detail exterior of the Cecil, facing the crossing and tram approach."""
from math import sin, cos, radians
from urban import materials, balcony


def build(s):
    materials(s)
    s.mat("TerraCotta","a64932",pbr="plaster")
    s.box("Masonry",(0,11.55,0),(29.8,23.1,36.8),"Facade1",collision=True)
    s.box("Cornice",(0,22.85,0),(30.55,.55,37.55),"Ashlar")
    s.box("RoofBand",(0,22.55,0),(30.33,.19,37.33),"TerraCotta")
    s.box("Penthouse",(-1,24.1,-3),(19,2.2,13),"IvoryStucco")
    for dx in (-1,1):
        for dz in (-1,1):
            p=s.group(f"Turrets/Corner{dx}_{dz}",(dx*13.35,23,dz*16.85))
            s.box(p+"/Pier",(0,.81,0),(3.2,1.65,3.2),"Ashlar")
            s.cyl(p+"/Cap",(0,1.96,0),2.5,.72,"TerraCotta",(0,45,0),.28,4)
    for title,angle,width,offset,n in [('Trams',0,29.8,18.4,7),('Safiya',90,36.8,14.9,9),
                                       ('North',180,29.8,18.4,7),('West',-90,36.8,14.9,9)]:
        p=s.group(title,(sin(radians(angle))*offset,0,cos(radians(angle))*offset),(0,angle,0))
        s.box(p+'/Crown',(0,23.44,0),(width,.86,.38),'IvoryStucco')
        for f in range(5):
            y=4.85+f*3.55
            s.box(p+f'/Band{f}',(0,y,.095),(width,.25,.33),'Ashlar')
            if angle in (0,90) and f in (1,4):
                balcony(s,p+f'/Loggia{f}',y+.2,width*.48)
        pitch=(width-1)/n
        for j in range(n):
            q=s.group(p+f"/Bay{j}",((j-n//2)*pitch,0,0))
            s.box(q+"/Glazing",(0,2.22,.035),(pitch-.41,4.44,.06),'Glass')
            s.box(q+"/Mullion",(0,1.92,.104),(.095,3.84,.15),'TrimGold')
            s.box(q+"/Transom",(0,3.05,.104),(pitch-.33,.12,.15),'TrimGold')
            for side in [-1,1]:
                s.box(q+f"/Pier{side}",(side*(pitch/2-.11),2.3,.21),(.29,4.6,.62),'Ashlar')
            if angle in (0,90):
                for k in range(13):
                    t=180*k/12
                    s.box(q+f"/Voussoir{k}",(1.75*cos(radians(t)),2.96+1.75*sin(radians(t)),.31),
                          (.31,.48,.35),'ChalkTrim',(0,0,t))
            for f in range(5):
                y=6.78+3.55*f
                s.quad(q+f"/Window{f}",(0,y,.04),(1.61,2.52),f"window{(j+f)%4}")
                s.box(q+f"/Sill{f}",(0,y-1.27,.12),(1.88,.15,.36),'Ashlar')
                if angle in (0,90) and j in (0,n-1) and f in (1,2,3,4):
                    balcony(s,q+f"/Balcony{f}",y-1.28,2.04)
        if angle in (0,90):
            s.box(p+'/Sign',(0,5,.46),(11,.77,.3),'Graphite')
            s.node(p+'/Name','Label3D',{'text':'"S T E I G E N B E R G E R    C E C I L"',
                'pixel_size':.006,'font_size':74,'outline_size':0,
                'modulate':'Color(1, 0.91, 0.63, 1)'},(0,5,.63))

