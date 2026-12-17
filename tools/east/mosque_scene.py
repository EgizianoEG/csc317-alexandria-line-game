"""Initial Godot placements for mosque.py. Normal map rebuilds must not run this."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/raml"))
from scene import Scene, vec

s = Scene("QaaedIbrahim")
s.nodes["."] += "script = "+s.ext("Script","res://scripts/world/east/street_batch.gd")+"\n"
# Use the relief, not the heavily stained albedo, of the limestone scan.
s.materials["Sandstone"] = s.sub("StandardMaterial3D", {
    "resource_name":'"Sandstone"', "albedo_color":"Color(0.73,0.65,0.53,1)",
    "normal_enabled":"true", "normal_scale":.25, "roughness":.89,
    "normal_texture":s.ext("Texture2D","res://assets/textures/pbr/limestone/normal_gl.jpg"),
    "uv1_triplanar":"true", "uv1_scale":vec([.32]*3)})
s.mat("Trim", "#cdbb9e", .85)
s.mat("Recess", "#aa8765", .91)
s.mat("Marble", "#eee6d7", .52)
s.mat("Screen", "#577668", .48, .5)
s.mat("Glass", "#162427", .23, .25)
s.mat("Oak", "#533428", .68)
s.mat("Tiles", "#ad5833", .77)
s.mat("Bronze", "#463f34", .38, .58)
s.mat("Opal", "#ecf4ee", .36, emission=.4)


def kit(path, name, pos, mat, scale=(1,1,1), distance=None, rot=(0,0,0)):
    file = f"res://assets/models/world/east/mosque/{name}.obj"
    props = dict(mesh=s.ext("ArrayMesh", file), material_override=s.materials[mat])
    if distance:
        props.update(visibility_range_end=distance, visibility_range_end_margin=5,
                     cast_shadow=0)
    if scale != (1,1,1):
        props["scale"] = vec(scale)
    s.node(path,"MeshInstance3D",props,pos,rot)


def entrance(parent):
    # The clear space between the piers is open to a recessed door. The
    # continuous ramp follows the visible stair nosings to avoid snagging.
    p = s.group(parent+"/Entrance", (0,0,11.8)) + "/"
    wall = 1.2
    s.box(p+"Landing", (0,.6,wall*.5), (3.6,1.2,wall), "Marble", collision=True)
    kit(p+"Stair", "marble_stair", (0,0,wall), "Marble")
    s.node(p+"Stair/Body", "StaticBody3D", {"collision_layer":17, "collision_mask":0})
    # Follow the flared stair cheeks, including the level top tread.
    for name,start,end in [("Top",(1.94,1.2,0),(1.94,1.2,.68)),
                           ("Slope",(1.94,1.2,.68),(3.2,.15,2.5))]:
        points = [f"{sign*w}, {y}, {z}" for w,h,z in (start,end)
                  for sign in (-1,1) for y in (0,h)]
        shape = s.sub("ConvexPolygonShape3D",{
            "points":"PackedVector3Array("+", ".join(points)+")"})
        s.node(p+"Stair/Body/"+name, "CollisionShape3D", {"shape":shape})
    for side, x in [("Left",-1),("Right",1)]:
        pier = s.box(p+side+"Pier",(2.9*x,8.4,wall*.5),
                     (2.2,16.8,wall),"Sandstone",collision=True)
        s.box(pier+"/Base",(0,-7.8,.05),(2.28,1.2,wall+.1),"Trim")
        s.box(pier+"/OuterBand",(.76*x,.05,wall*.5),(.27,14,.22),"Trim")
    s.box(p+"Head",(0,11.5,wall*.5),(3.6,10.6,wall),"Sandstone")
    s.box(p+"DoorFrame",(0,3.38,.045),(3.36,4.36,.09),"Bronze")
    kit(p+"TimberDoor","coffered_door",(0,1.25,.09),"Oak")
    kit(p+"CarvedArch","portal_reveal",(0,1.2,wall),"Trim")
    kit(p+"Transom","transom",(0,1.2,wall+.01),"Glass")
    kit(p+"Lattice","portal_screen",(0,6.2,wall+.1),"Screen",distance=100)
    s.box(p+"Lintel",(0,5.89,wall*.5),(3.6,.62,wall),"Recess")
    s.box(p+"Lantern",(0,5.26,.19),(.35,.28,.25),"Opal")
    s.box(p+"Panel",(0,15.2,wall+.01),(5.4,.61,.11),"Recess")
    kit(p+"FriezeCarving","window_screen",(2.55,15.2,wall+.08),"Trim",
        (.5,1.15,1),distance=85,rot=(0,0,90))
    for y,w,h,d in [(14.8,5.7,.17,.17),(15.6,6,.15,.2),(16.55,8.25,.27,.29)]:
        s.box(p+"Course"+str(int(y*100)),(0,y,wall),(w,h,d),"Trim")
    kit(p+"Frieze","corbels",(0,16.5,wall),"Trim",distance=145)
    kit(p+"Parapet","portal_crown",(0,16.8,wall-.32),"Trim")


def window(parent, i, x):
    p = s.group(f"{parent}/Window{i}",(x,3.1,11.8))+"/"
    kit(p+"CarvedFrame","lancet_carving",(0,0,.01),"Trim",distance=130)
    kit(p+"Pane","lancet",(0,.08,.02),"Glass")
    kit(p+"Grille","window_screen",(0,.1,.11),"Screen",distance=85)
    s.box(p+"Sill",(0,-.04,.15),(1.65,.16,.35),"Recess")


def hall():
    s.box("Hall/Foundation",(0,.6,0),(23.6,1.2,23.6),"Recess",collision=True)
    s.box("Hall/PrayerRoom",(0,7.35,0),(23.6,12.3,23.6),"Sandstone",collision=True)
    for y,w,h,mat in [(12.2,23.85,.49,"Recess"),(12.53,24,.17,"Trim"),
                       (13.28,24.2,.3,"Trim"),(13.6,24.34,.2,"Sandstone")]:
        s.box(f"Hall/Course{int(y*100)}",(0,y,0),(w,h,w),mat)
    for name, yaw in [("Forecourt",0),("Railway",90),("Rear",180),("Seaward",-90)]:
        g = s.group(name,rot=(0,yaw,0))
        if name != "Rear":
            entrance(g)
        if name in ("Seaward","Forecourt"):
            x = 7.35 if name=="Seaward" else -7.35
            kit(g+"/TowerWindow","lancet",(x,3.2,11.85),"Glass",(.64,1,1))
            kit(g+"/TowerFrame","lancet_carving",(x,3.2,11.83),"Trim",(.55,1,1),distance=135)
            kit(g+"/TowerGrille","window_screen",(x,3.22,11.95),"Screen",(.64,1,1),distance=85)
            kit(g+"/TowerCrown","portal_crown",(x,13.7,11.55),"Trim",(.86,1,1))
            window(g,0,5.95 if name=="Forecourt" else -5.95)
            window(g,1,9.7 if name=="Forecourt" else -9.7)
        else:
            offsets = [-9.7,-5.95,5.95,9.7] if name != "Rear" else [-10,-6,-2,2,6,10]
            for i,x in enumerate(offsets):
                window(g,i,x)
        for j,x in enumerate((-7.9,0,7.9)):
            if (name!="Rear" and j==1) or (name=="Forecourt" and j==0) or (name=="Seaward" and j==2):
                continue
            kit(g+f"/Parapet{j}","portal_crown",(x,13.7,11.55),"Trim",(1.04,1,1))

    # The aerial shows a tiled, low hipped drum with a smaller upper tier.
    for i,(lo,hi,r1,r2,mat) in enumerate([
        (13.5,16,7.2,7.2,"Sandstone"),(16,16.32,7.2,7.6,"Trim"),
        (16.32,17.7,7.65,4.2,"Tiles"),(17.7,18.15,4.2,4.2,"Sandstone"),
        (18.15,19,4.4,2.55,"Tiles"),(19,19.4,2.55,.08,"Tiles"),
        (19.4,20.3,.15,.02,"Bronze")]):
        s.cyl(f"Roof/Tier{i}",(0,(hi+lo)/2,0),r1,hi-lo,mat,top=r2,segments=12)


def tower():
    g = s.group("Minaret",(-9.2,0,9.2))
    s.box(g+"/ClockBase",(0,16.8,0),(5.2,6.6,5.2),"Sandstone")
    s.box(g+"/Coping",(0,20.2,0),(5.4,.21,5.4),"Trim")
    for i in range(4):
        p = s.group(g+f"/Clock{i}",rot=(0,90*i,0))+"/"
        s.box(p+"Border",(0,17.33,2.63),(2.78,2.78,.14),"Recess")
        s.box(p+"Surround",(0,17.33,2.72),(2.56,2.56,.12),"Trim")
        s.cyl(p+"Opal",(0,17.33,2.81),1.13,.09,"Opal",(90,0,0),segments=48)
        kit(p+"Dial","dial",(0,17.33,2.86),"Glass")

    # The half-sector yaw centers the flat face of each octagon on its window.
    levels = [
        (20.305,3.62,"Trim",4),(21.7,2.31,"Sandstone",8),
        (34.4,2.31,"Recess",8),(34.73,2.4,"Trim",8),
        (35.05,2.4,"Sandstone",8),(36.3,2.34,"Trim",8),
        (36.55,2.4,"Recess",8),(36.74,2.6,"Trim",8),
        (38.1,3.05,"Sandstone",8),(38.5,3.14,"Trim",8),
        (38.77,3.23,"Sandstone",8),(39.95,3.02,"Trim",8),
        (40.15,3.02,"Sandstone",8),(40.15,1.93,"Sandstone",8),
        (46.5,1.93,"Recess",8),(46.73,2.01,"Bronze",8),
        (47.75,2.01,"Trim",8),(47.95,1.98,"Sandstone",8),
        (51.55,1.72,"Trim",8),(51.9,1.72,"Sandstone",8),
        (54.3,1.72,"Trim",8),(54.8,2.07,"Sandstone",8),
        (54.95,1.5,"Sandstone",8),(57.35,1.5,"Trim",8),
        (57.87,1.82,"Sandstone",8),(58.2,1.34,"Sandstone",16),
        (61,1.34,"Trim",16),(61.42,1.55,"Sandstone",16),
        (61.8,1.26,"Trim",16),(62.95,1.05,"Trim",16),
        (63.6,.68,"Trim",16),(64,.17,"Bronze",12),(66,.08,"Bronze",12)]
    for i,((lo,r,mat,n),(hi,top,_,_)) in enumerate(zip(levels,levels[1:])):
        if hi > lo:
            s.cyl(g+f"/Course{i:02}",(0,(lo+hi)/2,0),r,hi-lo,mat,
                  (0,180/n,0),top=top,segments=n)
    for j in range(8):
        p = s.group(g+f"/Facet{j}",rot=(0,j*45,0))+"/"
        if j%2==0:
            kit(p+"Lancet","lancet",(0,25,2.14),"Glass",(.73,1.73,1))
            kit(p+"Hood","lancet_carving",(0,25,2.14),"Trim",(.6,1.64,1),distance=145)
            s.box(p+"Perch",(0,24.75,2.49),(1.83,.36,.91),"Trim")
            kit(p+"Brackets","corbels",(0,24.59,2.43),"Trim",(.24,1.6,1),distance=145)
        kit(p+"Gallery","corbels",(0,38.6,2.67),"Trim",(.33,2.5,1),distance=180)
        s.box(p+"Balustrade",(0,39.42,2.86),(1.82,.67,.14),"Recess")
        for i,(y,d,w,h) in enumerate([(40.18,1.79,.65,.48),(51.92,1.6,.71,.43),(55,1.4,.65,.43)]):
            kit(p+f"/Opening{i}","lancet",(0,y,d),"Glass",(w,h,1))
        for i,(y,d) in enumerate([(54.8,1.72),(57.87,1.57),(61.42,1.27)]):
            s.box(p+f"/Buttress{i}",(.51,y-.3,d),(.2,.72,.35),"Trim",(18,0,0))
    for i,y in enumerate((64.4,65.05)):
        s.cyl(g+f"/Bead{i}",(0,y,0),.4-i*.08,.42,"Bronze",top=.32-i*.08)
    kit(g+"/Ring","finial_ring",(0,66.42,0),"Bronze",rot=(0,32,-12))


if __name__ == "__main__":
    scene = ROOT / "scenes/world/east/mosque.tscn"
    if scene.exists() and "--reset" not in sys.argv:
        raise RuntimeError("Edit the saved scene, or use --reset to discard edits.")
    scene.parent.mkdir(parents=True, exist_ok=True)
    hall()
    tower()
    s.save(scene)
