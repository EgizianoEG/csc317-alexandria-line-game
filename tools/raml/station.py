"""Seed the hand-editable station scene once. The map build never calls this.

The X axis points down the two platform arms toward the east. The canopy head
looks west, its centre is at Z=2 m. Heights are relative to the adjacent street.
"""
import json
import math

ASSETS = "res://assets/models/world/raml/station/"
ROOF, SOFFIT, PLATFORM = 4.8, 4., .20
ARM_AXES = (("Bahri", -4.025), ("Saad", 8.025))


def part(s, path, name, pos, mat, rot=(0, 0, 0)):
    return s.mesh(path, pos, rot, s.ext("ArrayMesh", ASSETS + name + ".obj"), mat)


def body(s, path, shape, properties, pos=(0, 0, 0)):
    s.node(path+"/Body", "StaticBody3D", {"collision_layer": 25, "collision_mask": 0})
    s.node(path+"/Body/Shape", "CollisionShape3D", {"shape": s.sub(shape, properties)}, pos)


def lettering(s, path, text, pos, width, ink):
    font = s.sub("SystemFont", {
        "font_names": 'PackedStringArray("Arial", "Noto Sans Arabic", "DejaVu Sans")',
        "font_weight": 700,
    })
    s.node(path, "Label3D", dict(
        pixel_size=width, text=json.dumps(text, ensure_ascii=False),
        font=font, font_size=96, outline_size=0, modulate=ink,
        shaded="true", double_sided="false"), pos, (0, 90, 0))


def finishes(s):
    s.mat("Rose render", "e9c9ad", .96, pbr="plaster", tile=4.5)
    s.mat("Limewash", "fff8ea", .86, pbr="plaster", tile=2.4)
    s.mat("Burnt clay", "cc6a48", .87, pbr="plaster", tile=3)
    # The mortar in the source scans is very light. Warm and reduce its
    # reflectance to match the ochre masonry in Tower_Isometric_View_Left.
    brick = "res://assets/textures/pbr/brick/"
    s.materials["Vitrified brick"] = s.sub("StandardMaterial3D", dict(
        resource_name='"Vitrified brick"', albedo_color="Color(0.96, 0.74, 0.52, 1)",
        albedo_texture=s.ext("Texture2D", brick+"albedo.jpg"),
        normal_enabled="true", normal_scale=.35,
        normal_texture=s.ext("Texture2D", brick+"normal_gl.jpg"),
        roughness_texture=s.ext("Texture2D", brick+"rough.jpg"), roughness=.95,
        metallic_specular=.08, uv1_triplanar="true",
        uv1_scale="Vector3(0.678, 0.678, 0.678)", texture_filter=5))
    s.mat("Weathered plinth", "856756", .84, pbr="plaster", tile=1.5)
    s.mat("Enamel", "f8ebd0", .35, .1)
    s.mat("Graphite", "313337", .56, .5)
    s.mat("Oxidised bronze", "593b2d", .44, .6)
    s.mat("Galvanised", "858686", .69, .28)
    s.mat("Shutter reveal", "68696a", .78, .21)
    s.mat("Shadow", "231f1b", .95)
    s.mat("Pressed glass", "4b626f", .37, .24)
    s.mat("Office glass", "3c5462", .13, .56)
    s.mat("Dial ivory", "e3dcc7", .75, 0, emission=.18)
    s.materials["Dial ink"] = s.sub("StandardMaterial3D", dict(
        resource_name='"Dial ink"', albedo_color="Color(0.036, 0.035, 0.045, 1)",
        roughness=1, metallic_specular=0))
    s.mat("Opal", "fff1d0", .32, 0, emission=2.3)
    s.mat("Embankment", "8d7762", .9, pbr="plaster", tile=1.5)
    s.mat("Foliage", "70833e", .9)
    # Reddish breccia, mapped over the curved bevels and both faces of a seat.
    noise = s.sub("FastNoiseLite", dict(noise_type=3, frequency=.017,
                  fractal_type=2, fractal_octaves=6, domain_warp_enabled="true",
                  domain_warp_amplitude=30., domain_warp_frequency=.024))
    ramp = s.sub("Gradient", dict(
        offsets="PackedFloat32Array(0, 0.4, 0.52, 0.68, 0.76, 0.81, 0.85, 0.93, 1)",
        colors="PackedColorArray(0.38,0.17,0.12,1, 0.57,0.29,0.22,1, 0.62,0.34,0.26,1,"
               " 0.67,0.39,0.30,1, 0.76,0.46,0.37,1, 0.85,0.62,0.51,1, 0.74,0.44,0.36,1,"
               " 0.79,0.49,0.40,1, 0.95,0.82,0.66,1)"))
    stone = s.sub("NoiseTexture2D", dict(width=512, height=512, noise=noise,
                  seamless="true", color_ramp=ramp))
    s.materials["Breccia"] = s.sub("StandardMaterial3D", dict(
        resource_name='"Rose breccia"', albedo_texture=stone, roughness=.29,
        uv1_scale="Vector3(0.54, 0.54, 0.54)", uv1_triplanar="true", texture_filter=5))


