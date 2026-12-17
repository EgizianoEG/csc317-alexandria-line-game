"""Deterministic Map Compiler for Alexandria Line (Godot 4.8).

Reads:
  - assets/map_data/raw/alexandria_corridor.overpass.json
  - assets/map_data/blueprints/tram_standards.json
  - assets/map_data/blueprints/route_manifest.json
  - assets/map_data/blueprints/landmarks.json
  - assets/map_data/blueprints/visual_reference_brief.json

Emits per active segment (<seg_id>):
  - assets/map_data/compiled/<seg_id>.geo.json
  - assets/map_data/compiled/<seg_id>.placements.json
  - assets/map_data/compiled/<seg_id>.adjustments.json
"""

from __future__ import annotations

import json
import math
import pathlib
from typing import Any

ROOT = pathlib.Path(__file__).resolve().parents[2]
RAW_PATH = ROOT / "assets" / "map_data" / "raw" / "alexandria_corridor.overpass.json"
BLUEPRINTS_DIR = ROOT / "assets" / "map_data" / "blueprints"
COMPILED_DIR = ROOT / "assets" / "map_data" / "compiled"

LAT0 = 31.2014345
LON0 = 29.9010964
R_M = 111132.92 - 559.82 * math.cos(2.0 * math.radians(LAT0))
R_P = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3.0 * math.radians(LAT0))

TOR_Y = 4.20
SEAWALL_Y = 3.80
PARAPET_H = 0.60


def fnv1a_32(text: str) -> int:
    h = 2166136261
    for b in text.encode("utf-8"):
        h ^= b
        h = (h * 16777619) & 0xFFFFFFFF
    return h


def fnv_unit(seed_str: str) -> float:
    return (fnv1a_32(seed_str) & 0xFFFFFF) / float(0x1000000)


def latlon_to_xz(lat: float, lon: float) -> tuple[float, float]:
    x = (lon - LON0) * R_P
    z = -(lat - LAT0) * R_M
    return (x, z)


def dist2d(a: tuple[float, float], b: tuple[float, float]) -> float:
    return math.hypot(b[0] - a[0], b[1] - a[1])


def point_to_segment_dist(
    p: tuple[float, float], a: tuple[float, float], b: tuple[float, float]
) -> tuple[float, tuple[float, float]]:
    dx = b[0] - a[0]
    dz = b[1] - a[1]
    l2 = dx * dx + dz * dz
    if l2 < 1e-12:
        return (math.hypot(p[0] - a[0], p[1] - a[1]), a)
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2))
    proj = (a[0] + t * dx, a[1] + t * dz)
    return (math.hypot(p[0] - proj[0], p[1] - proj[1]), proj)


def point_to_polyline_dist(
    p: tuple[float, float], pts: list[tuple[float, float]]
) -> tuple[float, tuple[float, float], int]:
    best_d = 1e9
    best_proj = pts[0]
    best_idx = 0
    for i in range(len(pts) - 1):
        d, proj = point_to_segment_dist(p, pts[i], pts[i + 1])
        if d < best_d:
            best_d = d
            best_proj = proj
            best_idx = i
    return (best_d, best_proj, best_idx)


def polygon_area_signed(poly: list[tuple[float, float]]) -> float:
    area = 0.0
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % n]
        area += x1 * z2 - x2 * z1
    return 0.5 * area


def point_in_polygon(pt: tuple[float, float], poly: list[tuple[float, float]]) -> bool:
    x, z = pt
    inside = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % n]
        if ((z1 > z) != (z2 > z)) and (x < (x2 - x1) * (z - z1) / (z2 - z1 + 1e-12) + x1):
            inside = not inside
    return inside


def polygons_overlap(a: list[tuple[float, float]], b: list[tuple[float, float]]) -> bool:
    ax0 = min(p[0] for p in a)
    ax1 = max(p[0] for p in a)
    az0 = min(p[1] for p in a)
    az1 = max(p[1] for p in a)
    bx0 = min(p[0] for p in b)
    bx1 = max(p[0] for p in b)
    bz0 = min(p[1] for p in b)
    bz1 = max(p[1] for p in b)
    if ax1 < bx0 or bx1 < ax0 or az1 < bz0 or bz1 < az0:
        return False
    for p in a:
        if point_in_polygon(p, b):
            return True
    for p in b:
        if point_in_polygon(p, a):
            return True
    cx = sum(p[0] for p in a) / len(a)
    cz = sum(p[1] for p in a) / len(a)
    if point_in_polygon((cx, cz), b):
        return True
    cx2 = sum(p[0] for p in b) / len(b)
    cz2 = sum(p[1] for p in b) / len(b)
    if point_in_polygon((cx2, cz2), a):
        return True
    return False


def clip_polyline_s_band(
    pts: list[tuple[float, float]],
    ux: float,
    uz: float,
    s_min: float,
    s_max: float,
) -> list[list[tuple[float, float]]]:
    """Exact linear clipping of a 2D polyline against s in [s_min, s_max]."""
    def s_val(p: tuple[float, float]) -> float:
        return p[0] * ux + p[1] * uz

    def clip_halfplane(
        poly_list: list[list[tuple[float, float]]], threshold: float, keep_ge: bool
    ) -> list[list[tuple[float, float]]]:
        out: list[list[tuple[float, float]]] = []
        for line in poly_list:
            if len(line) < 2:
                continue
            cur: list[tuple[float, float]] = []
            for i in range(len(line)):
                p = line[i]
                sp = s_val(p)
                inside = (sp >= threshold - 1e-9) if keep_ge else (sp <= threshold + 1e-9)
                if i > 0:
                    prev = line[i - 1]
                    sprev = s_val(prev)
                    prev_in = (sprev >= threshold - 1e-9) if keep_ge else (sprev <= threshold + 1e-9)
                    if prev_in != inside:
                        denom = sp - sprev
                        t = 0.0 if abs(denom) < 1e-12 else (threshold - sprev) / denom
                        t = max(0.0, min(1.0, t))
                        inter = (prev[0] + t * (p[0] - prev[0]), prev[1] + t * (p[1] - prev[1]))
                        if not cur or dist2d(cur[-1], inter) > 1e-5:
                            cur.append(inter)
                        if not inside:
                            if len(cur) >= 2:
                                out.append(cur)
                            cur = []
                if inside:
                    if not cur or dist2d(cur[-1], p) > 1e-5:
                        cur.append(p)
            if len(cur) >= 2:
                out.append(cur)
        return out

    res = clip_halfplane([pts], s_min, True)
    res = clip_halfplane(res, s_max, False)
    return res


