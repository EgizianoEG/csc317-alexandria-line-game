#!/usr/bin/env python3
"""Fetch live OpenStreetMap Overpass data for Alexandria Line and inspect track topology."""

from __future__ import annotations

import argparse
import json
import math
import sys
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_DIR = REPO_ROOT / "assets" / "map_data" / "raw"
OVERPASS_OUTPUT_PATH = RAW_DIR / "alexandria_corridor.overpass.json"
TOPOLOGY_OUTPUT_PATH = RAW_DIR / "topology_summary.json"

BBOX = {
    "south": 31.1990,
    "west": 29.8970,
    "north": 31.2145,
    "east": 29.9210,
}

OVERPASS_MIRRORS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
]

OVERPASS_QUERY = """[out:json][timeout:120];
(
  way["railway"~"tram|disused"](31.1990,29.8970,31.2145,29.9210);
  relation["route"="tram"](31.1990,29.8970,31.2145,29.9210);
  way(id:530266075,624199073,28817577,509241424,178125340,614224642,614224646,614224647,687668606,44639695,509244232,1181222683,9557087,385725357,614224641,110658142,263558344,916734844,1181247153,1181247152,1181247150);
  way["natural"="coastline"](31.1990,29.8970,31.2145,29.9210);
  way["building"](31.1990,29.8970,31.2145,29.9210);
  way["highway"](31.1990,29.8970,31.2145,29.9210);
  way["amenity"](31.1990,29.8970,31.2145,29.9210);
  way["leisure"](31.1990,29.8970,31.2145,29.9210);
  way["place"](31.1990,29.8970,31.2145,29.9210);
  node["railway"="tram_stop"](31.1990,29.8970,31.2145,29.9210);
  node["public_transport"](31.1990,29.8970,31.2145,29.9210);
  node["natural"="tree"](31.1990,29.8970,31.2145,29.9210);
  way["natural"="tree_row"](31.1990,29.8970,31.2145,29.9210);
  node(id:5149459855,316824639,1263173062,1263172984,4984424561,1091401101,6095519914,6095433436,6095433435,6095471258,5810380947,5149459857,5810380937,1884999056,6446573608,6446573609,6446573597);
);
(._;>;);
out body;
"""

ORIGIN_NODE_ID = 5149459855
EXPECTED_ORIGIN_LAT = 31.2014345
EXPECTED_ORIGIN_LON = 29.9010964

# WGS84 ellipsoid constants for exact local tangent ENU projection.
WGS84_A = 6378137.0
WGS84_F = 1.0 / 298.257223563
WGS84_E2 = WGS84_F * (2.0 - WGS84_F)

STOP_SPECS = [
    ("raml_station", [5149459855, 316824639], "primary"),
    ("qaed_ibrahim", [1263173062], "primary"),
    ("azarita", [1263172984], "primary"),
    ("mustafa_zayan", [4984424561], "expansion"),
    ("shoban", [1091401101, 6095519914], "expansion"),
    ("el_shatby", [6095433436, 6095433435], "expansion"),
    ("el_gamaa", [6095471258], "expansion"),
]

VERIFIED_TRAM_WAYS = {
    530266075: "bahri_main_trunk_west",
    624199073: "bahri_main_trunk_east",
    28817577: "qibly_main_trunk_west",
    509241424: "qibly_main_trunk_east",
    178125340: "raml_stub_bay_1",
    614224642: "raml_stub_bay_2",
    614224646: "raml_platform_1",
    614224647: "raml_platform_2",
    687668606: "qaed_ibrahim_bahri_loop",
    44639695: "city_tram_approach_1",
    509244232: "city_tram_approach_2",
    1181222683: "city_tram_approach_3",
}

RAML_QAED_TRACK_WAY_IDS = [
    530266075,
    624199073,
    28817577,
    509241424,
    178125340,
    614224642,
    687668606,
    44639695,
    509244232,
    1181222683,
]

REQUIRED_SWITCH_NODE_IDS = [
    5810380947,
    5149459857,
    5810380937,
    1884999056,
    6446573608,
    6446573609,
    6446573597,
]

COASTLINE_WAY_ID = 9557087
LOOP_WAY_ID = 687668606

LANDMARK_WAYS = {
    385725357: "el_qaed_ibrahim_mosque",
    614224641: "mahatet_el_raml_station",
    110658142: "cecil_hotel",
    263558344: "farah_and_salem_little_venice",
    916734844: "cinema_radio",
}