def clock(s, parent, x, y, angle):
    s.group(parent, (x, y, 0), (0, angle, 0))
    p = parent+"/"
    for name, dist, radius, thick, mat in [
            ("Case", .09, .52, .18, "Oxidised bronze"),
            ("BrassLip", .185, .495, .032, "Graphite"),
            ("Face", .202, .474, .012, "Dial ivory"),
            ("Hub", .25, .041, .074, "Dial ink")]:
        s.cyl(p+name, (dist, 0, 0), radius, thick, mat, (0, 0, -90), segments=64)
    part(s, p+"Indices", "minute_dial", (.215, 0, 0), "Dial ink")
    for i in range(12):
        theta = math.radians(i*30)
        s.box(p+f"HourMarks/Index{i+1:02}", (.22, .401*math.cos(theta), .401*math.sin(theta)),
              (.014, .095, .034), "Dial ink", (i*30, 0, 0))
    for hand, tilt, length, width, dist in [
            ("Minute", -90, .417, .047, .24), ("Hour", -127.5, .311, .064, .26)]:
        s.group(p+hand, (dist, 0, 0), (tilt, 0, 0))
        s.box(p+hand+"/Pointer", (0, length/2-.026, 0), (.014, length+.052, width), "Dial ink")


def tower(s):
    s.group("ClockTower", (-5.35, ROOF, 2))
    p = "ClockTower/"
    s.box(p+"Masonry", (0, 4.4, 0), (2.30, 8.8, 3), "Vitrified brick", collision=True)
    for name, dx, levels, mat in [("Plaza", -1.17, 3.37, "Pressed glass"),
                                  ("Tracks", 1.17, 3.37, "Office glass")]:
        q = p+name+"Reveal"
        s.group(q, (dx, levels, 0), (0, 180 if dx < 0 else 0, 0))
        s.box(q+"/Mortar", (0, 0, 0), (.06, 4.94, .73), "Shadow")
        part(s, q+"/Blocks", "glass_blocks", (.04, 0, 0), mat)
        if dx < 0:
            for sign, edge in ((1, "Right"), (-1, "Left")):
                s.box(q+"/"+edge+"Jamb", (.055, 0, .41*sign), (.16, 5.10, .12), "Limewash")
                s.box(q+"/"+edge+"Return", (.055, 2.50*sign, 0), (.16, .12, .70), "Limewash")
    # Two cream fins mask the sides of the dark strip on the track-facing side.
    s.box(p+"Attic", (.73, 9.37, 0), (.8, 1.24, .86), "Limewash")
    for side, z in (("North", -.64), ("South", .64)):
        part(s, p+side+"Fin", "tower_fin", (1.85, 0, z), "Limewash")
        pole = p+side+"Mast"
        s.group(pole, (.96, 8.80, z))
        s.cyl(pole+"/Shaft", (0, 2.19, 0), .041, 4.38, "Galvanised", top=.022)
        s.cyl(pole+"/Cap", (0, 4.395, 0), .04, .05, "Oxidised bronze")
        for i in range(2):
            s.cyl(pole+f"/Socket{i+1}", (0, .25+.98*i, 0), .12, .19, "Enamel")
            s.box(pole+f"/Clamp{i+1}", (.125, .25+.98*i, 0), (.26, .074, .118), "Galvanised")
    part(s, p+"Rungs", "tower_rungs", (2.53, 0, 0), "Graphite")
    clock(s, p+"PlazaClock", -1.15, 7.36, 180)
    clock(s, p+"TrackClock", 2.59, 7.36, 0)
    s.box(p+"TrackClock/Mount", (-.066, 0, 0), (.14, .14, .97), "Graphite")