def polyline_length(pts: list[tuple[float, float]]) -> float:
    return sum(dist2d(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def sample_polyline(
    pts: list[tuple[float, float]], dist_m: float
) -> tuple[tuple[float, float], tuple[float, float]]:
    """Returns ((x, z), (tx, tz)) at arc distance dist_m along polyline."""
    if len(pts) < 2:
        return (pts[0], (1.0, 0.0))
    if dist_m <= 0.0:
        dx = pts[1][0] - pts[0][0]
        dz = pts[1][1] - pts[0][1]
        l = max(1e-9, math.hypot(dx, dz))
        return (pts[0], (dx / l, dz / l))
    acc = 0.0
    for i in range(len(pts) - 1):
        seg_l = dist2d(pts[i], pts[i + 1])
        if acc + seg_l >= dist_m or i == len(pts) - 2:
            t = 0.0 if seg_l < 1e-9 else max(0.0, min(1.0, (dist_m - acc) / seg_l))
            px = pts[i][0] + t * (pts[i + 1][0] - pts[i][0])
            pz = pts[i][1] + t * (pts[i + 1][1] - pts[i][1])
            dx = pts[i + 1][0] - pts[i][0]
            dz = pts[i + 1][1] - pts[i][1]
            l = max(1e-9, math.hypot(dx, dz))
            return ((px, pz), (dx / l, dz / l))
        acc += seg_l
    return (pts[-1], (1.0, 0.0))


def estimate_local_radius(pts: list[tuple[float, float]], dist_m: float) -> float:
    """Circumradius estimate over +/- 6 m window along polyline."""
    total = polyline_length(pts)
    p0, _ = sample_polyline(pts, max(0.0, dist_m - 6.0))
    p1, _ = sample_polyline(pts, dist_m)
    p2, _ = sample_polyline(pts, min(total, dist_m + 6.0))
    a = dist2d(p0, p1)
    b = dist2d(p1, p2)
    c = dist2d(p0, p2)
    area2 = abs((p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0]))
    if area2 < 1e-4 or a < 0.5 or b < 0.5 or c < 0.5:
        return 1e6
    return (a * b * c) / (2.0 * area2)


def curve_overthrow_m(radius_m: float) -> float:
    if radius_m > 400.0:
        return 0.0
    # (L^2 - B^2)/(8R) with L=16.5 m, B=9.2 m -> 187.61 / (8R)
    return min(0.85, (16.5 * 16.5 - 9.2 * 9.2) / (8.0 * max(12.0, radius_m)))


def densify_polyline(
    pts: list[tuple[float, float]], max_step_m: float = 8.0, closed_preserve: bool = True
) -> list[tuple[float, float]]:
    if len(pts) < 2:
        return pts
    out = [pts[0]]
    for i in range(len(pts) - 1):
        a = pts[i]
        b = pts[i + 1]
        d = dist2d(a, b)
        if d > max_step_m:
            n = int(math.ceil(d / max_step_m))
            for k in range(1, n):
                t = k / float(n)
                out.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])))
        out.append(b)
    return out


def seg_intersects(
    p1: tuple[float, float], p2: tuple[float, float], p3: tuple[float, float], p4: tuple[float, float]
) -> tuple[float, float] | None:
    x1, z1 = p1
    x2, z2 = p2
    x3, z3 = p3
    x4, z4 = p4
    denom = (x1 - x2) * (z3 - z4) - (z1 - z2) * (x3 - x4)
    if abs(denom) < 1e-9:
        return None
    t = ((x1 - x3) * (z3 - z4) - (z1 - z3) * (x3 - x4)) / denom
    u = -((x1 - x2) * (z1 - z3) - (z1 - z2) * (x1 - x3)) / denom
    if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0:
        return (x1 + t * (x2 - x1), z1 + t * (z2 - z1))
    return None