OVERPASS_WAYS = {
    1181247153: "aflatoun_st_overpass",
    1181247152: "al_gamaa_bridge_1",
    1181247150: "al_gamaa_bridge_2",
}


class EnuProjector:
    """Converts WGS84 lat/lon coordinates into local tangent ENU and Godot XZ meters."""

    def __init__(self, lat0_deg: float, lon0_deg: float, h0_m: float = 0.0) -> None:
        self.lat0_deg = lat0_deg
        self.lon0_deg = lon0_deg
        self.lat0 = math.radians(lat0_deg)
        self.lon0 = math.radians(lon0_deg)
        self.sin_lat0 = math.sin(self.lat0)
        self.cos_lat0 = math.cos(self.lat0)
        self.sin_lon0 = math.sin(self.lon0)
        self.cos_lon0 = math.cos(self.lon0)
        self.x0, self.y0, self.z0 = self._to_ecef(lat0_deg, lon0_deg, h0_m)

    @staticmethod
    def _to_ecef(lat_deg: float, lon_deg: float, h_m: float = 0.0) -> tuple[float, float, float]:
        lat = math.radians(lat_deg)
        lon = math.radians(lon_deg)
        sin_lat = math.sin(lat)
        cos_lat = math.cos(lat)
        n = WGS84_A / math.sqrt(1.0 - WGS84_E2 * sin_lat * sin_lat)
        x = (n + h_m) * cos_lat * math.cos(lon)
        y = (n + h_m) * cos_lat * math.sin(lon)
        z = (n * (1.0 - WGS84_E2) + h_m) * sin_lat
        return x, y, z

    def project(self, lat_deg: float, lon_deg: float) -> dict[str, float]:
        x, y, z = self._to_ecef(lat_deg, lon_deg, 0.0)
        dx = x - self.x0
        dy = y - self.y0
        dz = z - self.z0

        east = -self.sin_lon0 * dx + self.cos_lon0 * dy
        north = (
            -self.sin_lat0 * self.cos_lon0 * dx
            - self.sin_lat0 * self.sin_lon0 * dy
            + self.cos_lat0 * dz
        )
        return {
            "east_m": round(east, 4),
            "north_m": round(north, 4),
            "godot_x_m": round(east, 4),
            "godot_y_m": 0.0,
            "godot_z_m": round(-north, 4),
        }