def storefront(s, label, origin, angle, title):
    # Local +X faces out. The recess and returns keep the slats behind the wall.
    p = "Pavilion/"+label
    s.group(p, origin, (0, angle, 0))
    s.box(p+"/Reveal", (-.19, 1.9, 0), (.08, 3.8, 2.70), "Shutter reveal", collision=True)
    for sign, side in [(-1, "North"), (1, "South")]:
        s.box(p+"/"+side+"Pier", (-.117, 1.9, 1.84*sign), (.234, 3.8, 1.02),
              "Vitrified brick", collision=True)
        s.box(p+"/"+side+"Runner", (-.035, 1.37, 1.287*sign), (.14, 2.74, .092), "Graphite")
        s.box(p+"/"+side+"Casing", (.035, 1.63, 1.36*sign), (.11, 3.26, .115), "Oxidised bronze")
    s.box(p+"/Lintel", (-.115, 3.23, 0), (.23, 1.14, 2.66), "Vitrified brick")
    part(s, p+"/RollingDoor", "shutter_slats", (-.075, .012, 0), "Galvanised")
    s.box(p+"/Kickplate", (-.022, .083, 0), (.052, .123, 2.48), "Graphite")
    s.box(p+"/Pull", (-.006, .55, 0), (.07, .045, .264), "Graphite")
    for j in (-1, 1):
        s.box(p+f"/Latch{j+2}", (-.021, .47, .10*j), (.048, .135, .033), "Graphite")
    s.group(p+"/Sign", (.065, 3.04, 0))
    s.box(p+"/Sign/Casing", (0, 0, 0), (.158, .63, 2.86), "Oxidised bronze")
    s.box(p+"/Sign/Enamel", (.083, 0, 0), (.018, .53, 2.73), "Enamel")
    lettering(s, p+"/Sign/Title", title, (.10, 0, 0), .00395, "Color(0.22,0.12,0.10,1)")
    for index, z in enumerate((-.94, .94)):
        s.box(p+f"/Sign/Bracket{index}", (.1, .334, z), (.3, .051, .044), "Graphite")
        s.cyl(p+f"/Sign/Downlight{index}", (.23, .302, z), .057, .048, "Opal")


def pavilion(s):
    # Equal 4.70 m front panels. Each angled panel advances half that length
    # in Z. Jamb depth is inset so the outer brick corners define the footprint.
    front, rear, width = -12.40, -1.60, 4.70
    shoulder = front + width * math.cos(math.pi/6)
    storefront(s, "CentralShop", (front, PLATFORM, 2), 180, "سوبر تايم")
    for sign, side, title in [(-1, "Bahri", "مكتبة"), (1, "Saad", "مقهى")]:
        storefront(s, side+"Shop", ((front+shoulder)/2, PLATFORM, 2+sign*.75*width),
                   -120*sign, title)
        s.box("Pavilion/"+side+"Wall", ((rear+shoulder)/2, 2.10, 2+sign*(width-.116)),
              (rear-shoulder, 3.8, .232), "Vitrified brick", collision=True)

    s.group("Pavilion/Terminals", (rear, PLATFORM, 2))
    p = "Pavilion/Terminals/"
    s.box(p+"Wall", (-.144, 1.90, 0), (.288, 3.8, 8.94), "Vitrified brick", collision=True)
    s.box(p+"Dado", (-.116, .353, 0), (.268, .706, 8.94), "Weathered plinth")
    for index, z in enumerate((-2.95, 0, 2.95), 1):
        q = p+f"Window{index}"
        s.group(q, (.02, 1.97, z))
        s.box(q+"/Glazing", (0, 0, 0), (.035, 2.18, 1.80), "Office glass")
        for side, sign in (("North", -1), ("South", 1)):
            s.box(q+"/"+side+"Jamb", (.061, 0, .91*sign), (.132, 2.26, .078), "Enamel")
            s.box(q+"/"+side+"Rail", (.06, 1.09*sign, 0), (.131, .08, 1.76), "Enamel")
        s.box(q+"/Sill", (.095, -1.175, 0), (.25, .09, 2.04), "Limewash")
        for i in [-1, 1]:
            s.box(q+f"/Mullion{i+2}", (.05, 0, i*.307), (.077, 2.10, .055), "Enamel")
        s.box(q+"/Transom", (.05, .17, 0), (.081, .061, 1.75), "Enamel")
        part(s, q+"/Grille", "window_grille", (.165, 0, 0), "Graphite")


def support(s, name, x, z):
    height = SOFFIT-PLATFORM
    p = "Canopy/Pillars/"+name
    s.group(p, (x, PLATFORM, z))
    s.cyl(p+"/Shaft", (0, height/2, 0), .345, height, "Burnt clay", segments=36)
    s.cyl(p+"/Foot", (0, .075, 0), .353, .15, "Graphite", segments=36)
    s.cyl(p+"/Collar", (0, height-.041, 0), .80, .082, "Rose render", top=.84, segments=48)
    body(s, p, "CylinderShape3D", dict(height=height, radius=.353), (0, height/2, 0))


def bench(s, name, x, z):
    p = "Seating/"+name
    s.group(p, (x, PLATFORM, z))
    for i in range(-1, 2):
        part(s, p+f"/Support{i+2}", "marble_trestle", (1.13*i, .17, 0), "Breccia")
    part(s, p+"/Seat", "marble_seat", (0, .400, 0), "Breccia")
    part(s, p+"/LowBack", "marble_ridge", (0, .523, 0), "Breccia")
    body(s, p, "BoxShape3D", dict(size="Vector3(3.10, 0.46, 1.16)"), (0, .23, 0))