def main() -> None:
    COMPILED_DIR.mkdir(parents=True, exist_ok=True)
    with open(RAW_PATH, "r", encoding="utf-8") as f:
        raw = json.load(f)
    with open(BLUEPRINTS_DIR / "tram_standards.json", "r", encoding="utf-8") as f:
        standards = json.load(f)
    with open(BLUEPRINTS_DIR / "route_manifest.json", "r", encoding="utf-8") as f:
        manifest = json.load(f)
    with open(BLUEPRINTS_DIR / "landmarks.json", "r", encoding="utf-8") as f:
        landmarks_doc = json.load(f)
    with open(BLUEPRINTS_DIR / "visual_reference_brief.json", "r", encoding="utf-8") as f:
        ref_brief = json.load(f)

    nodes: dict[int, dict[str, Any]] = {
        e["id"]: e for e in raw["elements"] if e["type"] == "node"
    }
    ways: dict[int, dict[str, Any]] = {
        e["id"]: e for e in raw["elements"] if e["type"] == "way"
    }

    ux, uz = manifest["corridor_spine"]["unit_dir_xz"]
    qx, qz = manifest["corridor_spine"]["qibly_normal_xz"]
    bx, bz = manifest["corridor_spine"]["bahri_normal_xz"]

    def s_coord(pt: tuple[float, float]) -> float:
        return pt[0] * ux + pt[1] * uz

    def q_coord(pt: tuple[float, float]) -> float:
        return pt[0] * qx + pt[1] * qz

    # Verified tram track ways (West->East normalized for trunks)
    def way_pts(wid: int) -> list[tuple[float, float]]:
        return [latlon_to_xz(nodes[nid]["lat"], nodes[nid]["lon"]) for nid in ways[wid]["nodes"] if nid in nodes]

    # Normalize Qibly trunk 28817577 to run West->East (it is digitized East->West in OSM)
    track_definitions = [
        {"way_id": 530266075, "role": "bahri_main_trunk", "line_type": "RAML", "reverse": False, "bake_interval": 0.5},
        {"way_id": 28817577, "role": "qibly_main_trunk", "line_type": "RAML", "reverse": True, "bake_interval": 0.5},
        {"way_id": 178125340, "role": "raml_stub_bay_2", "line_type": "RAML", "reverse": True, "bake_interval": 0.5},
        {"way_id": 614224642, "role": "raml_stub_bay_3", "line_type": "RAML", "reverse": False, "bake_interval": 0.5},
        {"way_id": 687668606, "role": "qaed_ibrahim_loop", "line_type": "RAML", "reverse": False, "bake_interval": 0.25},
        {"way_id": 44639695, "role": "city_tram_throat_qibly", "line_type": "MADINA", "reverse": True, "bake_interval": 0.5},
        {"way_id": 509244232, "role": "city_tram_west_qibly", "line_type": "MADINA", "reverse": True, "bake_interval": 0.5},
        {"way_id": 1181222683, "role": "city_tram_west_bahri", "line_type": "MADINA", "reverse": True, "bake_interval": 0.5},
    ]

    full_tracks: list[dict[str, Any]] = []
    for td in track_definitions:
        pts = way_pts(td["way_id"])
        if td["reverse"]:
            pts = list(reversed(pts))
        full_tracks.append({**td, "pts": pts})

    # Coastline 9557087: isolate southern Eastern Harbour shore arc (idx 422..460, reversed so West->East)
    raw_coast = way_pts(9557087)
    coast_arc_indices = [i for i, p in enumerate(raw_coast) if -460.0 <= p[0] <= 800.0 and p[1] > -820.0]
    coast_arc = [raw_coast[i] for i in sorted(coast_arc_indices, reverse=True)]

    # Landmarks suppression lookup
    landmarks = landmarks_doc["landmarks"]
    suppress_way_ids: set[int] = set()
    for lm in landmarks:
        if lm.get("osm_way_id") is not None:
            suppress_way_ids.add(int(lm["osm_way_id"]))
        for ew in lm.get("extra_suppress_way_ids", []):
            suppress_way_ids.add(int(ew))

    # Pre-extract OSM roads and buildings
    osm_roads: list[dict[str, Any]] = []
    osm_buildings: list[dict[str, Any]] = []
    osm_trees: list[tuple[float, float]] = []

    road_widths = {
        "trunk": 15.0,
        "primary": 13.0,
        "secondary": 11.0,
        "tertiary": 9.0,
        "unclassified": 8.0,
        "residential": 7.0,
        "service": 5.0,
        "footway": 3.5,
        "pedestrian": 5.0,
    }

    for el in raw["elements"]:
        if el["type"] == "node":
            t = el.get("tags", {})
            if t.get("natural") == "tree":
                osm_trees.append(latlon_to_xz(el["lat"], el["lon"]))
        elif el["type"] == "way":
            t = el.get("tags", {})
            if "highway" in t and t["highway"] in road_widths:
                pts = way_pts(el["id"])
                if len(pts) >= 2:
                    osm_roads.append({
                        "way_id": el["id"],
                        "highway": t["highway"],
                        "width_m": road_widths[t["highway"]],
                        "name": t.get("name:en", t.get("name", "")),
                        "pts": pts,
                    })
            if "building" in t:
                pts = way_pts(el["id"])
                if len(pts) >= 4 and dist2d(pts[0], pts[-1]) < 0.5:
                    pts = pts[:-1]
                if len(pts) >= 3:
                    # Ensure CCW or consistent winding
                    if polygon_area_signed(pts) < 0:
                        pts = list(reversed(pts))
                    osm_buildings.append({
                        "way_id": el["id"],
                        "tags": t,
                        "poly": pts,
                    })

    # Compile each active segment
    all_tracks_pts = [t["pts"] for t in full_tracks]

    for seg in manifest["segments"]:
        if not seg.get("active", True):
            continue
        seg_id = seg["segment_id"]
        s_min = float(seg["s_min_m"])
        s_max = float(seg["s_max_m"])
        district = seg["district"]

        # 1. Clip Tracks to [s_min, s_max]
        seg_tracks: list[dict[str, Any]] = []
        for td in full_tracks:
            clipped_pieces = clip_polyline_s_band(td["pts"], ux, uz, s_min, s_max)
            for idx_p, piece in enumerate(clipped_pieces):
                if polyline_length(piece) < 1.0:
                    continue
                if seg_id == "seg_02_qaed_ibrahim_to_azarita" and td["role"] == "qibly_main_trunk":
                    # A 1.3 degree kink at the old OSM stop cuts through a straight
                    # coping. Begin the final straight 72 m before Champollion.
                    # Keep both segment seams and the crossing vertex fixed.
                    if len(piece) == 4:
                        piece[1] = sample_polyline(piece, polyline_length(piece[:3]) - 72.0)[0]
                edge_id = f"{seg_id}__{td['role']}" if idx_p == 0 else f"{seg_id}__{td['role']}_{idx_p}"
                p_start = piece[0]
                p_end = piece[-1]
                _, t_start = sample_polyline(piece, 0.0)
                _, t_end = sample_polyline(piece, polyline_length(piece))
                seg_tracks.append({
                    "edge_id": edge_id,
                    "osm_way_id": td["way_id"],
                    "role": td["role"],
                    "line_type": td["line_type"],
                    "bake_interval_m": td["bake_interval"],
                    "length_m": round(polyline_length(piece), 4),
                    "points_xyz": [[round(p[0], 4), TOR_Y, round(p[1], 4)] for p in piece],
                    "start_tangent_xz": [round(t_start[0], 6), round(t_start[1], 6)],
                    "end_tangent_xz": [round(t_end[0], 6), round(t_end[1], 6)],
                    "touches_boundary_in": abs(s_coord(p_start) - s_min) < 0.05 or abs(s_coord(p_end) - s_min) < 0.05,
                    "touches_boundary_out": abs(s_coord(p_start) - s_max) < 0.05 or abs(s_coord(p_end) - s_max) < 0.05,
                })

        # Track polylines in 2D for clearance checks (include nearby tracks from full network)
        local_track_polys_2d = [
            [(p[0], p[2]) for p in tr["points_xyz"]] for tr in seg_tracks
        ]
        # Also include full track segments overlapping [s_min-25, s_max+25] for edge clearance near boundaries
        expanded_track_polys_2d: list[list[tuple[float, float]]] = []
        for td in full_tracks:
            expanded_track_polys_2d.extend(clip_polyline_s_band(td["pts"], ux, uz, s_min - 25.0, s_max + 25.0))

        if seg_id.startswith("seg_02_"):
            expanded_track_polys_2d.extend(local_track_polys_2d)

        # 2. Clip Coastline to [s_min, s_max]
        coast_pieces = clip_polyline_s_band(coast_arc, ux, uz, s_min, s_max)
        # Ensure we always have a clean West->East coastline polyline across [s_min, s_max]
        coast_pts: list[tuple[float, float]] = []
        if coast_pieces:
            # Concatenate sorted by s_coord
            coast_pieces.sort(key=lambda pl: s_coord(pl[0]))
            for cp in coast_pieces:
                if s_coord(cp[-1]) < s_coord(cp[0]):
                    cp = list(reversed(cp))
                for p in cp:
                    if not coast_pts or dist2d(coast_pts[-1], p) > 0.1:
                        coast_pts.append(p)
        coast_pts = densify_polyline(coast_pts, max_step_m=15.0)

        # 3. Clip Roads to [s_min, s_max] & filter Qibly <= 115 m
        seg_roads: list[dict[str, Any]] = []
        for rd in osm_roads:
            pieces = clip_polyline_s_band(rd["pts"], ux, uz, s_min, s_max)
            for idx_r, piece in enumerate(pieces):
                if polyline_length(piece) < 1.5:
                    continue
                avg_q = sum(q_coord(p) for p in piece) / len(piece)
                if avg_q > 118.0:
                    continue
                # Check if road is near coastline (don't render inland footways > 115 m)
                is_corniche = "Geish" in rd["name"] or rd["highway"] == "trunk"
                seg_roads.append({
                    "road_id": f"rd_{rd['way_id']}_{idx_r}",
                    "osm_way_id": rd["way_id"],
                    "highway": rd["highway"],
                    "width_m": rd["width_m"],
                    "name": rd["name"],
                    "is_corniche": is_corniche,
                    "points_xyz": [[round(p[0], 3), round(TOR_Y - 0.03, 3), round(p[1], 3)] for p in piece],
                })

        # 4. Process Buildings: Clip, Dual-Key Suppress, Height Synthesis, Clearance Retract
        seg_buildings: list[dict[str, Any]] = []
        adjustments: list[dict[str, Any]] = []
        seg_landmarks = [lm for lm in landmarks if lm["segment_id"] == seg_id]
        suppress_polys = [
            [(p[0], p[1]) for p in lm["suppress_polygon_xz"]] for lm in landmarks
        ]

        priors = standards["building_synthesis_priors"]
        dist_cfg = priors["districts"].get(district, priors["districts"]["raml_belle_epoque"])
        fl_min, fl_max = dist_cfg["floors_range"]

        for bldg in osm_buildings:
            poly = list(bldg["poly"])
            cx = sum(p[0] for p in poly) / len(poly)
            cz = sum(p[1] for p in poly) / len(poly)
            sc = s_coord((cx, cz))
            qc = q_coord((cx, cz))
            if sc < s_min or sc >= s_max:
                continue
            if qc > 110.0:
                continue

            wid = int(bldg["way_id"])
            if wid in suppress_way_ids:
                adjustments.append({
                    "osm_way_id": wid,
                    "action": "suppressed_by_osm_way_id",
                    "reason": "Hero landmark override",
                })
                continue

            if any(polygons_overlap(poly, sp) for sp in suppress_polys):
                adjustments.append({
                    "osm_way_id": wid,
                    "action": "suppressed_by_polygon_xz",
                    "reason": "Overlaps hero landmark suppress_polygon_xz",
                })
                continue

            # Determine detail tier
            detail_tier = "full" if qc <= 60.0 else "backdrop"

            # Synthesize height deterministically (unless OSM specifies building:levels or height)
            tags = bldg["tags"]
            floors = None
            if "building:levels" in tags:
                try:
                    floors = max(1, int(float(tags["building:levels"])))
                except ValueError:
                    floors = None
            if floors is None:
                if qc < -10.0 and sc > 165.0:
                    # Corniche / plaza civic & midrise
                    c_min, c_max = priors["districts"]["corniche_midrise"]["floors_range"]
                    floors = c_min + (fnv1a_32(f"bldg_fl_{wid}") % (c_max - c_min + 1))
                else:
                    floors = fl_min + (fnv1a_32(f"bldg_fl_{wid}") % (fl_max - fl_min + 1))
            height_m = priors["ground_floor_height_m"] + max(0, floors - 1) * priors["upper_floor_height_m"]
            if "height" in tags:
                try:
                    h_val = float(str(tags["height"]).replace("m", "").strip())
                    if 3.0 <= h_val <= 80.0:
                        height_m = h_val
                except ValueError:
                    pass

            # Clearance check & vertex retraction (>= 2.25 m + curve overthrow from all tracks)
            retracted = False
            max_push = 0.0
            for _pass in range(4):
                changed = False
                for vi in range(len(poly)):
                    vx, vz = poly[vi]
                    best_d = 1e9
                    best_proj = (vx, vz)
                    best_overthrow = 0.0
                    for tpoly in expanded_track_polys_2d:
                        if len(tpoly) < 2:
                            continue
                        d, proj, idx_t = point_to_polyline_dist((vx, vz), tpoly)
                        if d < best_d:
                            best_d = d
                            best_proj = proj
                            # approximate arc distance for curve overthrow
                            arc_d = sum(dist2d(tpoly[k], tpoly[k + 1]) for k in range(idx_t))
                            r_est = estimate_local_radius(tpoly, arc_d)
                            best_overthrow = curve_overthrow_m(r_est)
                    req = 2.30 + best_overthrow
                    if best_d < req:
                        dx = vx - best_proj[0]
                        dz = vz - best_proj[1]
                        l = math.hypot(dx, dz)
                        if l < 1e-4:
                            # push along Qibly/Bahri normal away from track
                            sign = 1.0 if qc >= 0 else -1.0
                            dx, dz = qx * sign, qz * sign
                            l = 1.0
                        push = req - best_d + 0.05
                        poly[vi] = (vx + (dx / l) * push, vz + (dz / l) * push)
                        max_push = max(max_push, push)
                        retracted = True
                        changed = True
                if not changed:
                    break

            area = abs(polygon_area_signed(poly))
            if area < 4.0:
                adjustments.append({
                    "osm_way_id": wid,
                    "action": "dropped_sliver",
                    "area_m2": round(area, 2),
                })
                continue

            if retracted:
                adjustments.append({
                    "osm_way_id": wid,
                    "action": "retracted_from_track_clearance",
                    "max_push_m": round(max_push, 3),
                })

            palette_idx = fnv1a_32(f"bldg_pal_{wid}") % 5
            shutter_idx = fnv1a_32(f"bldg_sh_{wid}") % 2
            seed_u = fnv_unit(f"bldg_seed_{wid}")

            seg_buildings.append({
                "building_id": f"bldg_{wid}",
                "osm_way_id": wid,
                "synthetic": False,
                "detail_tier": detail_tier,
                "floors": floors,
                "height_m": round(height_m, 2),
                "base_y": TOR_Y,
                "palette_index": palette_idx,
                "shutter_index": shutter_idx,
                "seed_unit": round(seed_u, 4),
                "has_arcade": floors >= 4 and detail_tier == "full",
                "has_balconies": detail_tier == "full" and floors >= 3,
                "polygon_xz": [[round(p[0], 3), round(p[1], 3)] for p in poly],
            })

        # 4b. Deterministic Streetwall Synthesis for unmapped Qibly gaps (seg_01 & west seg_02)
        if seg_id in ("seg_01_raml_to_qaed_ibrahim", "seg_02_qaed_ibrahim_to_azarita"):
            existing_polys = [
                [(p[0], p[1]) for p in b["polygon_xz"]] for b in seg_buildings
            ] + suppress_polys

            # Reference centerline along Qibly side from bahri/qibly trunks
            qibly_trunk = [t for t in full_tracks if t["role"] == "qibly_main_trunk"][0]["pts"]
            s_cursor = s_min + 12.0
            while s_cursor < s_max - 14.0:
                lot_w = 18.0 + (fnv1a_32(f"lotw_{seg_id}_{int(s_cursor)}") % 8)
                if s_cursor + lot_w > s_max - 6.0:
                    break
                s_mid = s_cursor + 0.5 * lot_w
                # Find track Qibly lateral coord at s_mid
                # Sample closest point on qibly_trunk with matching s
                best_tp = min(
                    densify_polyline(qibly_trunk, 5.0),
                    key=lambda p: abs(s_coord(p) - s_mid),
                )
                q_track = q_coord(best_tp)

                for tier_name, q_off_in, depth_m, fl_lo, fl_hi in [
                    ("full", 14.0, 24.0, 6, 9),
                    ("backdrop", 58.0, 32.0, 6, 10),
                ]:
                    q0 = q_track + q_off_in
                    q1 = q0 + depth_m
                    if q1 > 108.0:
                        continue
                    # Build aligned rectangle in (s, q) -> (x, z)
                    corners_sq = [
                        (s_cursor + 1.5, q0),
                        (s_cursor + lot_w - 1.5, q0),
                        (s_cursor + lot_w - 1.5, q1),
                        (s_cursor + 1.5, q1),
                    ]
                    poly = [(s * ux + q * qx, s * uz + q * qz) for (s, q) in corners_sq]
                    # Check no overlap with existing OSM buildings, roads, or tracks
                    if any(polygons_overlap(poly, ep) for ep in existing_polys):
                        continue
                    road_hit = False
                    for rd in osm_roads:
                        if rd["highway"] in ("footway", "service"):
                            continue
                        for pv in poly:
                            d_r, _, _ = point_to_polyline_dist(pv, rd["pts"])
                            if d_r < 0.5 * rd["width_m"] + 2.5:
                                road_hit = True
                                break
                        if road_hit:
                            break
                    if road_hit:
                        continue
                    track_hit = False
                    for tpoly in expanded_track_polys_2d:
                        for pv in poly:
                            d_t, _, _ = point_to_polyline_dist(pv, tpoly)
                            if d_t < 6.0:
                                track_hit = True
                                break
                        if track_hit:
                            break
                    if track_hit:
                        continue

                    syn_id = f"syn_{seg_id}_{tier_name}_{int(s_cursor)}"
                    fl = fl_lo + (fnv1a_32(syn_id) % (fl_hi - fl_lo + 1))
                    h_m = priors["ground_floor_height_m"] + (fl - 1) * priors["upper_floor_height_m"]
                    seg_buildings.append({
                        "building_id": syn_id,
                        "osm_way_id": None,
                        "synthetic": True,
                        "detail_tier": tier_name,
                        "floors": fl,
                        "height_m": round(h_m, 2),
                        "base_y": TOR_Y,
                        "palette_index": fnv1a_32(syn_id + "_p") % 5,
                        "shutter_index": fnv1a_32(syn_id + "_s") % 2,
                        "seed_unit": round(fnv_unit(syn_id), 4),
                        "has_arcade": tier_name == "full",
                        "has_balconies": tier_name == "full",
                        "polygon_xz": [[round(p[0], 3), round(p[1], 3)] for p in poly],
                    })
                    existing_polys.append(poly)
                s_cursor += lot_w + 2.0

        # 5. Deterministic Placements
        platforms: list[dict[str, Any]] = []
        catenary_masts: list[dict[str, Any]] = []
        wire_spans: list[dict[str, Any]] = []
        switch_levers: list[dict[str, Any]] = []
        traffic_officers: list[dict[str, Any]] = []
        streetlamps: list[dict[str, Any]] = []
        palms: list[dict[str, Any]] = []
        tetrapods: list[dict[str, Any]] = []
        parapet_piers: list[dict[str, Any]] = []
        bollards: list[dict[str, Any]] = []
        awnings: list[dict[str, Any]] = []
        rooftop_clutter: list[dict[str, Any]] = []
        parked_cars: list[dict[str, Any]] = []
        spawn_points: list[dict[str, Any]] = []

        # Helper to check distance to ALL local tracks
        def min_track_clearance(pt: tuple[float, float]) -> float:
            best = 1e9
            for tpoly in expanded_track_polys_2d:
                if len(tpoly) >= 2:
                    d, _, _ = point_to_polyline_dist(pt, tpoly)
                    if d < best:
                        best = d
            return best

        # 5a. Station Platforms (0.32 m above TOR, coping 1.33 m from track centerline -> 0.08 m gap)
        seg_stations = [st for st in manifest["stations"] if st["segment_id"] == seg_id]
        for st in seg_stations:
            st_id = st["station_id"]
            if st_id == "raml_station":
                # Dual 54 m outer platforms on the outermost Raml bays (zero conflict with inner throat tracks)
                for p_suffix, role_name, side_sign, d_override in [
                    ("bahri", "city_tram_west_bahri", -1.0, 222.0),
                    ("qibly", "raml_stub_bay_3", 1.0, 32.0),
                ]:
                    tr = next(t for t in seg_tracks if t["role"] == role_name)
                    tpts = [(p[0], p[2]) for p in tr["points_xyz"]]
                    center_d = min(max(28.0, polyline_length(tpts) - 34.0), d_override)
                    pt, tan = sample_polyline(tpts, center_d)
                    nrm = (-tan[1] * side_sign, tan[0] * side_sign)
                    plat_w = 3.0
                    coping_off = 1.33
                    center_off = coping_off + 0.5 * plat_w
                    px = pt[0] + nrm[0] * center_off
                    pz = pt[1] + nrm[1] * center_off
                    platforms.append({
                        "platform_id": f"{st_id}_{p_suffix}",
                        "station_id": st_id,
                        "name_en": st["name_en"],
                        "name_ar": st["name_ar"],
                        "served_edge_id": tr["edge_id"],
                        "served_offset_m": round(center_d, 3),
                        "side": "BAHRI" if side_sign < 0 else "QIBLY",
                        "length_m": 54.0,
                        "width_m": plat_w,
                        "height_above_tor_m": 0.32,
                        "coping_offset_m": coping_off,
                        "carbody_gap_m": 0.08,
                        "center_xyz": [round(px, 3), TOR_Y, round(pz, 3)],
                        "tangent_xz": [round(tan[0], 6), round(tan[1], 6)],
                        "outward_normal_xz": [round(nrm[0], 6), round(nrm[1], 6)],
                        "has_canopy": False,
                    })
            elif st_id in ("qaed_ibrahim", "azarita"):
                # Straight 48 m modules must clear both the loop turnouts and the
                # road. Measure along each edge from its own physical landmark.
                # Champollion has 11 m of traffic lanes; leave a 12 m half-width
                # between platform tips and road centre for tapers and crossings.
                # Distances beyond the observed stagger are layout estimates.
                for p_suffix, side_sign in [("bahri", -1.0), ("qibly", 1.0)]:
                    tr = next(t for t in seg_tracks if t["role"] == p_suffix + "_main_trunk")
                    tpts = [(p[0], p[2]) for p in tr["points_xyz"]]
                    if st_id == "azarita":
                        anchor = (527.0446, -305.4345) if p_suffix == "bahri" else (528.3598, -301.5761)
                        shift = -side_sign * 36.0
                    elif p_suffix == "bahri":
                        anchor, shift = (248.1976, -158.8375), 50.8  # loop switch
                    else:
                        anchor, shift = (223.7524, -142.4282), 32.3  # allow front overhang out of bend
                    _, proj, idx = point_to_polyline_dist(anchor, tpts)
                    arc_d = polyline_length(tpts[:idx+1]) + dist2d(tpts[idx], proj) + shift
                    pt, tan = sample_polyline(tpts, arc_d)
                    nrm = (-tan[1] * side_sign, tan[0] * side_sign)
                    plat_w = 2.8
                    coping_off = 1.33
                    center_off = coping_off + 0.5 * plat_w
                    px = pt[0] + nrm[0] * center_off
                    pz = pt[1] + nrm[1] * center_off
                    platforms.append({
                        "platform_id": f"{st_id}_{p_suffix}",
                        "station_id": st_id,
                        "name_en": st["name_en"],
                        "name_ar": st["name_ar"],
                        "served_edge_id": tr["edge_id"],
                        "served_offset_m": round(arc_d, 3),
                        "side": "BAHRI" if side_sign < 0 else "QIBLY",
                        "length_m": 48.0,
                        "width_m": plat_w,
                        "height_above_tor_m": 0.32,
                        "coping_offset_m": coping_off,
                        "carbody_gap_m": 0.08,
                        "center_xyz": [round(px, 3), round(TOR_Y - 0.03 + 0.085, 3), round(pz, 3)],
                        "tangent_xz": [round(tan[0], 6), round(tan[1], 6)],
                        "outward_normal_xz": [round(nrm[0], 6), round(nrm[1], 6)],
                        "has_canopy": st_id == "qaed_ibrahim",
                    })
        # 5b. Manual Track-Switch Levers (NO automated tram traffic lights!)
        seg_switches = [sw for sw in manifest["verified_switches"] if sw["segment_id"] == seg_id]
        for sw in seg_switches:
            nid = int(sw["osm_node_id"])
            sp = latlon_to_xz(nodes[nid]["lat"], nodes[nid]["lon"])
            # Try Bahri, Qibly, and diagonal offsets at 2.40 m to find safest clear spot >= 2.05 m from ALL tracks
            best_pos = None
            best_clr = -1.0
            for r_try in (2.45, 3.0, 3.8, 4.8, 6.0, 7.5, 9.0):
                for ang_deg in range(0, 360, 15):
                    rad = math.radians(ang_deg)
                    cand = (sp[0] + r_try * math.cos(rad), sp[1] + r_try * math.sin(rad))
                    clr = min_track_clearance(cand)
                    if clr >= 2.20 and clr > best_clr:
                        best_clr = clr
                        best_pos = cand
                if best_pos is not None:
                    break
            if best_pos is None:
                best_pos = (sp[0] + bx * 8.0, sp[1] + bz * 8.0)
                best_clr = min_track_clearance(best_pos)
            switch_levers.append({
                "switch_id": sw["switch_id"],
                "osm_node_id": nid,
                "junction_name": sw["junction_name"],
                "default_aspect": sw["default_aspect"],
                "switch_pos_xyz": [round(sp[0], 3), TOR_Y, round(sp[1], 3)],
                "lever_pos_xyz": [round(best_pos[0], 3), TOR_Y, round(best_pos[1], 3)],
                "track_clearance_m": round(best_clr, 3),
                "yaw_rad": round(math.atan2(ux, uz), 4),
            })

        # 5c. Traffic Officer Crossings (detect intersection with bahri/qibly tracks)
        seg_crossings = [x for x in manifest["traffic_officer_crossings"] if x["segment_id"] == seg_id]
        for xing in seg_crossings:
            hw_id = int(xing["highway_way_id"])
            rpts = way_pts(hw_id) if hw_id in ways else []
            inter_pts: list[tuple[float, float]] = []
            for tr in seg_tracks:
                tpts = [(p[0], p[2]) for p in tr["points_xyz"]]
                for i in range(len(rpts) - 1):
                    for j in range(len(tpts) - 1):
                        hit = seg_intersects(rpts[i], rpts[i + 1], tpts[j], tpts[j + 1])
                        if hit:
                            inter_pts.append(hit)
            if inter_pts:
                cx = sum(p[0] for p in inter_pts) / len(inter_pts)
                cz = sum(p[1] for p in inter_pts) / len(inter_pts)
            else:
                # Fallback along spine at approx_s_m
                cx = xing["approx_s_m"] * ux
                cz = xing["approx_s_m"] * uz
            # Place officer kiosk/post safely >= 2.45 m from nearest track
            best_pos = (cx, cz)
            best_clr = -1.0
            for ang_deg in range(0, 360, 20):
                rad = math.radians(ang_deg)
                for r_try in (2.8, 3.6, 4.5):
                    cand = (cx + r_try * math.cos(rad), cz + r_try * math.sin(rad))
                    clr = min_track_clearance(cand)
                    if clr >= 2.30 and clr < 6.0 and clr > best_clr:
                        best_clr = clr
                        best_pos = cand
            if best_clr < 2.25:
                for ang_deg in range(0, 360, 20):
                    rad = math.radians(ang_deg)
                    cand = (cx + 5.5 * math.cos(rad), cz + 5.5 * math.sin(rad))
                    clr = min_track_clearance(cand)
                    if clr > best_clr:
                        best_clr = clr
                        best_pos = cand
            traffic_officers.append({
                "crossing_id": xing["crossing_id"],
                "name_en": xing["name_en"],
                "name_ar": xing["name_ar"],
                "highway_way_id": hw_id,
                "crossing_center_xyz": [round(cx, 3), TOR_Y, round(cz, 3)],
                "officer_pos_xyz": [round(best_pos[0], 3), TOR_Y, round(best_pos[1], 3)],
                "track_clearance_m": round(best_clr, 3),
                "stop_bar_bahri_xyz": [round(cx + bx * 6.5, 3), TOR_Y, round(cz + bz * 6.5, 3)],
                "stop_bar_qibly_xyz": [round(cx + qx * 6.5, 3), TOR_Y, round(cz + qz * 6.5, 3)],
                "yaw_rad": round(math.atan2(ux, uz), 4),
            })

        # 5d. Overhead Catenary Wire Spans (for EVERY track edge) & Masts
        for tr in seg_tracks:
            tpts = [(p[0], p[2]) for p in tr["points_xyz"]]
            total_l = polyline_length(tpts)
            span_step = 28.0 if tr["role"] != "qaed_ibrahim_loop" else 5.0
            n_spans = max(1, int(math.ceil(total_l / span_step)))
            dl = total_l / float(n_spans)
            prev_stagger = 0.20
            for si in range(n_spans):
                d0 = si * dl
                d1 = (si + 1) * dl
                p0, t0 = sample_polyline(tpts, d0)
                p1, t1 = sample_polyline(tpts, d1)
                n0 = (-t0[1], t0[0])
                n1 = (-t1[1], t1[0])
                stagger0 = prev_stagger if si > 0 else 0.16
                stagger1 = -0.16 if stagger0 > 0 else 0.16
                prev_stagger = stagger1
                c0 = [round(p0[0] + n0[0] * stagger0, 3), round(TOR_Y + 5.70, 3), round(p0[1] + n0[1] * stagger0, 3)]
                c1 = [round(p1[0] + n1[0] * stagger1, 3), round(TOR_Y + 5.70, 3), round(p1[1] + n1[1] * stagger1, 3)]
                m0 = [round(p0[0] + n0[0] * stagger0 * 0.5, 3), round(TOR_Y + 6.55, 3), round(p0[1] + n0[1] * stagger0 * 0.5, 3)]
                m1 = [round(p1[0] + n1[0] * stagger1 * 0.5, 3), round(TOR_Y + 6.55, 3), round(p1[1] + n1[1] * stagger1 * 0.5, 3)]
                wire_spans.append({
                    "edge_id": tr["edge_id"],
                    "contact_start_xyz": c0,
                    "contact_end_xyz": c1,
                    "messenger_start_xyz": m0,
                    "messenger_end_xyz": m1,
                    "dropper_spacing_m": 6.5,
                    "span_length_m": round(dist2d(p0, p1), 3),
                })

            # Place catenary masts along trunk & loop lines (respecting >= 4.5 m exclusion from crossings & >= 1.95 m pole clearance)
            if tr["role"] in ("bahri_main_trunk", "city_tram_west_bahri", "qaed_ibrahim_loop"):
                mast_step = 30.0 if tr["role"] != "qaed_ibrahim_loop" else 17.5
                d_cur = 12.0
                while d_cur < total_l - 8.0:
                    # Keep the support outside the approach to Champollion
                    # and the pedestrian crossing across the mosque loop.
                    mast_s = d_cur
                    if seg_id.startswith("seg_02_") and abs(d_cur - 192.0) < .1:
                        mast_s -= 3.5
                    if tr["role"] == "qaed_ibrahim_loop" and abs(d_cur - 47.0) < .1:
                        mast_s += 6.0
                    pm, tm = sample_polyline(tpts, mast_s)
                    # Use the full road width, including the extra shoulder.
                    near_xing = any(
                        dist2d(pm, (xo["crossing_center_xyz"][0], xo["crossing_center_xyz"][2])) < (9.0 if seg_id.startswith("seg_02_") else 5.5)
                        for xo in traffic_officers
                    )
                    near_plat = any(
                        dist2d(pm, (pl["center_xyz"][0], pl["center_xyz"][2])) < 0.5 * pl["length_m"] + (1.0 if seg_id.startswith("seg_02_") else 3.5)
                        for pl in platforms
                    )
                    if not near_xing and not near_plat:
                        # Check if center mast between bahri & qibly tracks fits (>= 4.0 m track spacing -> >= 2.0 m from both)
                        nm = (-tm[1], tm[0]) # Qibly normal
                        center_cand = (pm[0] + nm[0] * 2.15, pm[1] + nm[1] * 2.15)
                        clr_center = min_track_clearance(center_cand)
                        if clr_center >= 2.02 and tr["role"] == "bahri_main_trunk":
                            catenary_masts.append({
                                "kind": "center_twin_cantilever",
                                "pos_xyz": [round(center_cand[0], 3), TOR_Y, round(center_cand[1], 3)],
                                "yaw_rad": round(math.atan2(tm[0], tm[1]), 4),
                                "clearance_m": round(clr_center, 3),
                            })
                        else:
                            # Side mast on clearest side >= 2.20 m
                            side_a = (pm[0] - nm[0] * 2.40, pm[1] - nm[1] * 2.40)
                            side_b = (pm[0] + nm[0] * 2.40, pm[1] + nm[1] * 2.40)
                            ca = min_track_clearance(side_a)
                            cb = min_track_clearance(side_b)
                            chosen, clr_chosen, flip = (side_a, ca, 0.0) if ca >= cb else (side_b, cb, math.pi)
                            # The car nose sweeps past the outer support on the
                            # western return. Support this span from the island.
                            if tr["role"] == "qaed_ibrahim_loop" and abs(mast_s - 82.0) < .1:
                                chosen, clr_chosen, flip = side_a, ca, 0.0
                            if clr_chosen >= 2.02:
                                catenary_masts.append({
                                    "kind": "side_cantilever",
                                    "pos_xyz": [round(chosen[0], 3), TOR_Y, round(chosen[1], 3)],
                                    "yaw_rad": round(math.atan2(tm[0], tm[1]) + flip, 4),
                                    "clearance_m": round(clr_chosen, 3),
                                })
                    d_cur += mast_step

        # 5e. Coastline Parapet Piers, Tetrapods, & Vintage Double-Arm Corniche Lanterns
        if len(coast_pts) >= 2:
            c_len = polyline_length(coast_pts)
            # Parapet piers every 12 m along coastline
            d_c = 4.0
            while d_c < c_len - 2.0:
                pc, tc = sample_polyline(coast_pts, d_c)
                nc_sea = (tc[1], -tc[0]) # RIGHT of West->East coastline is seaward (-Z / Bahri)
                # Verify normal points Bahri (dot with (bx, bz) > 0)
                if nc_sea[0] * bx + nc_sea[1] * bz < 0:
                    nc_sea = (-nc_sea[0], -nc_sea[1])
                parapet_piers.append({
                    "pos_xyz": [round(pc[0], 3), SEAWALL_Y, round(pc[1], 3)],
                    "yaw_rad": round(math.atan2(tc[0], tc[1]), 4),
                })
                # Corniche vintage double-arm lantern 2.2 m landward of seawall
                lx = pc[0] - nc_sea[0] * 2.2
                lz = pc[1] - nc_sea[1] * 2.2
                if min_track_clearance((lx, lz)) >= 2.2:
                    streetlamps.append({
                        "kind": "corniche_double_lantern",
                        "pos_xyz": [round(lx, 3), SEAWALL_Y + 0.15, round(lz, 3)],
                        "yaw_rad": round(math.atan2(tc[0], tc[1]), 4),
                    })
                d_c += 18.0

            # Concrete Tetrapods (3.5 - 14.0 m seaward of seawall)
            d_t = 3.0
            while d_t < c_len - 2.0:
                pt_c, tc = sample_polyline(coast_pts, d_t)
                nc_sea = (tc[1], -tc[0])
                if nc_sea[0] * bx + nc_sea[1] * bz < 0:
                    nc_sea = (-nc_sea[0], -nc_sea[1])
                # Two staggered rows of 3-10 ton concrete tetrapods
                for row_idx, base_off in enumerate((4.5, 9.5)):
                    u_jit = fnv_unit(f"tetra_{seg_id}_{int(d_t)}_{row_idx}")
                    off = base_off + (u_jit - 0.5) * 3.0
                    tx = pt_c[0] + nc_sea[0] * off
                    tz = pt_c[1] + nc_sea[1] * off
                    ty = 0.65 if row_idx == 0 else -0.15
                    tetrapods.append({
                        "pos_xyz": [round(tx, 3), ty, round(tz, 3)],
                        "rot_xyz": [
                            round((fnv_unit(f"tr1_{tx}_{tz}") - 0.5) * 0.5, 3),
                            round(fnv_unit(f"tr2_{tx}_{tz}") * 6.283, 3),
                            round((fnv_unit(f"tr3_{tx}_{tz}") - 0.5) * 0.5, 3),
                        ],
                        "scale": round(0.95 + 0.35 * u_jit, 3),
                    })
                d_t += 5.2

        # 5f. Corridor Streetlamps, Date Palms, Bollards, Awnings, Rooftop Clutter, Parked Cars
        # Highway streetlamps along corridor edges
        bahri_tr = [t for t in seg_tracks if t["role"] == "bahri_main_trunk"]
        if bahri_tr:
            bpts = [(p[0], p[2]) for p in bahri_tr[0]["points_xyz"]]
            blen = polyline_length(bpts)
            d_l = 16.0
            while d_l < blen - 10.0:
                pl, tl = sample_polyline(bpts, d_l)
                nl_b = (tl[1], -tl[0])
                if nl_b[0] * bx + nl_b[1] * bz < 0:
                    nl_b = (-nl_b[0], -nl_b[1])
                cand_l = (pl[0] + nl_b[0] * 6.5, pl[1] + nl_b[1] * 6.5)
                if min_track_clearance(cand_l) >= 2.25:
                    streetlamps.append({
                        "kind": "corridor_streetlamp",
                        "pos_xyz": [round(cand_l[0], 3), TOR_Y, round(cand_l[1], 3)],
                        "yaw_rad": round(math.atan2(tl[0], tl[1]), 4),
                    })
                # Bollards along curbed street-tram separation
                cand_b = (pl[0] - nl_b[0] * 6.2, pl[1] - nl_b[1] * 6.2)
                if min_track_clearance(cand_b) >= 2.10:
                    bollards.append({
                        "pos_xyz": [round(cand_b[0], 3), TOR_Y, round(cand_b[1], 3)],
                        "yaw_rad": round(math.atan2(tl[0], tl[1]), 4),
                    })
                d_l += 34.0

        # OSM Trees -> Palms (plus signature ring of tall palms around El Qaed Ibrahim Mosque!)
        for idx_t, tp in enumerate(osm_trees):
            st = s_coord(tp)
            qt = q_coord(tp)
            if s_min <= st < s_max and qt <= 105.0 and min_track_clearance(tp) >= 2.6:
                palms.append({
                    "pos_xyz": [round(tp[0], 3), TOR_Y, round(tp[1], 3)],
                    "yaw_rad": round(fnv_unit(f"palm_osm_{idx_t}") * 6.283, 3),
                    "scale": round(0.9 + 0.35 * fnv_unit(f"palm_s_{idx_t}"), 3),
                })

        if seg_id == "seg_01_raml_to_qaed_ibrahim":
            # Iconic perimeter ring of 28 tall date palms around El Qaed Ibrahim Mosque (center 267.5, -203.5)
            mx, mz = 267.5, -203.5
            for k in range(28):
                ang = (k / 28.0) * 2.0 * math.pi
                rad = 26.5 + (k % 2) * 2.5
                px = mx + rad * math.cos(ang)
                pz = mz + rad * math.sin(ang)
                if min_track_clearance((px, pz)) >= 2.8:
                    palms.append({
                        "pos_xyz": [round(px, 3), TOR_Y, round(pz, 3)],
                        "yaw_rad": round(fnv_unit(f"mosque_palm_{k}") * 6.283, 3),
                        "scale": round(1.05 + 0.25 * fnv_unit(f"mosque_ps_{k}"), 3),
                    })

        # Corniche promenade palms
        if len(coast_pts) >= 2:
            c_len = polyline_length(coast_pts)
            d_p = 12.0
            while d_p < c_len - 8.0:
                pc, tc = sample_polyline(coast_pts, d_p)
                nc_sea = (tc[1], -tc[0])
                if nc_sea[0] * bx + nc_sea[1] * bz < 0:
                    nc_sea = (-nc_sea[0], -nc_sea[1])
                px = pc[0] - nc_sea[0] * 5.2
                pz = pc[1] - nc_sea[1] * 5.2
                if min_track_clearance((px, pz)) >= 2.8:
                    palms.append({
                        "pos_xyz": [round(px, 3), TOR_Y, round(pz, 3)],
                        "yaw_rad": round(fnv_unit(f"cpalm_{seg_id}_{int(d_p)}") * 6.283, 3),
                        "scale": round(0.95 + 0.3 * fnv_unit(f"cpalms_{seg_id}_{int(d_p)}"), 3),
                    })
                d_p += 28.0

        # Awnings & Rooftop clutter on full-detail buildings
        for b in seg_buildings:
            if b["detail_tier"] != "full":
                continue
            poly = [(p[0], p[1]) for p in b["polygon_xz"]]
            cx = sum(p[0] for p in poly) / len(poly)
            cz = sum(p[1] for p in poly) / len(poly)
            roof_y = b["base_y"] + b["height_m"]
            rooftop_clutter.append({
                "kind": "water_tank" if fnv1a_32(b["building_id"] + "_rt") % 2 == 0 else "ac_unit",
                "pos_xyz": [round(cx, 3), round(roof_y, 3), round(cz, 3)],
                "yaw_rad": round(fnv_unit(b["building_id"] + "_rty") * 6.283, 3),
            })
            # Awning along first edge facing track if >= 3.2 m away
            p0, p1 = poly[0], poly[1]
            mx_e = 0.5 * (p0[0] + p1[0])
            mz_e = 0.5 * (p0[1] + p1[1])
            if dist2d(p0, p1) >= 5.0 and min_track_clearance((mx_e, mz_e)) >= 3.2:
                ex = p1[0] - p0[0]
                ez = p1[1] - p0[1]
                awnings.append({
                    "pos_xyz": [round(mx_e, 3), round(b["base_y"] + 3.4, 3), round(mz_e, 3)],
                    "yaw_rad": round(math.atan2(ex, ez), 4),
                    "color_index": fnv1a_32(b["building_id"] + "_aw") % 3,
                })

        # Parked cars along road edges (strictly >= 3.2 m from any track!)
        for rd in seg_roads:
            if rd["highway"] not in ("secondary", "tertiary", "residential"):
                continue
            rpts = [(p[0], p[2]) for p in rd["points_xyz"]]
            rlen = polyline_length(rpts)
            if rlen < 22.0:
                continue
            for dc in range(12, int(rlen) - 8, 22):
                pc, tc = sample_polyline(rpts, float(dc))
                nc = (-tc[1], tc[0])
                cand_c = (pc[0] + nc[0] * (0.5 * rd["width_m"] - 1.1), pc[1] + nc[1] * (0.5 * rd["width_m"] - 1.1))
                if min_track_clearance(cand_c) >= 3.5:
                    parked_cars.append({
                        "kind": "alex_taxi" if fnv1a_32(f"car_{rd['road_id']}_{dc}") % 3 == 0 else "sedan",
                        "pos_xyz": [round(cand_c[0], 3), TOR_Y, round(cand_c[1], 3)],
                        "yaw_rad": round(math.atan2(tc[0], tc[1]), 4),
                        "color_index": fnv1a_32(f"carc_{rd['road_id']}_{dc}") % 4,
                    })

        # 5g. TramSpawnPoints
        if seg_id == "seg_00_raml_terminus":
            spawn_points.extend([
                {
                    "spawn_id": "spawn_raml_bahri_eastbound",
                    "route_id": "raml_blue_main",
                    "edge_id": "seg_00_raml_terminus__bahri_main_trunk",
                    "start_offset_m": 28.0,
                    "direction": 1,
                    "line_type": "RAML",
                    "pos_xyz": [round(sample_polyline([(p[0], p[2]) for p in seg_tracks[0]["points_xyz"]], 28.0)[0][0], 3), TOR_Y, round(sample_polyline([(p[0], p[2]) for p in seg_tracks[0]["points_xyz"]], 28.0)[0][1], 3)],
                },
                {
                    "spawn_id": "spawn_raml_qibly_bay2",
                    "route_id": "raml_blue_bay2",
                    "edge_id": "seg_00_raml_terminus__raml_stub_bay_2",
                    "start_offset_m": 25.0,
                    "direction": 1,
                    "line_type": "RAML",
                    "pos_xyz": [20.0, TOR_Y, -15.0],
                },
                {
                    "spawn_id": "spawn_madina_west_approach",
                    "route_id": "madina_yellow_city",
                    "edge_id": "seg_00_raml_terminus__city_tram_west_qibly",
                    "start_offset_m": 40.0,
                    "direction": 1,
                    "line_type": "MADINA",
                    "pos_xyz": [-200.0, TOR_Y, 130.0],
                },
            ])
        elif seg_id == "seg_01_raml_to_qaed_ibrahim":
            spawn_points.append({
                "spawn_id": "spawn_qaed_westbound_npc",
                "route_id": "raml_blue_return",
                "edge_id": "seg_01_raml_to_qaed_ibrahim__qibly_main_trunk",
                "start_offset_m": 120.0,
                "direction": -1,
                "line_type": "RAML",
                "pos_xyz": [280.0, TOR_Y, -172.0],
            })
        elif seg_id == "seg_02_qaed_ibrahim_to_azarita":
            spawn_points.append({
                "spawn_id": "spawn_azarita_westbound_npc",
                "route_id": "raml_blue_return",
                "edge_id": "seg_02_qaed_ibrahim_to_azarita__qibly_main_trunk",
                "start_offset_m": 150.0,
                "direction": -1,
                "line_type": "RAML",
                "pos_xyz": [491.2, TOR_Y, -281.2],
            })

        # Write <seg_id>.geo.json
        geo_doc = {
            "schema_version": "1.0.0",
            "segment_id": seg_id,
            "order_index": seg["order_index"],
            "s_min_m": s_min,
            "s_max_m": s_max,
            "tor_y_m": TOR_Y,
            "seawall_y_m": SEAWALL_Y,
            "parapet_height_m": PARAPET_H,
            "sea_apron_offshore_m": 250.0,
            "corridor_spine": manifest["corridor_spine"],
            "tracks": seg_tracks,
            "coastline_xz": [[round(p[0], 3), round(p[1], 3)] for p in coast_pts],
            "roads": seg_roads,
            "buildings": seg_buildings,
            "landmarks": seg_landmarks,
        }
        with open(COMPILED_DIR / f"{seg_id}.geo.json", "w", encoding="utf-8") as f:
            json.dump(geo_doc, f, indent=2, ensure_ascii=False)

        # Write <seg_id>.placements.json
        placements_doc = {
            "schema_version": "1.0.0",
            "segment_id": seg_id,
            "platforms": platforms,
            "catenary_masts": catenary_masts,
            "wire_spans": wire_spans,
            "switch_levers": switch_levers,
            "traffic_officers": traffic_officers,
            "streetlamps": streetlamps,
            "palms": palms,
            "tetrapods": tetrapods,
            "parapet_piers": parapet_piers,
            "bollards": bollards,
            "awnings": awnings,
            "rooftop_clutter": rooftop_clutter,
            "parked_cars": parked_cars,
            "spawn_points": spawn_points,
        }
        with open(COMPILED_DIR / f"{seg_id}.placements.json", "w", encoding="utf-8") as f:
            json.dump(placements_doc, f, indent=2, ensure_ascii=False)

        # Write <seg_id>.adjustments.json
        adj_doc = {
            "schema_version": "1.0.0",
            "segment_id": seg_id,
            "adjustment_count": len(adjustments),
            "adjustments": adjustments,
        }
        with open(COMPILED_DIR / f"{seg_id}.adjustments.json", "w", encoding="utf-8") as f:
            json.dump(adj_doc, f, indent=2, ensure_ascii=False)

        print(
            f"Compiled {seg_id}: tracks={len(seg_tracks)}, roads={len(seg_roads)}, "
            f"bldgs={len(seg_buildings)}, platforms={len(platforms)}, "
            f"switches={len(switch_levers)}, officers={len(traffic_officers)}, "
            f"masts={len(catenary_masts)}, wires={len(wire_spans)}, "
            f"palms={len(palms)}, tetrapods={len(tetrapods)}, adjustments={len(adjustments)}"
        )


if __name__ == "__main__":
    main()

