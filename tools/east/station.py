"""Seed editable station scenes. Publish explicitly to replace editor work."""
import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "raml"))
from scene import Scene, vec


def part(s, path, model, pos, material, collision=None):
    mesh = s.ext("ArrayMesh", f"res://assets/models/world/east/station/{model}.obj")
    s.mesh(path, pos, (0, 0, 0), mesh, material)
    if collision:
        size, offset = collision
        collider(s, path, size, offset)


def collider(s, path, size, offset):
    s.node(path+"/Body", "StaticBody3D", {"collision_layer":25, "collision_mask":0})
    s.node(path+"/Body/Shape", "CollisionShape3D",
           {"shape":s.sub("BoxShape3D", {"size":vec(size)})}, offset)


def deck(s, qaed):
    # Platform center is the local origin. The running rail is on the -Z side.
    s.box("Platform/Foundation",(0,.039,.13),(48,.454,2.54),"Stone")
    collider(s,"Platform",(48,.508,2.8),(0,.066,0))
    for i in range(12):
        part(s,f"Platform/Tiles{i:02}","terrace",(4*i-22,.32,.13),"Paving")
    for i in range(80):
        part(s,f"Platform/Coping/Block{i:02}","coping",
             (.6*i-23.7,.16,-1.27),"Gold" if i%2 else "Black")
    s.box("Platform/KerbBase",(0,-.094,-1.27),(48,.188,.26),"Stone")
    s.group("StreetEdge",(0,.32,1.27))
    # Keep the ends and kiosk entrances open.
    for side in (-1,1):
        start = 12 if qaed else 5
        for i in range(start,23,2):
            x = side*i
            post = f"StreetEdge/Post{x}"
            s.box(post,(x,.58,0),(.24,1.16,.24),"Cream",collision=True)
            s.box(post+"/Cap",(0,.615,0),(.26,.07,.26),"Stone")
            if i == start:
                continue
            path = f"StreetEdge/Fence{x}"
            s.group(path,(x-side,0,0))
            s.box(path+"/Sill",(0,.117,0),(1.76,.234,.18),"Cream")
            part(s,path+"/Ironwork","fence",(0,.616,0),"Green")
            collider(s,path,(1.76,.98,.10),(0,.49,0))


def kiosk(s, x, color):
    k = f"Kiosk{x}"
    s.group(k,(x,.32,.57))
    s.box(k+"/Walls",(0,1.23,0),(3.62,2.46,1.62),"Cream",collision=True)
    s.box(k+"/Cornice",(0,2.53,0),(3.82,.14,1.66),"Stone")
    s.box(k+"/Awning",(0,2.32,-1.10),(3.54,.09,.63),color,(-13,0,0))
    s.box(k+"/Valance",(0,2.15,-1.39),(3.54,.21,.04),color)
    for i in (-1,1):
        p = k + f"/Window{i}"
        s.group(p,(i*.82,.84,-.835))
        part(s,p+"/Shutter","shutter",(0,0,0),"Shutter")
        s.box(p+"/Counter",(0,-.04,-.052),(1.48,.08,.16),"Stone")
        for j in (-1,1):
            s.box(p+f"/Jamb{j}",(.71*j,.63,0),(.06,1.26,.05),"Brown")


