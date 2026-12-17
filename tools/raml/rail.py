"""Raml precinct seed geometry. Edit the saved Curve3Ds in rail.tscn after seeding.

The x axis runs east from the buffer stops. Positive z points to Saad Street.
Each knot stores (x, z, dz/dx, top of rail), in metres. The tangent controls
are converted to Bezier handles so edited curves and the driving path coincide.
"""
import json
import math
from pathlib import Path


ROOT = "res://assets/models/world/raml/rail/"
PREFIX = "seg_00_raml_terminus__"
SCRIPT = "res://scripts/world/raml/rail_path.gd"
HALF = (1.435 + .072) / 2
RISE = .085
CROSSING = 86
TAPER = CROSSING - 10


def routes():
    def bay(z):
        return [(0,z,0,RISE), (20,z,0,RISE), (50,z,0,RISE),
                (TAPER,z,0,RISE), (CROSSING,z,0,0)]

    # Continue the siding through the crossing before merging. Split one
    # horizontal cubic at the grade changes without kinking the plan view.
    siding = bay(13)[:3]
    for x, y in [(TAPER,RISE),(CROSSING,0),(110,0)]:
        u = (x-50)/60
        siding.append((x,13-9*u*u*(3-2*u),-.9*u*(1-u),y))

    def west(offset):
        return [(-244.5, -24.55+offset, -.315, 0),
                (-210, -14.25+offset, -.245, 0),
                (-187, -10.9+offset, 0, 0),
                (-145, -12.9+offset, -.111, 0),
                (-98, -19+offset, 0, 0),
                (-25, -10+offset, 0, 0),
                (12, -10+offset, 0, 0)]

    return {
        PREFIX+"bahri_main_trunk": bay(0) + [(136, 0, 0, 0), (150, 0, 0, 0),
                                               (167.2961, .5919, .14908, 0)],
        PREFIX+"raml_stub_bay_2": bay(4) + [(136, 4, 0, 0)],
        PREFIX+"raml_stub_bay_3": siding,
        PREFIX+"qibly_main_trunk": [(136, 4, 0, 0), (150, 4, 0, 0),
                                    (166.5945, 4.6926, .17794, 0)],
        PREFIX+"city_tram_west_qibly": [(-316.4912, -47.6863, -.32131, 0)] + west(0),
        PREFIX+"city_tram_throat_qibly": [(12, -10, 0, 0), (50, -10, 0, 0), (136, 4, 0, 0)],
        PREFIX+"city_tram_west_bahri": [(-315.8564, -51.3967, -.33279, 0)] + west(-4)
                                      + [(50, -14, 0, 0), (136, 0, 0, 0)],
    }


def sample(points, x):
    """Centreline z at x. Useful for placing adjacent equipment during initial layout."""
    for (x0, z0, d0, _), (x1, z1, d1, _) in zip(points, points[1:]):
        if x <= x1:
            u = max(0, (x-x0)/(x1-x0))
            return (z0 + (z1-z0)*u*u*(3-2*u)
                    + (x1-x0)*u*(1-u)*(d0*(1-u)-d1*u))
    return points[-1][1]


def curve(s, knots):
    values = []
    for i, (x, z, slope, y) in enumerate(knots):
        left = (knots[max(i-1, 0)][0]-x)/3
        right = (knots[min(i+1, len(knots)-1)][0]-x)/3
        values += [left, 0, slope*left, right, 0, slope*right, x, y, z]
    data = ', '.join(f'{v:.10g}' for v in values)
    tilts = ', '.join(['0']*len(knots))
    return s.sub("Curve3D", {
        "bake_interval": .14,
        "_data": '{"points": PackedVector3Array('+data+'), "tilts": PackedFloat32Array('+tilts+')}',
        "point_count": len(knots),
    })


def terminal(s, edge):
    """Follower children retain their individual local edits when a bend moves."""
    def mount(name, distance):
        follower = edge+"/"+name
        s.node(follower, "PathFollow3D", {"loop":"false", "progress":distance})
        # A PathFollow faces -Z. Rotate our local +X along the path.
        return s.group(follower+"/Mount", rot=(0,90,0))

    for i in range(111):
        tie = mount(f"Tie_{i+1:02}", .36+.72*i)
        s.box(tie+"/Sleeper", (0,-.084,0), (.24,.066,2.32), "Creosote")
        for sign, side in [(-1, "Bahri"), (1, "Qibly")]:
            s.box(tie+"/"+side+"Chair", (0,-.045,sign*HALF), (.174,.014,.254), "Fastener")

    stop = mount("BufferStop", 1.05)
    s.instance(stop+"/Headstock", ROOT+"headstock.glb", (0,.515,0))
    s.node(stop+"/Body", "StaticBody3D", {"collision_layer":25, "collision_mask":0})
    shape = s.sub("BoxShape3D", {"size":"Vector3(0.24, 0.36, 2.11)"})
    s.node(stop+"/Body/Impact", "CollisionShape3D", {"shape":shape}, (0,.515,0))
    for sign, side in [(-1, "Bahri"), (1, "Qibly")]:
        post = s.group(stop+"/"+side, (0,0,sign*HALF))
        s.box(post+"/Flange", (-.255,.021,0), (.895,.045,.19), "Fastener")
        s.box(post+"/Leg", (0,.206,0), (.127,.342,.128), "CastIron")
        s.box(post+"/Gusset", (-.33,.253,0), (.78,.09,.115), "CastIron", (0,34,0))
        s.box(post+"/Saddle", (-.066,.355,0), (.36,.06,.188), "Fastener")
        for n, x in enumerate([-.62,-.18,.13]):
            s.cyl(post+f"/Anchor{n}", (x,.05,0), .024,.024, "CastIron", segments=6)