def fixture(s, name, x, z, illuminate=False):
    p = "Canopy/Downlights/"+name
    s.group(p, (x, SOFFIT, z))
    s.cyl(p+"/Bezel", (0, -.035, 0), .152, .07, "Galvanised", segments=28)
    s.cyl(p+"/Diffuser", (0, -.10, 0), .121, .075, "Opal", top=.144, segments=28)
    if illuminate:
        s.node(p+"/Glow", "OmniLight3D", dict(
            light_color="Color(1, 0.87, 0.71, 1)", light_energy=.63,
            omni_range=8.8, omni_attenuation=.91, distance_fade_enabled="true",
            distance_fade_begin=53., distance_fade_length=14.), (0, -.48, 0))


def canopy(s):
    # A 17 m diameter semicircle plus a separately editable connection to
    # the two platform arms. The front edge reaches X=-13.5.
    part(s, "Canopy/Head", "canopy_head", (-5, ROOF, 2), "Rose render")
    head_obj = "Canopy/Head"
    outline = [(-8.5*math.sin(i*math.pi/192), -8.5*math.cos(i*math.pi/192))
               for i in range(193)]
    hull = ", ".join(f"{x:.5f}, {height}, {z:.5f}" for x, z in outline for height in [0, -.8])
    body(s, head_obj, "ConvexPolygonShape3D", dict(points="PackedVector3Array("+hull+")"))
    s.box("Canopy/Connector", (-3, ROOF-.4, 2), (4,.8,17), "Rose render", collision=True)
    for side, z in ARM_AXES:
        p = "Canopy/"+side+"Arm"
        part(s, p, "canopy_arm", (-1, ROOF, z), "Rose render")
        body(s, p, "BoxShape3D", dict(size="Vector3(45.7,0.8,4.95)"), (22.85, -.4, 0))
        sign = -1 if z < 2 else 1
        support(s, side+"Plaza", -10.25, 2+sign*4.94)
        support(s, side+"Rear", -3.3, z)
        fixture(s, side+"Arc", -11.38, 2+sign*4.12)
        fixture(s, side+"Outer", -8., 2+sign*6.88)
        fixture(s, side+"Passage", -5.3, z)
        fixture(s, side+"Corner", -1.9, z)
        for i in range(7):
            support(s, side+f"{i+1:02}", .8+7*i, z)
            if i < 6:
                bench(s, side+f"{i+1:02}", 4.30+7*i, z)
            # Short projecting scuppers on both parapets, as seen from the bays.
            for edge in (-1, 1):
                q = p+f"/Scupper{i+1:02}_{edge+2}"
                s.group(q, (7*i+1.16, -.50, edge*2.53), (0, 0 if edge > 0 else 180, 0))
                s.box(q+"/Channel", (0, 0, 0), (.17, .133, .31), "Rose render")
                s.box(q+"/Mouth", (0, .014, .156), (.12, .065, .008), "Shadow")
        for i in range(13):
            for row in (-1, 1):
                fixture(s, side+f"{i+1:02}_{row+2}", .8+3.5*i, z+1.64*row,
                        row == -sign and i == 5)
    for i in range(3):
        z = 1.95*(i-1)
        fixture(s, f"Front{i+1}", -5-math.sqrt(8.15**2-z*z), 2+z, i == 1)
    fixture(s, "Rear", -1.238, 2, True)
    s.box("Canopy/RearUpstand", (-1.21, 5.13, 2), (.33, .66, 6.35), "Limewash")


def planter(s):
    p = "StationPlanter"
    s.group(p, (-.874, PLATFORM, 2))
    s.box(p+"/Soil", (0, .18, 0), (.46, .36, 2.85), "Embankment", collision=True)
    for i in [-1, 1]:
        s.box(p+f"/Side{i+2}", (.275*i, .202, 0), (.11, .404, 3.10), "Vitrified brick")
        s.box(p+f"/End{i+2}", (0, .202, 1.49*i), (.44, .404, .12), "Vitrified brick")
    for i in range(6):
        for j in range(4):
            a = j*math.pi/2+i
            s.cyl(p+f"/Sprig{i}_{j}", (.092*math.cos(a), .428, .488*i-1.234+.078*math.sin(a)),
                  .058, .212, "Foliage", (40, 90-j*90-math.degrees(i), 0), top=.009, segments=5)


def build(s):
    finishes(s)
    pavilion(s)
    canopy(s)
    tower(s)
    planter(s)