def shelter(s, qaed):
    s.group("Shelter",(0,.32,0))
    s.box("Shelter/Canopy",(0,2.79,.05),(9.5,.34,2.68),"Cream",collision=True)
    s.box("Shelter/Cap",(0,2.99,.05),(9.52,.06,2.7),"Clay" if qaed else "Cream")
    if qaed:
        for i in (-2,-1,0,1,2):
            part(s,f"Shelter/Fascia{i}","fascia",(i*1.89,2.78,-1.308),"Brown")
        for side in (-1,1):
            p = f"Shelter/Column{side}"
            part(s,p,"column",(side*4.24,0,-.14),"Cream",((.37,2.62,.37),(0,1.31,0)))
            s.box(p+"/Bin",(side*.38,1.04,0),(.40,.58,.31),"Orange")
            s.box(p+"/Slot",(side*.38,1.22,-.157),(.27,.11,.009),"Black")
        for i in (-1,0,1):
            s.box(f"Shelter/Pier{i}",(i*4.22,1.31,1.08),(.58,2.62,.55),"Cream",collision=True)
        for side in (-1,1):
            p = f"Shelter/Bay{side}"
            s.group(p,(side*2.11,0,0))
            part(s,p+"/Lintel","lintel",(0,2.2,1.08),"Cream")
            s.box(p+"/Sill",(0,.43,1.08),(3.64,.86,.24),"Stone",collision=True)
            part(s,p+"/Bench","bench",(0,0,.65),"Green",((2.24,.98,.59),(0,.49,0)))
            kiosk(s,side*9,"Blue" if side>0 else "Clay")
    else:
        for i in range(4):
            p = f"Shelter/Column{i}"
            s.box(p,((i-1.5)*3,1.31,.765),(.32,2.62,1.16),"Brown",collision=True)
            s.box(p+"/Beam",(0,1.25,-1.31),(.32,.12,1.46),"Brown")
        for i in (-1,0,1):
            p = f"Shelter/Bay{i}"
            s.group(p,(i*3,0,0))
            s.box(p+"/Sill",(0,.61,1.20),(2.68,1.22,.26),"Cream",collision=True)
            s.box(p+"/Header",(0,2.32,1.20),(2.68,.60,.26),"Cream")
            for side in (-1,1):
                s.box(p+f"/Jamb{side}",(side*.87,1.62,1.20),(.94,.80,.26),"Cream")
            part(s,p+"/Window","grille",(0,1.62,1.20),"Green")
            part(s,p+"/Bench","bench",(0,0,.76),"Stone",((2.24,.98,.59),(0,.49,0)))
        s.cyl("Shelter/Downpipe",(-4.70,1.31,1.12),.042,2.62,"Green")
    for i in (-1,1):
        lamp = f"Shelter/Lamp{i}"
        s.cyl(lamp,(i*2.1,2.59,-.11),.125,.06,"Brown")
        s.cyl(lamp+"/Lens",(0,-.055,0),.102,.05,"Lamp")
    # Local -Z faces tracks. Use Arabic station names with Godot text shaping.
    sign = "Shelter/Enamel"
    s.box(sign,(0,2.79,-1.343),(2.34,.335,.034),"Stone")
    s.box(sign+"/Blue",(0,0,-.021),(2.29,.295,.01),"Blue")
    s.node(sign+"/Name","Label3D",dict(
        text=json.dumps("القائد إبراهيم" if qaed else "الأزاريطة",ensure_ascii=False),
        font_size=84, pixel_size=.00235, outline_size=0, double_sided="false",
        shaded="true",language='"ar"',visibility_range_end=85),
        (0,0,-.028),(0,180,0))


def build(name):
    s = Scene(name.title().replace("_",""))
    s.nodes["."] += 'script = ' + s.ext("Script","res://tools/east/station_batch.gd") + '\n'
    s.mat("Paving","ffebcd",pbr="paving")
    s.mat("Cream","fff0da",pbr="plaster")
    s.mat("Stone","eedbbd",pbr="limestone")
    for key, tint in dict(Gold="d5a640",Black="393a38",Green="18453f",
                          Shutter="6a4842", Brown="57312a",Blue="1b4f86",
                          Orange="dc581f", Clay="ac5643").items():
        s.mat(key,tint,rough=.67)
    s.mat("Lamp","ffdeb2",emission=.9)
    qaed = name.startswith("qaed")
    deck(s,qaed)
    shelter(s,qaed)
    return s


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    out = Path("scenes/world/east" if args.publish else ".godot/station_review")
    out.mkdir(parents=True, exist_ok=True)
    for station in ("qaed_ibrahim","azarita"):
        for side in ("bahri","qibly"):
            name = station+"_"+side
            build(name).save(out/f"station_{name}.tscn")