def fetch_overpass_json(query: str, timeout_s: int = 150) -> tuple[dict[str, Any], str, list[dict[str, str]]]:
    """Query Overpass API mirrors in order and return parsed JSON, source URL, and mirror errors."""
    encoded_body = urllib.parse.urlencode({"data": query}).encode("utf-8")
    errors: list[dict[str, str]] = []

    for mirror_url in OVERPASS_MIRRORS:
        print(f"[Overpass] Querying {mirror_url} ...", flush=True)
        request = urllib.request.Request(
            mirror_url,
            data=encoded_body,
            headers={
                "Content-Type": "application/x-www-form-urlencoded; charset=utf-8",
                "User-Agent": "AlexandriaLineMapCompiler/1.0 (CSC317; Python urllib)",
                "Accept": "application/json",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=timeout_s) as response:
                status = getattr(response, "status", 200)
                content_type = response.headers.get("Content-Type", "")
                raw_bytes = response.read()
                raw_text = raw_bytes.decode("utf-8", errors="replace")
                payload = json.loads(raw_text)
        except urllib.error.HTTPError as exc:
            body_preview = exc.read(512).decode("utf-8", errors="replace").strip()
            msg = f"HTTP {exc.code} {exc.reason}: {body_preview}"
            print(f"[Overpass] Mirror failed ({mirror_url}): {msg}", file=sys.stderr, flush=True)
            errors.append({"mirror": mirror_url, "error": msg})
            continue
        except json.JSONDecodeError as exc:
            preview = raw_text[:300].strip().replace("\n", " ")
            msg = f"JSONDecodeError (status={status}, content_type={content_type!r}): {exc}; body={preview!r}"
            print(f"[Overpass] Mirror failed ({mirror_url}): {msg}", file=sys.stderr, flush=True)
            errors.append({"mirror": mirror_url, "error": msg})
            continue
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            msg = f"{type(exc).__name__}: {exc}"
            print(f"[Overpass] Mirror failed ({mirror_url}): {msg}", file=sys.stderr, flush=True)
            errors.append({"mirror": mirror_url, "error": msg})
            continue

        if not isinstance(payload, dict) or "elements" not in payload:
            msg = "Malformed JSON response (missing 'elements' array)"
            print(f"[Overpass] Mirror failed ({mirror_url}): {msg}", file=sys.stderr, flush=True)
            errors.append({"mirror": mirror_url, "error": msg})
            continue

        if "remark" in payload and not payload["elements"]:
            msg = f"Overpass remark with empty elements: {payload['remark']}"
            print(f"[Overpass] Mirror failed ({mirror_url}): {msg}", file=sys.stderr, flush=True)
            errors.append({"mirror": mirror_url, "error": msg})
            continue

        print(
            f"[Overpass] Success from {mirror_url}: status={status}, elements={len(payload['elements'])}",
            flush=True,
        )
        return payload, mirror_url, errors

    raise RuntimeError(f"All Overpass mirrors failed: {json.dumps(errors)}")


def index_elements(
    data: dict[str, Any],
) -> tuple[dict[int, dict[str, Any]], dict[int, dict[str, Any]], dict[int, dict[str, Any]]]:
    """Index Overpass elements by type and OSM ID."""
    nodes: dict[int, dict[str, Any]] = {}
    ways: dict[int, dict[str, Any]] = {}
    relations: dict[int, dict[str, Any]] = {}
    for elem in data.get("elements", []):
        etype = elem.get("type")
        eid = elem.get("id")
        if etype == "node" and isinstance(eid, int):
            nodes[eid] = elem
        elif etype == "way" and isinstance(eid, int):
            ways[eid] = elem
        elif etype == "relation" and isinstance(eid, int):
            relations[eid] = elem
    return nodes, ways, relations


def summarize_way_presence(
    way_ids: dict[int, str],
    ways: dict[int, dict[str, Any]],
    nodes: dict[int, dict[str, Any]],
) -> dict[str, Any]:
    """Check presence, node counts, resolved node counts, and key tags for expected ways."""
    result: dict[str, Any] = {}
    for wid, label in way_ids.items():
        way = ways.get(wid)
        if way is None:
            result[str(wid)] = {"label": label, "present": False, "node_count": 0}
            continue
        wnodes = way.get("nodes", [])
        resolved = sum(1 for nid in wnodes if nid in nodes)
        result[str(wid)] = {
            "label": label,
            "present": True,
            "node_count": len(wnodes),
            "resolved_node_count": resolved,
            "closed": bool(len(wnodes) >= 3 and wnodes[0] == wnodes[-1]),
            "tags": way.get("tags", {}),
        }
    return result


def compute_polyline_metrics(
    node_ids: list[int],
    nodes: dict[int, dict[str, Any]],
    projector: EnuProjector,
) -> dict[str, Any]:
    """Compute ENU length and minimum circumradius of curvature along a way."""
    pts: list[tuple[int, float, float]] = []
    for nid in node_ids:
        node = nodes.get(nid)
        if node is None:
            continue
        enu = projector.project(node["lat"], node["lon"])
        pts.append((nid, enu["east_m"], enu["north_m"]))

    total_length = 0.0
    segment_lengths: list[float] = []
    for i in range(len(pts) - 1):
        dx = pts[i + 1][1] - pts[i][1]
        dz = pts[i + 1][2] - pts[i][2]
        seg_len = math.hypot(dx, dz)
        segment_lengths.append(seg_len)
        total_length += seg_len

    is_closed = len(node_ids) >= 3 and node_ids[0] == node_ids[-1]
    # Remove duplicate closing vertex when sliding 3-point window across closed loop.
    ring_pts = pts[:-1] if (is_closed and len(pts) >= 4 and pts[0][0] == pts[-1][0]) else pts

    radii: list[dict[str, Any]] = []
    n = len(ring_pts)
    triplet_indices = (
        [(i, (i + 1) % n, (i + 2) % n) for i in range(n)]
        if is_closed and n >= 3
        else [(i, i + 1, i + 2) for i in range(max(0, n - 2))]
    )

    for i0, i1, i2 in triplet_indices:
        id0, x0, y0 = ring_pts[i0]
        id1, x1, y1 = ring_pts[i1]
        id2, x2, y2 = ring_pts[i2]
        a = math.hypot(x1 - x0, y1 - y0)
        b = math.hypot(x2 - x1, y2 - y1)
        c = math.hypot(x2 - x0, y2 - y0)
        cross = abs((x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0))
        area = 0.5 * cross
        if a < 1e-4 or b < 1e-4 or c < 1e-4 or area < 1e-6:
            continue
        radius = (a * b * c) / (4.0 * area)
        radii.append(
            {
                "center_node_id": id1,
                "triplet_node_ids": [id0, id1, id2],
                "radius_m": round(radius, 3),
                "chord_ab_m": round(a, 3),
                "chord_bc_m": round(b, 3),
            }
        )

    min_radius_entry = min(radii, key=lambda item: item["radius_m"]) if radii else None
    return {
        "node_count": len(node_ids),
        "resolved_points": len(pts),
        "closed": is_closed,
        "length_m": round(total_length, 3),
        "min_segment_m": round(min(segment_lengths), 3) if segment_lengths else 0.0,
        "max_segment_m": round(max(segment_lengths), 3) if segment_lengths else 0.0,
        "min_radius_of_curvature_m": min_radius_entry["radius_m"] if min_radius_entry else None,
        "min_radius_detail": min_radius_entry,
        "curved_sample_count": len(radii),
    }


def analyze_track_topology(
    track_way_ids: list[int],
    ways: dict[int, dict[str, Any]],
    nodes: dict[int, dict[str, Any]],
    projector: EnuProjector,
) -> dict[str, Any]:
    """Build undirected segment graph across Raml + Qaed Ibrahim track ways and inspect node degrees."""
    incident_edges: dict[int, list[tuple[int, int]]] = defaultdict(list)
    unique_edges: set[tuple[int, int]] = set()
    node_to_ways: dict[int, set[int]] = defaultdict(set)

    missing_ways: list[int] = []
    for wid in track_way_ids:
        way = ways.get(wid)
        if way is None:
            missing_ways.append(wid)
            continue
        wnodes = way.get("nodes", [])
        for nid in wnodes:
            node_to_ways[nid].add(wid)
        for i in range(len(wnodes) - 1):
            u, v = wnodes[i], wnodes[i + 1]
            if u == v:
                continue
            edge_key = (min(u, v), max(u, v))
            unique_edges.add(edge_key)
            incident_edges[u].append((v, wid))
            incident_edges[v].append((u, wid))

    unique_adj: dict[int, set[int]] = defaultdict(set)
    for u, v in unique_edges:
        unique_adj[u].add(v)
        unique_adj[v].add(u)

    switch_results: dict[str, Any] = {}
    all_required_ok = True
    for nid in REQUIRED_SWITCH_NODE_IDS:
        node = nodes.get(nid)
        deg_unique = len(unique_adj.get(nid, set()))
        deg_multi = len(incident_edges.get(nid, []))
        present = node is not None
        ok = present and deg_unique >= 3
        if not ok:
            all_required_ok = False
        enu = projector.project(node["lat"], node["lon"]) if node is not None else None
        switch_results[str(nid)] = {
            "present": present,
            "degree_unique_edges": deg_unique,
            "degree_incident_segments": deg_multi,
            "degree_ge_3": deg_unique >= 3,
            "way_ids": sorted(node_to_ways.get(nid, set())),
            "neighbor_node_ids": sorted(unique_adj.get(nid, set())),
            "lat": node["lat"] if node is not None else None,
            "lon": node["lon"] if node is not None else None,
            "enu": enu,
        }

    all_degree_ge_3 = []
    for nid, neighbors in sorted(unique_adj.items()):
        if len(neighbors) >= 3:
            node = nodes.get(nid)
            all_degree_ge_3.append(
                {
                    "node_id": nid,
                    "degree": len(neighbors),
                    "required_switch": nid in REQUIRED_SWITCH_NODE_IDS,
                    "way_ids": sorted(node_to_ways.get(nid, set())),
                    "enu": projector.project(node["lat"], node["lon"]) if node is not None else None,
                }
            )

    return {
        "analyzed_track_way_ids": track_way_ids,
        "missing_track_way_ids": missing_ways,
        "unique_track_nodes": len(unique_adj),
        "unique_track_edges": len(unique_edges),
        "all_7_switches_verified": all_required_ok and not missing_ways,
        "required_switches": switch_results,
        "all_degree_ge_3_nodes": all_degree_ge_3,
    }


def build_stops_summary(
    nodes: dict[int, dict[str, Any]],
    projector: EnuProjector,
) -> dict[str, Any]:
    """Project all primary, expansion, and discovered tram_stop/public_transport nodes."""
    configured: dict[str, Any] = {}
    configured_ids: set[int] = set()

    for stop_id, node_ids, tier in STOP_SPECS:
        entries = []
        for nid in node_ids:
            configured_ids.add(nid)
            node = nodes.get(nid)
            if node is None:
                entries.append({"node_id": nid, "present": False})
                continue
            entries.append(
                {
                    "node_id": nid,
                    "present": True,
                    "lat": node["lat"],
                    "lon": node["lon"],
                    "enu": projector.project(node["lat"], node["lon"]),
                    "tags": node.get("tags", {}),
                }
            )
        configured[stop_id] = {"tier": tier, "nodes": entries}

    bbox_tram_stops = []
    for nid, node in sorted(nodes.items()):
        tags = node.get("tags", {})
        if tags.get("railway") == "tram_stop" or "public_transport" in tags:
            bbox_tram_stops.append(
                {
                    "node_id": nid,
                    "configured": nid in configured_ids,
                    "name": tags.get("name"),
                    "name_en": tags.get("name:en"),
                    "railway": tags.get("railway"),
                    "public_transport": tags.get("public_transport"),
                    "lat": node["lat"],
                    "lon": node["lon"],
                    "enu": projector.project(node["lat"], node["lon"]),
                }
            )

    return {
        "configured_stops": configured,
        "all_bbox_stop_and_pt_nodes": bbox_tram_stops,
    }


def build_topology_summary(
    raw_data: dict[str, Any],
    source_mirror: str,
) -> dict[str, Any]:
    """Compute full topology and feature counts summary from Overpass JSON."""
    nodes, ways, relations = index_elements(raw_data)

    origin_node = nodes.get(ORIGIN_NODE_ID)
    if origin_node is None:
        raise RuntimeError(f"Origin node {ORIGIN_NODE_ID} missing from Overpass response")

    lat0 = float(origin_node["lat"])
    lon0 = float(origin_node["lon"])
    projector = EnuProjector(lat0, lon0)

    # Ways and counts by category.
    building_ways = [w for w in ways.values() if "building" in w.get("tags", {})]
    highway_ways = [w for w in ways.values() if "highway" in w.get("tags", {})]
    amenity_ways = [w for w in ways.values() if "amenity" in w.get("tags", {})]
    leisure_ways = [w for w in ways.values() if "leisure" in w.get("tags", {})]
    place_ways = [w for w in ways.values() if "place" in w.get("tags", {})]
    coastline_ways = [w for w in ways.values() if w.get("tags", {}).get("natural") == "coastline"]
    tree_nodes = [n for n in nodes.values() if n.get("tags", {}).get("natural") == "tree"]
    tree_row_ways = [w for w in ways.values() if w.get("tags", {}).get("natural") == "tree_row"]
    tram_or_disused_ways = [
        w for w in ways.values() if w.get("tags", {}).get("railway") in {"tram", "disused"}
    ]
    tram_relations = [
        r for r in relations.values() if r.get("tags", {}).get("route") == "tram"
    ]

    coastline_node_ids_unique = {
        nid for w in coastline_ways for nid in w.get("nodes", [])
    }
    coastline_9557087 = ways.get(COASTLINE_WAY_ID)
    coastline_metrics = (
        compute_polyline_metrics(coastline_9557087.get("nodes", []), nodes, projector)
        if coastline_9557087 is not None
        else None
    )

    loop_way = ways.get(LOOP_WAY_ID)
    loop_metrics = (
        compute_polyline_metrics(loop_way.get("nodes", []), nodes, projector)
        if loop_way is not None
        else None
    )

    track_topology = analyze_track_topology(RAML_QAED_TRACK_WAY_IDS, ways, nodes, projector)

    verified_tram_ways = summarize_way_presence(VERIFIED_TRAM_WAYS, ways, nodes)
    landmarks = summarize_way_presence(LANDMARK_WAYS, ways, nodes)
    overpasses = summarize_way_presence(OVERPASS_WAYS, ways, nodes)

    all_tram_ways_missing = [
        wid for wid, info in verified_tram_ways.items() if not info["present"]
    ]
    all_landmarks_present = all(info["present"] for info in landmarks.values())
    all_overpasses_present = all(info["present"] for info in overpasses.values())

    return {
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "source_mirror": source_mirror,
        "bbox": BBOX,
        "origin": {
            "node_id": ORIGIN_NODE_ID,
            "lat": lat0,
            "lon": lon0,
            "expected_lat": EXPECTED_ORIGIN_LAT,
            "expected_lon": EXPECTED_ORIGIN_LON,
            "lat_delta_deg": round(lat0 - EXPECTED_ORIGIN_LAT, 9),
            "lon_delta_deg": round(lon0 - EXPECTED_ORIGIN_LON, 9),
            "tags": origin_node.get("tags", {}),
        },
        "element_counts": {
            "total_elements": len(raw_data.get("elements", [])),
            "nodes": len(nodes),
            "ways": len(ways),
            "relations": len(relations),
            "tram_or_disused_ways": len(tram_or_disused_ways),
            "tram_route_relations": len(tram_relations),
            "buildings": len(building_ways),
            "highways": len(highway_ways),
            "amenities": len(amenity_ways),
            "leisure": len(leisure_ways),
            "place": len(place_ways),
            "tree_nodes": len(tree_nodes),
            "tree_row_ways": len(tree_row_ways),
            "coastline_ways": len(coastline_ways),
            "coastline_way_9557087_nodes": (
                len(coastline_9557087.get("nodes", [])) if coastline_9557087 is not None else 0
            ),
            "coastline_unique_nodes": len(coastline_node_ids_unique),
        },
        "verification": {
            "all_verified_tram_ways_present": len(all_tram_ways_missing) == 0,
            "missing_verified_tram_ways": all_tram_ways_missing,
            "coastline_9557087_present": coastline_9557087 is not None,
            "all_landmarks_present": all_landmarks_present,
            "all_overpasses_present": all_overpasses_present,
            "all_7_switches_degree_ge_3": track_topology["all_7_switches_verified"],
        },
        "stops": build_stops_summary(nodes, projector),
        "verified_tram_ways": verified_tram_ways,
        "coastline_9557087": {
            "present": coastline_9557087 is not None,
            "tags": coastline_9557087.get("tags", {}) if coastline_9557087 is not None else {},
            "metrics": coastline_metrics,
        },
        "landmarks": landmarks,
        "overpasses": overpasses,
        "track_topology": track_topology,
        "qaed_ibrahim_loop_687668606": loop_metrics,
        "tram_route_relations": [
            {
                "id": rel["id"],
                "tags": rel.get("tags", {}),
                "member_count": len(rel.get("members", [])),
            }
            for rel in sorted(tram_relations, key=lambda r: r["id"])
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch Overpass OSM data and verify Alexandria Line topology.")
    parser.add_argument(
        "--from-cache",
        action="store_true",
        help="Read existing alexandria_corridor.overpass.json instead of querying live Overpass API.",
    )
    args = parser.parse_args()

    RAW_DIR.mkdir(parents=True, exist_ok=True)

    if args.from_cache:
        if not OVERPASS_OUTPUT_PATH.exists():
            print(f"Cache file not found: {OVERPASS_OUTPUT_PATH}", file=sys.stderr)
            return 1
        raw_data = json.loads(OVERPASS_OUTPUT_PATH.read_text(encoding="utf-8"))
        source_mirror = "cache"
    else:
        try:
            raw_data, source_mirror, _ = fetch_overpass_json(OVERPASS_QUERY)
        except RuntimeError as exc:
            print(f"[ERROR] {exc}", file=sys.stderr)
            return 1

        OVERPASS_OUTPUT_PATH.write_text(
            json.dumps(raw_data, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )
        print(f"[Saved] {OVERPASS_OUTPUT_PATH}", flush=True)

    summary = build_topology_summary(raw_data, source_mirror)
    TOPOLOGY_OUTPUT_PATH.write_text(
        json.dumps(summary, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    print(f"[Saved] {TOPOLOGY_OUTPUT_PATH}", flush=True)
    print(json.dumps(summary["verification"], indent=2), flush=True)
    print(json.dumps(summary["element_counts"], indent=2), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