def junction(s, name, line, target_z, merging=True):
    """Locate centres of individual rail intersections, including gauge offset.

    A trailing turnout has one crossing plus two points. The diamond where
    the second through line traverses Bay 1 has four crossings instead.
    """
    root = "Junctions/"+name
    a, b = line[-2][0], line[-1][0]
    direction = 1 if sample(line, a) < sample(line, b) else -1

    def gradient(x):
        return (sample(line, x+.001)-sample(line, x-.001))/.002

    for fixed in [-1, 1]:
        for moving in [-1, 1]:
            if merging and (fixed != -direction or moving != direction):
                continue
            z = target_z + fixed*HALF
            left, right = a, b
            for _ in range(40):
                x = (left+right)*.5
                angle = math.atan(gradient(x))
                if (sample(line, x)+moving*HALF*math.cos(angle)-z)*direction < 0:
                    left = x
                else:
                    right = x
            x -= moving*HALF*math.sin(angle)
            joint = s.group(root+f"/Frog_{(fixed+1)//2}{(moving+1)//2}", (x,0,z))
            degrees = -math.degrees(angle)
            s.instance(joint+"/Heel", ROOT+"crossing_plate.glb", (0,.001,0), (0,degrees/2,0))
            s.instance(joint+"/CheckRail", ROOT+"wing.glb", (0,.004,-.128*fixed))
            s.instance(joint+"/WingRail", ROOT+"wing.glb", (0,.005,-.128*moving), (0,degrees,0))
            s.instance(joint+"/Splice", ROOT+"connector.glb", (0,.005,0), (0,degrees/2,0))
    if merging:
        for sign, side in [(-1,"Bahri"), (1,"Qibly")]:
            s.instance(root+"/"+side+"Blade", ROOT+"blade.glb",
                       (b-2.8, .004, target_z+sign*HALF-.105*direction),
                       scale=(1,1,-direction))


def build(s):
    wear = s.mat("Polished contact strip", "a49d92", .39, .59)
    web = s.mat("Oxide web", "6c4836", .68, .44)
    groove = s.mat("Flangeway", "23201f", .82, .18)
    bed = s.mat("Granite ballast", "8a827b", pbr="ballast", tile=1.3)
    s.mat("Fastener", "614538", .67,.48)
    s.mat("CastIron", "5c5854", .58,.55)
    s.mat("Creosote", "654639", pbr="plaster", tile=1.4)
    lines = routes()
    source = Path(__file__).resolve().parents[2]/"assets/map_data/compiled/seg_00_raml_terminus.geo.json"
    original = {t["edge_id"]: t for t in json.loads(source.read_text(encoding="utf-8"))["tracks"]}
    for edge, knots in lines.items():
        is_terminal = knots[0][0] == 0
        is_branch = knots[-1][0] in (110,136) and knots[-1][1] != knots[0][1]
        s.node(edge, "Path3D", {
            "curve": curve(s, knots),
            "script": s.ext("Script", SCRIPT),
            "terminal_bed": json.dumps(is_terminal),
            "branch": json.dumps(is_branch),
            "metadata/edge_id": json.dumps(edge),
            "metadata/line_type": json.dumps(original[edge]["line_type"]),
            "metadata/role": json.dumps(original[edge]["role"]),
            "metadata/osm_way_id": original[edge]["osm_way_id"],
        }, groups=["track_edges"])

        def surface(name, material):
            s.node(edge+"/"+name, "MeshInstance3D", {
                "script": s.ext("Script", "res://scripts/world/raml/rail_surface.gd"),
                "material_override": material, "cast_shadow":0,
            })

        for side in ["Bahri", "Qibly"]:
            surface(side+"Rail", wear)
            surface(side+"Web", web)
            surface(side+"Groove", groove)
        if is_terminal:
            surface("Ballast", bed)
            terminal(s, edge)

    junction(s, "Siding", lines[PREFIX+"raml_stub_bay_3"], 4)
    junction(s, "Bahri", lines[PREFIX+"city_tram_west_bahri"], 0)
    junction(s, "Diamond", lines[PREFIX+"city_tram_throat_qibly"], 0, False)
    junction(s, "Qibly", lines[PREFIX+"city_tram_throat_qibly"], 4)
