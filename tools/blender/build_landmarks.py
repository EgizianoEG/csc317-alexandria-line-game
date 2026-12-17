"""
Builds and exports the 4 high-detail hero .glb assets for the Alexandria Raml Line game
using Blender 5.3 headless Python:
  1. assets/models/world/hero_glb/el_qaed_ibrahim_mosque.glb
  2. assets/models/world/hero_glb/raml_station_terminal.glb
  3. assets/models/world/hero_glb/azarita_station_shelter.glb
  4. assets/models/world/hero_glb/blue_raml_tram.glb

Coordinate convention:
  All geometry helpers accept Godot local coordinates (+X right, +Y up, +Z forward/south)
  and convert them rigidly to Blender Z-up (+X right, +Y back, +Z up) via:
      (gx, gy, gz) -> (gx, -gz, gy)
  so that `bpy.ops.export_scene.gltf(..., export_yup=True)` produces exact Godot-space
  bounds, origins, and orientations.

Run with:
  & 'H:\\Blender Foundation\\Blender 5.3\\blender.exe' --background --python tools/blender/build_landmarks.py
"""

from __future__ import annotations

import json
import math
import os
import struct
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parents[2]
OUTPUT_DIR = REPO_ROOT / "assets" / "models" / "world" / "hero_glb"


# ---------------------------------------------------------------------------
# Color & Material Helpers (Blender 5.3 Principled BSDF)
# ---------------------------------------------------------------------------

def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(hex_str: str, alpha: float = 1.0) -> Tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def make_material(
    name: str,
    hex_color: str,
    roughness: float = 0.78,
    metallic: float = 0.0,
    emission_hex: Optional[str] = None,
    emission_strength: float = 0.0,
    ior: float = 1.45,
) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        nt.nodes.clear()
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bsdf.inputs["Base Color"].default_value = hex_rgba(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "IOR" in bsdf.inputs:
        bsdf.inputs["IOR"].default_value = ior
    if emission_hex is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_rgba(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    else:
        bsdf.inputs["Emission Color"].default_value = (0.0, 0.0, 0.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 0.0
    return mat


# ---------------------------------------------------------------------------
# Coordinate Conversion & BMesh Primitive Builders (Godot -> Blender)
# ---------------------------------------------------------------------------

def g2b(gx: float, gy: float, gz: float) -> Vector:
    """Rigidly maps Godot (+X right, +Y up, +Z forward) to Blender (+X, -Z, +Y)."""
    return Vector((gx, -gz, gy))


def g2b_vec(v: Sequence[float]) -> Vector:
    return Vector((v[0], -v[2], v[1]))


class PartBuilder:
    """Collects multi-material bmesh geometry in Godot local coordinates for one object."""

    def __init__(self, name: str, materials: List[bpy.types.Material]) -> None:
        self.name = name
        self.materials = materials
        self.mat_index: Dict[str, int] = {m.name: i for i, m in enumerate(materials)}
        self.bm = bmesh.new()
        self.uv_layer = self.bm.loops.layers.uv.verify()

    def slot(self, mat_name: str) -> int:
        return self.mat_index[mat_name]

    def _assign_faces(
        self,
        faces: Iterable[bmesh.types.BMFace],
        mat_name: str,
        smooth: bool = False,
        uv_scale: float = 0.25,
        planar_uv: bool = False,
    ) -> None:
        idx = self.slot(mat_name)
        for f in faces:
            f.material_index = idx
            f.smooth = smooth
            if planar_uv:
                continue
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for loop in f.loops:
                co = loop.vert.co
                if az >= ax and az >= ay:
                    loop[self.uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
                elif ax >= ay and ax >= az:
                    loop[self.uv_layer].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    loop[self.uv_layer].uv = (co.x * uv_scale, co.z * uv_scale)

    def add_box(
        self,
        center: Sequence[float],
        size: Sequence[float],
        mat_name: str,
        yaw: float = 0.0,
        pitch: float = 0.0,
        roll: float = 0.0,
        smooth: bool = False,
        uv_scale: float = 0.25,
    ) -> List[bmesh.types.BMFace]:
        sx, sy, sz = size[0], size[1], size[2]
        # In Blender, Godot (X, Y_up, Z_fwd) -> (X, Z_fwd, Y_up)
        scale_mat = Matrix.Diagonal((sx, sz, sy, 1.0))
        # Godot Euler: yaw around +Y_up (Blender +Z), pitch around +X, roll around +Z_fwd (Blender -Y)
        rot_mat = Euler((pitch, -roll, yaw), "YXZ").to_matrix().to_4x4()
        loc_mat = Matrix.Translation(g2b(center[0], center[1], center[2]))
        xform = loc_mat @ rot_mat @ scale_mat
        ret = bmesh.ops.create_cube(self.bm, size=1.0, matrix=xform)
        verts = ret["verts"]
        faces = list({f for v in verts for f in v.link_faces})
        self._assign_faces(faces, mat_name, smooth=smooth, uv_scale=uv_scale)
        return faces

    def add_cylinder(
        self,
        p0: Sequence[float],
        p1: Sequence[float],
        r0: float,
        r1: float,
        segments: int,
        mat_name: str,
        smooth: bool = True,
        cap_ends: bool = True,
        uv_scale: float = 0.25,
    ) -> List[bmesh.types.BMFace]:
        a = g2b(p0[0], p0[1], p0[2])
        b = g2b(p1[0], p1[1], p1[2])
        axis = b - a
        length = axis.length
        if length < 1e-6:
            return []
        mid = (a + b) * 0.5
        rot = Vector((0.0, 0.0, 1.0)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
        xform = Matrix.Translation(mid) @ rot
        ret = bmesh.ops.create_cone(
            self.bm,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segments,
            radius1=r0,
            radius2=r1,
            depth=length,
            matrix=xform,
        )
        verts = ret["verts"]
        faces = list({f for v in verts for f in v.link_faces})
        self._assign_faces(faces, mat_name, smooth=smooth, uv_scale=uv_scale)
        return faces

    def add_lathe(
        self,
        center: Sequence[float],
        profile_ry: Sequence[Tuple[float, float]],
        segments: int,
        mat_name: str,
        smooth: bool = True,
        cap_bottom: bool = True,
        cap_top: bool = True,
        rib_amp: float = 0.0,
        rib_count: int = 0,
        uv_scale: float = 0.25,
    ) -> None:
        """Revolves a (radius, godot_y) profile around the vertical Y axis at `center`."""
        cx, cy, cz = center[0], center[1], center[2]
        rings: List[List[bmesh.types.BMVert]] = []
        for r_base, py in profile_ry:
            ring: List[bmesh.types.BMVert] = []
            for s in range(segments):
                ang = (2.0 * math.pi * s) / segments
                r = r_base
                if rib_amp > 0.0 and rib_count > 0:
                    r += rib_amp * max(0.0, math.cos(ang * rib_count))
                gx = cx + r * math.cos(ang)
                gz = cz + r * math.sin(ang)
                gy = cy + py
                ring.append(self.bm.verts.new(g2b(gx, gy, gz)))
            rings.append(ring)

        created_faces: List[bmesh.types.BMFace] = []
        for i in range(len(rings) - 1):
            r0 = rings[i]
            r1 = rings[i + 1]
            for s in range(segments):
                sn = (s + 1) % segments
                v00, v01 = r0[s], r0[sn]
                v11, v10 = r1[sn], r1[s]
                try:
                    # Outward winding in Blender Z-up for CCW angle in Godot XZ -> CW in Blender XY
                    f = self.bm.faces.new((v00, v10, v11, v01))
                    created_faces.append(f)
                except ValueError:
                    pass

        if cap_bottom and rings[0]:
            try:
                created_faces.append(self.bm.faces.new(rings[0]))
            except ValueError:
                pass
        if cap_top and rings[-1]:
            try:
                created_faces.append(self.bm.faces.new(list(reversed(rings[-1]))))
            except ValueError:
                pass

        self._assign_faces(created_faces, mat_name, smooth=smooth, uv_scale=uv_scale)

    def add_extruded_polygon_y(
        self,
        pts_xz: Sequence[Tuple[float, float]],
        y0: float,
        y1: float,
        mat_name: str,
        smooth: bool = False,
        uv_scale: float = 0.25,
    ) -> None:
        """Extrudes a 2D XZ polygon vertically from Godot y0 to y1."""
        if len(pts_xz) < 3:
            return
        bot = [self.bm.verts.new(g2b(x, y0, z)) for (x, z) in pts_xz]
        top = [self.bm.verts.new(g2b(x, y1, z)) for (x, z) in pts_xz]
        faces: List[bmesh.types.BMFace] = []
        n = len(pts_xz)
        for i in range(n):
            j = (i + 1) % n
            try:
                faces.append(self.bm.faces.new((bot[i], bot[j], top[j], top[i])))
            except ValueError:
                pass
        cap_faces: List[bmesh.types.BMFace] = []
        try:
            f_bot = self.bm.faces.new(list(reversed(bot)))
            faces.append(f_bot)
            cap_faces.append(f_bot)
        except ValueError:
            pass
        try:
            f_top = self.bm.faces.new(top)
            faces.append(f_top)
            cap_faces.append(f_top)
        except ValueError:
            pass
        if len(pts_xz) > 4 and cap_faces:
            res = bmesh.ops.triangulate(self.bm, faces=cap_faces)
            tri_faces = res.get("faces", [])
            faces = list(dict.fromkeys([f for f in faces if f.is_valid] + [f for f in tri_faces if f.is_valid]))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        self._assign_faces(faces, mat_name, smooth=smooth, uv_scale=uv_scale)

    def add_extruded_profile_z(
        self,
        pts_xy: Sequence[Tuple[float, float]],
        z0: float,
        z1: float,
        center: Sequence[float],
        yaw: float,
        mat_name: str,
        smooth: bool = False,
        uv_scale: float = 0.25,
    ) -> None:
        """Extrudes a 2D (local_x, local_y) profile along local Z from z0 to z1, rotated by yaw at center."""
        if len(pts_xy) < 3:
            return
        rot = Euler((0.0, 0.0, yaw), "YXZ").to_matrix()
        orig = g2b(center[0], center[1], center[2])

        def xform_pt(lx: float, ly: float, lz: float) -> Vector:
            return orig + rot @ g2b(lx, ly, lz)

        v_back = [self.bm.verts.new(xform_pt(x, y, z0)) for (x, y) in pts_xy]
        v_front = [self.bm.verts.new(xform_pt(x, y, z1)) for (x, y) in pts_xy]
        faces: List[bmesh.types.BMFace] = []
        n = len(pts_xy)
        for i in range(n):
            j = (i + 1) % n
            try:
                faces.append(self.bm.faces.new((v_back[i], v_back[j], v_front[j], v_front[i])))
            except ValueError:
                pass
        try:
            faces.append(self.bm.faces.new(list(reversed(v_back))))
        except ValueError:
            pass
        try:
            faces.append(self.bm.faces.new(v_front))
        except ValueError:
            pass
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        self._assign_faces(faces, mat_name, smooth=smooth, uv_scale=uv_scale)

    def add_arch_frame(
        self,
        center: Sequence[float],
        yaw: float,
        inner_w: float,
        outer_w: float,
        spring_y: float,
        arch_h: float,
        depth: float,
        segments: int,
        mat_name: str,
        ablaq_mat_name: Optional[str] = None,
        pointed: bool = True,
        smooth: bool = True,
    ) -> None:
        """Builds an arch ring (voussoirs) from spring_y up to spring_y + arch_h, plus side jambs."""
        r_in = inner_w * 0.5
        r_out = outer_w * 0.5
        rot = Euler((0.0, 0.0, yaw), "YXZ").to_matrix()
        orig = g2b(center[0], center[1], center[2])
        half_d = depth * 0.5

        def pt(lx: float, ly: float, lz: float) -> Vector:
            return orig + rot @ g2b(lx, ly, lz)

        def arch_xy(t: float, r: float, h: float) -> Tuple[float, float]:
            # t in [0, 1] from left spring (-r) to right spring (+r)
            ang = math.pi * (1.0 - t)
            if pointed:
                # Two-centered Mamluk pointed arch
                if t <= 0.5:
                    u = t * 2.0
                    a = math.acos(1.0 - u * 0.68)
                    x = -r * (1.0 - math.sin(a) / math.sin(math.acos(0.32)))
                    y = h * math.sin(u * math.pi * 0.5)
                    # Smooth pointed profile
                    x = -r * (1.0 - u) ** 1.15
                    y = h * math.sin(u * math.pi * 0.5) ** 0.85
                    return (x, y)
                else:
                    u = (1.0 - t) * 2.0
                    x = r * (1.0 - u) ** 1.15
                    y = h * math.sin(u * math.pi * 0.5) ** 0.85
                    return (x, y)
            return (r * math.cos(ang), h * math.sin(ang))

        outer_h = arch_h + (r_out - r_in)
        for i in range(segments):
            t0 = i / segments
            t1 = (i + 1) / segments
            ix0, iy0 = arch_xy(t0, r_in, arch_h)
            ix1, iy1 = arch_xy(t1, r_in, arch_h)
            ox0, oy0 = arch_xy(t0, r_out, outer_h)
            ox1, oy1 = arch_xy(t1, r_out, outer_h)

            pts_b = [
                pt(ix0, spring_y + iy0, -half_d),
                pt(ox0, spring_y + oy0, -half_d),
                pt(ox1, spring_y + oy1, -half_d),
                pt(ix1, spring_y + iy1, -half_d),
            ]
            pts_f = [
                pt(ix0, spring_y + iy0, half_d),
                pt(ox0, spring_y + oy0, half_d),
                pt(ox1, spring_y + oy1, half_d),
                pt(ix1, spring_y + iy1, half_d),
            ]
            vb = [self.bm.verts.new(p) for p in pts_b]
            vf = [self.bm.verts.new(p) for p in pts_f]
            seg_faces: List[bmesh.types.BMFace] = []
            for k in range(4):
                kn = (k + 1) % 4
                try:
                    seg_faces.append(self.bm.faces.new((vb[k], vb[kn], vf[kn], vf[k])))
                except ValueError:
                    pass
            try:
                seg_faces.append(self.bm.faces.new(list(reversed(vb))))
                seg_faces.append(self.bm.faces.new(vf))
            except ValueError:
                pass
            bmesh.ops.recalc_face_normals(self.bm, faces=seg_faces)
            m = ablaq_mat_name if (ablaq_mat_name and i % 2 == 1) else mat_name
            self._assign_faces(seg_faces, m, smooth=smooth, uv_scale=0.35)

    def add_planar_quad(
        self,
        center: Sequence[float],
        width: float,
        height: float,
        yaw: float,
        mat_name: str,
        uv_flip_v: bool = True,
    ) -> None:
        rot = Euler((0.0, 0.0, yaw), "YXZ").to_matrix()
        orig = g2b(center[0], center[1], center[2])
        hw, hh = width * 0.5, height * 0.5
        coords = [(-hw, -hh, 0.0), (hw, -hh, 0.0), (hw, hh, 0.0), (-hw, hh, 0.0)]
        uvs = [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)] if uv_flip_v else [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
        verts = [self.bm.verts.new(orig + rot @ g2b(x, y, z)) for (x, y, z) in coords]
        try:
            f = self.bm.faces.new(verts)
            f.material_index = self.slot(mat_name)
            f.smooth = False
            for loop, uv in zip(f.loops, uvs):
                loop[self.uv_layer].uv = uv
        except ValueError:
            pass

    def add_crescent_finial(
        self,
        center: Sequence[float],
        radius: float,
        thickness: float,
        mat_name: str,
    ) -> None:
        """Creates a sculpted 3D crescent moon finial facing +Z/-Z."""
        cx, cy, cz = center[0], center[1], center[2]
        segs = 18
        outer_r = radius
        inner_r = radius * 0.76
        inner_dy = radius * 0.26
        pts_back: List[bmesh.types.BMVert] = []
        pts_front: List[bmesh.types.BMVert] = []
        # Trace outer arc from top-left (-150 deg) around bottom to top-right (-30 deg),
        # wait: opening upwards! Angle from +X: -140..+320? Let's trace 225 deg -> -45 deg (270 deg arc)
        ang_start = math.radians(135.0)
        ang_end = math.radians(405.0)
        outer_pts: List[Tuple[float, float]] = []
        for i in range(segs + 1):
            a = ang_start + (ang_end - ang_start) * (i / segs)
            outer_pts.append((outer_r * math.cos(a), outer_r * math.sin(a)))
        inner_pts: List[Tuple[float, float]] = []
        for i in range(segs, -1, -1):
            a = ang_start + (ang_end - ang_start) * (i / segs)
            # Blend tips smoothly
            t = i / segs
            tip_blend = math.sin(t * math.pi)
            r = outer_r * (1.0 - tip_blend) + inner_r * tip_blend
            dy = inner_dy * tip_blend
            inner_pts.append((r * math.cos(a), r * math.sin(a) + dy))
        ring_xy = outer_pts + inner_pts[1:-1]
        self.add_extruded_profile_z(
            ring_xy,
            -thickness * 0.5,
            thickness * 0.5,
            (cx, cy, cz),
            0.0,
            mat_name,
            smooth=True,
        )

    def build_object(
        self,
        collection: bpy.types.Collection,
        bevel_width: float = 0.0,
        bevel_segments: int = 2,
        auto_smooth_deg: float = 38.0,
        weighted_normals: bool = True,
    ) -> bpy.types.Object:
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.materials:
            mesh.materials.append(mat)

        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)

        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(
            angle=math.radians(auto_smooth_deg),
            keep_sharp_edges=True,
        )

        if bevel_width > 0.0:
            bev = obj.modifiers.new(name="Bevel", type="BEVEL")
            bev.width = bevel_width
            bev.segments = bevel_segments
            bev.limit_method = "ANGLE"
            bev.angle_limit = math.radians(35.0)
            bev.use_clamp_overlap = True
            bev.harden_normals = False

        if weighted_normals:
            wn = obj.modifiers.new(name="WeightedNormal", type="WEIGHTED_NORMAL")
            wn.keep_sharp = True
            wn.mode = "FACE_AREA_WITH_ANGLE"

        return obj


def reset_scene() -> bpy.types.Collection:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    return scene.collection


def export_glb(filepath: Path) -> Tuple[int, Tuple[float, float, float], Tuple[float, float, float]]:
    filepath.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_extras=False,
    )
    return inspect_glb_metrics(filepath)


def inspect_glb_metrics(filepath: Path) -> Tuple[int, Tuple[float, float, float], Tuple[float, float, float]]:
    """Reads the exported GLB binary directly to report exact triangle count and world Y-up bounds."""
    raw = filepath.read_bytes()
    jlen = struct.unpack("<I", raw[12:16])[0]
    gltf = json.loads(raw[20 : 20 + jlen].decode("utf-8"))

    total_tris = 0
    gmin = [float("inf"), float("inf"), float("inf")]
    gmax = [float("-inf"), float("-inf"), float("-inf")]

    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])

    def visit_node(node_idx: int, parent_t: Tuple[float, float, float]) -> None:
        nonlocal total_tris
        node = nodes[node_idx]
        tr = node.get("translation", [0.0, 0.0, 0.0])
        t = (parent_t[0] + tr[0], parent_t[1] + tr[1], parent_t[2] + tr[2])
        if "mesh" in node:
            m = meshes[node["mesh"]]
            for prim in m.get("primitives", []):
                if "indices" in prim:
                    idx_acc = accessors[prim["indices"]]
                    total_tris += idx_acc["count"] // 3
                else:
                    pos_acc = accessors[prim["attributes"]["POSITION"]]
                    total_tris += pos_acc["count"] // 3
                pos_acc = accessors[prim["attributes"]["POSITION"]]
                pmin = pos_acc.get("min")
                pmax = pos_acc.get("max")
                if pmin and pmax:
                    for k in range(3):
                        gmin[k] = min(gmin[k], pmin[k] + t[k])
                        gmax[k] = max(gmax[k], pmax[k] + t[k])
        for child_idx in node.get("children", []):
            visit_node(child_idx, t)

    scene_idx = gltf.get("scene", 0)
    root_nodes = gltf.get("scenes", [{}])[scene_idx].get("nodes", [])
    for rn in root_nodes:
        visit_node(rn, (0.0, 0.0, 0.0))

    return total_tris, tuple(gmin), tuple(gmax)  # type: ignore[return-value]


# ---------------------------------------------------------------------------
# 1. El Qaed Ibrahim Mosque (el_qaed_ibrahim_mosque.glb)
#    Photo-matched to qaed_ibrahim_station_aerial_footage.jpg
# ---------------------------------------------------------------------------

def build_el_qaed_ibrahim_mosque() -> Path:
    col = reset_scene()

    # Monochrome carved warm beige/buff sandstone limestone palette (NO stark white, NO orange/red ablaq stripes)
    m_stone = make_material("MosqueAshlarSandstone", "#CFC0A6", roughness=0.82)
    m_carved = make_material("MosqueCarvedSandstone", "#BFA98B", roughness=0.82)
    m_recess = make_material("MosqueRecessedMolding", "#A89172", roughness=0.84)
    m_dome_tile = make_material("MosqueTerracottaDomeTile", "#9C5E44", roughness=0.78)
    m_verdigris = make_material("MosqueVerdigrisBronze", "#3D6B59", roughness=0.46, metallic=0.52)
    m_wood = make_material("MosqueDarkTimber", "#362A22", roughness=0.72)
    m_glass = make_material("MosqueLancetGlassDark", "#1E252A", roughness=0.14, metallic=0.10)
    m_win_glow = make_material(
        "MosqueInteriorWarmGlow",
        "#D4A362",
        roughness=0.35,
        emission_hex="#E5A955",
        emission_strength=0.70,
    )
    m_clock_face = make_material(
        "MosqueMinaretClockFace",
        "#DCE3E8",
        roughness=0.32,
        emission_hex="#E8EEF2",
        emission_strength=0.55,
    )

    mats = [
        m_stone,
        m_carved,
        m_recess,
        m_dome_tile,
        m_verdigris,
        m_wood,
        m_glass,
        m_win_glow,
        m_clock_face,
    ]

    # --- A. Prayer Hall Carved Buff Sandstone Masonry, Portals & Parapet ---
    pb = PartBuilder("ElQaedIbrahimPrayerHall", mats)

    # Stepped sandstone terrace plinth (26 x 0.55 x 26)
    pb.add_box((0.0, 0.25, 0.0), (26.0, 0.50, 26.0), m_carved.name)
    pb.add_box((0.0, 0.54, 0.0), (24.8, 0.16, 24.8), m_recess.name)

    # Main prayer hall ashlar sandstone core (23.8 x 16.20 x 23.8, y=0.55..16.75)
    pb.add_box((0.0, 8.65, 0.0), (23.8, 16.20, 23.8), m_stone.name)

    # Corner carved sandstone pilasters with vertical recessed flutes
    for sx in (-11.75, 11.75):
        for sz in (-11.75, 11.75):
            pb.add_box((sx, 8.65, sz), (1.15, 16.20, 1.15), m_carved.name)
            pb.add_box((sx * 0.99, 8.65, sz * 0.99), (0.68, 15.60, 1.22), m_recess.name)
            pb.add_box((sx * 0.99, 8.65, sz * 0.99), (1.22, 15.60, 0.68), m_recess.name)

    # Subtle carved sandstone horizontal stringcourses & recessed frieze bands (monochrome relief)
    for band_y, h, mat_n in (
        (1.65, 0.28, m_carved.name),
        (5.45, 0.26, m_carved.name),
        (5.72, 0.14, m_recess.name),
        (13.85, 0.22, m_recess.name),
        (14.25, 0.34, m_carved.name),
        (15.35, 0.52, m_recess.name),
    ):
        pb.add_box((0.0, band_y, 0.0), (24.08, h, 24.08), mat_n)

    # Carved dentil/muqarnas cornice & parapet wall (y=15.75..17.15)
    pb.add_box((0.0, 15.90, 0.0), (24.30, 0.32, 24.30), m_carved.name)
    pb.add_box((0.0, 16.30, 0.0), (24.55, 0.36, 24.55), m_stone.name)
    pb.add_box((0.0, 16.82, 0.0), (24.20, 0.68, 24.20), m_carved.name)

    # Four facades: recessed pointed-arch bays, carved lancet windows, and stepped sandstone shurfat crenellations
    for side_idx in range(4):
        ang = side_idx * (math.pi * 0.5)
        fwd = Vector((math.sin(ang), 0.0, math.cos(ang)))
        right = Vector((math.cos(ang), 0.0, -math.sin(ang)))
        has_portico = side_idx in (0, 3)  # +Z (0) and -X (3)

        # Carved dentil corbel blocks beneath upper cornice
        for dk in range(-17, 18):
            dp = fwd * 12.16 + right * (dk * 0.66)
            pb.add_box((dp.x, 15.62, dp.z), (0.28, 0.34, 0.26), m_carved.name, yaw=ang)

        # Stepped carved Mamluk shurfat crenellations along roof parapet (y=17.16..18.55)
        for k in range(-9, 10):
            cp = fwd * 11.88 + right * (k * 1.22)
            pb.add_box((cp.x, 17.46, cp.z), (0.88, 0.60, 0.46), m_stone.name, yaw=ang)
            pb.add_box((cp.x, 17.94, cp.z), (0.62, 0.42, 0.44), m_carved.name, yaw=ang)
            pb.add_box((cp.x, 18.30, cp.z), (0.34, 0.34, 0.44), m_stone.name, yaw=ang)

        # Flanking recessed vertical carved pilasters & pointed-arch lancet windows
        bays = (-8.2, -4.7, 4.7, 8.2) if has_portico else (-8.2, -4.7, 0.0, 4.7, 8.2)
        for bx in bays:
            # Vertical framing pilasters between bays
            for px_off in (-1.38, 1.38):
                pp = fwd * 12.02 + right * (bx + px_off)
                pb.add_box((pp.x, 8.40, pp.z), (0.34, 14.20, 0.28), m_carved.name, yaw=ang)

            # Ground-level recessed pointed-arch window niche (y=1.80..5.10)
            gp = fwd * 11.92 + right * bx
            pb.add_box((gp.x, 3.15, gp.z), (2.05, 2.75, 0.36), m_recess.name, yaw=ang)
            pb.add_box((gp.x + fwd.x * 0.04, 3.15, gp.z + fwd.z * 0.04), (1.58, 2.35, 0.16), m_glass.name, yaw=ang)
            pb.add_box((gp.x + fwd.x * 0.01, 3.15, gp.z + fwd.z * 0.01), (1.28, 2.00, 0.10), m_win_glow.name, yaw=ang)
            pb.add_box((gp.x + fwd.x * 0.10, 3.15, gp.z + fwd.z * 0.10), (0.09, 2.35, 0.10), m_wood.name, yaw=ang)
            arch_pos = fwd * 12.06 + right * bx
            pb.add_arch_frame(
                (arch_pos.x, 0.0, arch_pos.z),
                ang,
                inner_w=1.86,
                outer_w=2.48,
                spring_y=4.25,
                arch_h=1.15,
                depth=0.34,
                segments=12,
                mat_name=m_carved.name,
                ablaq_mat_name=m_recess.name,
                pointed=True,
                smooth=False,
            )

            # Upper tall recessed pointed-arch lancet window bay (y=6.4..13.0)
            wp = fwd * 11.92 + right * bx
            pb.add_box((wp.x, 9.25, wp.z), (1.82, 5.45, 0.38), m_recess.name, yaw=ang)
            pb.add_box((wp.x + fwd.x * 0.04, 9.25, wp.z + fwd.z * 0.04), (1.36, 4.90, 0.16), m_glass.name, yaw=ang)
            pb.add_box((wp.x + fwd.x * 0.01, 9.25, wp.z + fwd.z * 0.01), (1.06, 4.40, 0.10), m_win_glow.name, yaw=ang)
            # Carved stone mullion & transom lattice
            pb.add_box((wp.x + fwd.x * 0.11, 9.25, wp.z + fwd.z * 0.11), (0.10, 4.90, 0.10), m_carved.name, yaw=ang)
            for ty in (7.7, 9.3, 10.9):
                pb.add_box((wp.x + fwd.x * 0.11, ty, wp.z + fwd.z * 0.11), (1.38, 0.09, 0.10), m_carved.name, yaw=ang)
            pb.add_arch_frame(
                (arch_pos.x, 0.0, arch_pos.z),
                ang,
                inner_w=1.56,
                outer_w=2.24,
                spring_y=11.65,
                arch_h=1.28,
                depth=0.34,
                segments=12,
                mat_name=m_carved.name,
                ablaq_mat_name=m_stone.name,
                pointed=True,
                smooth=False,
            )
            # Carved circular sandstone oculus medallion above lancet
            op = fwd * 12.04 + right * bx
            pb.add_cylinder(
                (op.x - fwd.x * 0.08, 13.75, op.z - fwd.z * 0.08),
                (op.x + fwd.x * 0.12, 13.75, op.z + fwd.z * 0.12),
                0.56,
                0.56,
                16,
                m_carved.name,
                smooth=True,
            )
            pb.add_cylinder(
                (op.x, 13.75, op.z),
                (op.x + fwd.x * 0.13, 13.75, op.z + fwd.z * 0.13),
                0.36,
                0.36,
                16,
                m_recess.name,
                smooth=True,
            )

    # Monumental Recessed Pointed-Arch Entrance Portals (South +Z & West -X)
    for p_ang in (0.0, -math.pi * 0.5):
        pfwd = Vector((math.sin(p_ang), 0.0, math.cos(p_ang)))
        pright = Vector((math.cos(p_ang), 0.0, -math.sin(p_ang)))
        pc = pfwd * 12.85

        # Tall carved sandstone portal surround piers (matching the grand central pointed arch in the photo)
        for sx in (-2.75, 2.75):
            sp = pc + pright * sx
            pb.add_box((sp.x, 6.20, sp.z), (1.90, 11.40, 2.10), m_stone.name, yaw=p_ang)
            pb.add_box((sp.x + pfwd.x * 0.96, 6.20, sp.z + pfwd.z * 0.96), (1.20, 10.60, 0.24), m_carved.name, yaw=p_ang)
            pb.add_box((sp.x + pfwd.x * 1.05, 6.20, sp.z + pfwd.z * 1.05), (0.64, 9.80, 0.14), m_recess.name, yaw=p_ang)
        # Upper portal spandrel wall & carved rectangular pishtaq frame
        pb.add_box((pc.x, 10.35, pc.z), (7.40, 3.10, 2.05), m_stone.name, yaw=p_ang)
        pb.add_box((pc.x + pfwd.x * 0.98, 11.15, pc.z + pfwd.z * 0.98), (7.55, 0.42, 0.34), m_recess.name, yaw=p_ang)
        pb.add_box((pc.x + pfwd.x * 1.02, 11.95, pc.z + pfwd.z * 1.02), (7.70, 0.44, 0.42), m_carved.name, yaw=p_ang)
        # Stepped crenellations across portal crown
        for ck in range(-3, 4):
            cp = pc + pright * (ck * 1.05) + pfwd * 0.95
            pb.add_box((cp.x, 12.48, cp.z), (0.58, 0.62, 0.34), m_carved.name, yaw=p_ang)

        # Engaged sandstone portal colonnettes & concentric recessed pointed archivolts
        for cx in (-1.82, 1.82):
            cp = pc + pright * cx + pfwd * 0.98
            pb.add_cylinder((cp.x, 0.55, cp.z), (cp.x, 5.95, cp.z), 0.20, 0.18, 12, m_carved.name)
            pb.add_box((cp.x, 6.10, cp.z), (0.48, 0.28, 0.48), m_recess.name, yaw=p_ang)
        pb.add_arch_frame(
            (pc.x + pfwd.x * 0.85, 0.0, pc.z + pfwd.z * 0.85),
            p_ang,
            inner_w=3.55,
            outer_w=4.75,
            spring_y=6.15,
            arch_h=2.90,
            depth=0.68,
            segments=14,
            mat_name=m_carved.name,
            ablaq_mat_name=m_stone.name,
            pointed=True,
            smooth=False,
        )
        pb.add_arch_frame(
            (pc.x + pfwd.x * 0.50, 0.0, pc.z + pfwd.z * 0.50),
            p_ang,
            inner_w=3.05,
            outer_w=3.65,
            spring_y=6.05,
            arch_h=2.55,
            depth=0.52,
            segments=14,
            mat_name=m_recess.name,
            pointed=True,
            smooth=False,
        )
        # Stepped sandstone muqarnas corbel hood inside portal recess
        for tier in range(4):
            ty = 6.35 + tier * 0.52
            tw = 3.15 - tier * 0.55
            tp = pc + pfwd * (0.35 - tier * 0.14)
            pb.add_box((tp.x, ty, tp.z), (tw, 0.46, 0.40), m_carved.name, yaw=p_ang)

        # Deep recessed dark timber & bronze lattice portal doors + subtle warm interior glow
        dp = pc + pfwd * 0.12
        pb.add_box((dp.x, 3.60, dp.z), (3.30, 6.00, 0.28), m_wood.name, yaw=p_ang)
        pb.add_box((dp.x + pfwd.x * 0.08, 4.95, dp.z + pfwd.z * 0.08), (2.55, 2.35, 0.14), m_glass.name, yaw=p_ang)
        pb.add_box((dp.x + pfwd.x * 0.04, 4.95, dp.z + pfwd.z * 0.04), (2.10, 1.95, 0.10), m_win_glow.name, yaw=p_ang)
        # Fine dark bronze lattice mullions across upper portal screen
        for lx in (-0.75, 0.0, 0.75):
            lp = dp + pright * lx + pfwd * 0.15
            pb.add_box((lp.x, 3.60, lp.z), (0.09, 5.80, 0.08), m_wood.name, yaw=p_ang)
        # Sandstone entry steps
        for st_i in range(3):
            sp = pc + pfwd * (1.10 + st_i * 0.34)
            pb.add_box((sp.x, 0.42 - st_i * 0.14, sp.z), (7.6 - st_i * 0.3, 0.18, 0.52), m_carved.name, yaw=p_ang)

    pb.build_object(col, bevel_width=0.02, bevel_segments=1, auto_smooth_deg=35.0)

    # --- B. Low Muted Terracotta-Tiled Central Dome behind Carved Sandstone Parapet ---
    dome_pb = PartBuilder("ElQaedIbrahimDome", mats)
    # Low octagonal sandstone drum sitting behind the 18.5 m crenellated parapet (y=16.75..18.95)
    dome_pb.add_cylinder((0.0, 16.75, 0.0), (0.0, 18.60, 0.0), 6.50, 6.50, 8, m_stone.name, smooth=False)
    dome_pb.add_cylinder((0.0, 18.60, 0.0), (0.0, 19.00, 0.0), 6.85, 6.95, 8, m_carved.name, smooth=False)

    # Low muted terracotta-tiled cupola (y=19.00..21.55 m) — matches low profile in aerial photo!
    dome_profile = [
        (7.05, 18.98),
        (6.75, 19.45),
        (5.95, 20.00),
        (4.75, 20.55),
        (3.25, 21.02),
        (1.60, 21.35),
        (0.42, 21.55),
    ]
    dome_pb.add_lathe(
        (0.0, 0.0, 0.0),
        dome_profile,
        segments=32,
        mat_name=m_dome_tile.name,
        smooth=True,
        rib_amp=0.10,
        rib_count=24,
    )
    # Subtle verdigris/bronze dome cap & small finial (y=21.50..23.15)
    dome_pb.add_cylinder((0.0, 21.48, 0.0), (0.0, 21.85, 0.0), 0.52, 0.32, 16, m_verdigris.name)
    dome_pb.add_cylinder((0.0, 21.85, 0.0), (0.0, 22.80, 0.0), 0.10, 0.035, 10, m_verdigris.name)
    dome_pb.add_crescent_finial((0.0, 23.02, 0.0), radius=0.32, thickness=0.06, mat_name=m_verdigris.name)

    dome_pb.build_object(col, bevel_width=0.0, auto_smooth_deg=42.0)

    # --- C. Tall Slender Carved Beige Limestone Minaret with Lower Clock & Verdigris Spire ---
    min_pb = PartBuilder("ElQaedIbrahimMinaret", mats)
    mp = Vector((13.2, 0.0, 9.6))

    # Tier 1: Square lower carved limestone shaft (4.7 x 4.7 m, y=0..30.5)
    min_pb.add_box((mp.x, 1.50, mp.z), (5.05, 3.00, 5.05), m_carved.name)
    min_pb.add_box((mp.x, 16.75, mp.z), (4.65, 27.50, 4.65), m_stone.name)
    for sx in (-2.22, 2.22):
        for sz in (-2.22, 2.22):
            min_pb.add_box((mp.x + sx, 15.25, mp.z + sz), (0.50, 30.50, 0.50), m_carved.name)
    # Carved horizontal sandstone bands (NO orange ablaq)
    for my in (5.5, 14.5, 20.6, 29.4):
        min_pb.add_box((mp.x, my, mp.z), (4.86, 0.38, 4.86), m_carved.name)
        min_pb.add_box((mp.x, my - 0.24, mp.z), (4.76, 0.16, 4.76), m_recess.name)

    # 4 sides: circular clock face near the lower shaft (y=18.2 m, right above mosque roofline!)
    # + tall slender recessed pointed-arch slit above the clock (y=21.2..28.5 m), matching the photo!
    for side_idx in range(4):
        ang = side_idx * (math.pi * 0.5)
        fwd = Vector((math.sin(ang), 0.0, math.cos(ang)))

        # Clock face near lower shaft (y=18.2 m)
        fc = mp + Vector((0.0, 18.20, 0.0)) + fwd * 2.38
        min_pb.add_cylinder(
            (fc.x - fwd.x * 0.06, fc.y, fc.z - fwd.z * 0.06),
            (fc.x + fwd.x * 0.05, fc.y, fc.z + fwd.z * 0.05),
            1.18,
            1.18,
            24,
            m_recess.name,
        )
        min_pb.add_cylinder(
            (fc.x, fc.y, fc.z),
            (fc.x + fwd.x * 0.07, fc.y, fc.z + fwd.z * 0.07),
            0.96,
            0.96,
            24,
            m_clock_face.name,
        )
        h_hand = fc + fwd * 0.09
        min_pb.add_box((h_hand.x, h_hand.y + 0.24, h_hand.z), (0.07, 0.52, 0.04), m_wood.name, yaw=ang)
        min_pb.add_box((h_hand.x, h_hand.y, h_hand.z), (0.42, 0.06, 0.04), m_wood.name, yaw=ang)

        # Tall slender recessed lancet window above the clock (y=21.5..28.2 m)
        sp = mp + fwd * 2.34
        min_pb.add_box((sp.x, 24.65, sp.z), (0.98, 6.20, 0.24), m_recess.name, yaw=ang)
        min_pb.add_box((sp.x + fwd.x * 0.04, 24.65, sp.z + fwd.z * 0.04), (0.58, 5.50, 0.12), m_glass.name, yaw=ang)
        min_pb.add_arch_frame(
            (sp.x + fwd.x * 0.05, 0.0, sp.z + fwd.z * 0.05),
            ang,
            inner_w=0.62,
            outer_w=1.18,
            spring_y=27.55,
            arch_h=0.85,
            depth=0.22,
            segments=8,
            mat_name=m_carved.name,
            pointed=True,
            smooth=False,
        )

    # First cantilevered carved square/octagonal gallery balcony (y=30.3..32.8 m)
    for y0, y1, r0, r1 in (
        (30.20, 30.65, 2.38, 2.70),
        (30.65, 31.15, 2.70, 3.05),
        (31.15, 31.65, 3.05, 3.35),
    ):
        min_pb.add_cylinder((mp.x, y0, mp.z), (mp.x, y1, mp.z), r0, r1, 8, m_carved.name, smooth=False)
        for ci in range(16):
            ca = ci * (2.0 * math.pi / 16.0)
            cx = mp.x + math.cos(ca) * (r0 + 0.12)
            cz = mp.z + math.sin(ca) * (r0 + 0.12)
            min_pb.add_box((cx, (y0 + y1) * 0.5, cz), (0.32, y1 - y0, 0.32), m_recess.name, yaw=-ca)
    min_pb.add_cylinder((mp.x, 31.65, mp.z), (mp.x, 32.65, mp.z), 3.28, 3.28, 8, m_stone.name, smooth=False)
    min_pb.add_cylinder((mp.x, 32.65, mp.z), (mp.x, 32.85, mp.z), 3.36, 3.36, 8, m_carved.name, smooth=False)

    # Tier 2: Slender carved octagonal shaft (y=32.6..41.2 m)
    min_pb.add_cylinder((mp.x, 32.60, mp.z), (mp.x, 41.20, mp.z), 2.10, 1.96, 8, m_stone.name, smooth=False)
    for fi in range(8):
        fa = fi * (math.pi / 4.0) + math.pi / 8.0
        ff = Vector((math.sin(fa), 0.0, math.cos(fa)))
        np_ = mp + ff * 1.90
        min_pb.add_box((np_.x, 36.8, np_.z), (0.76, 5.4, 0.16), m_carved.name, yaw=fa)
        min_pb.add_box((np_.x + ff.x * 0.04, 36.8, np_.z + ff.z * 0.04), (0.44, 4.6, 0.10), m_recess.name, yaw=fa)

    # Second cantilevered carved gallery balcony (y=41.0..43.2 m)
    for y0, y1, r0, r1 in ((41.00, 41.50, 1.96, 2.32), (41.50, 42.05, 2.32, 2.68)):
        min_pb.add_cylinder((mp.x, y0, mp.z), (mp.x, y1, mp.z), r0, r1, 8, m_carved.name, smooth=False)
    min_pb.add_cylinder((mp.x, 42.05, mp.z), (mp.x, 42.95, mp.z), 2.65, 2.65, 8, m_stone.name, smooth=False)
    min_pb.add_cylinder((mp.x, 42.95, mp.z), (mp.x, 43.14, mp.z), 2.72, 2.72, 8, m_carved.name, smooth=False)

    # Tier 3: Upper slender carved drum & third gallery balcony (y=42.9..50.2 m)
    min_pb.add_cylinder((mp.x, 42.90, mp.z), (mp.x, 48.60, mp.z), 1.62, 1.50, 12, m_stone.name, smooth=False)
    for ci in range(8):
        ca = ci * (math.pi / 4.0)
        cx = mp.x + math.cos(ca) * 1.48
        cz = mp.z + math.sin(ca) * 1.48
        min_pb.add_box((cx, 45.80, cz), (0.24, 4.20, 0.24), m_carved.name, yaw=-ca)
    min_pb.add_cylinder((mp.x, 48.40, mp.z), (mp.x, 49.15, mp.z), 1.50, 2.08, 12, m_carved.name, smooth=False)
    min_pb.add_cylinder((mp.x, 49.15, mp.z), (mp.x, 49.95, mp.z), 2.04, 2.04, 12, m_stone.name, smooth=False)
    min_pb.add_cylinder((mp.x, 49.95, mp.z), (mp.x, 50.12, mp.z), 2.10, 2.10, 12, m_carved.name, smooth=False)

    # Tier 4: Slender top sandstone lantern pavilion (y=50.0..54.8 m)
    min_pb.add_cylinder((mp.x, 49.95, mp.z), (mp.x, 54.60, mp.z), 1.24, 1.12, 12, m_stone.name, smooth=True)
    for ci in range(8):
        ca = ci * (math.pi / 4.0)
        cx = mp.x + math.cos(ca) * 1.16
        cz = mp.z + math.sin(ca) * 1.16
        min_pb.add_cylinder((cx, 50.20, cz), (cx, 54.10, cz), 0.12, 0.10, 8, m_carved.name)
    min_pb.add_cylinder((mp.x, 54.45, mp.z), (mp.x, 54.90, mp.z), 1.32, 1.28, 12, m_carved.name, smooth=True)

    # Tier 5: Dark verdigris/bronze pointed spire finial (y=54.90..60.60 m) — matches photo!
    spire_profile = [
        (1.06, 54.90),
        (1.12, 55.35),
        (0.95, 55.95),
        (0.66, 56.80),
        (0.42, 57.75),
        (0.24, 58.65),
        (0.10, 59.65),
        (0.03, 60.45),
    ]
    min_pb.add_lathe(
        (mp.x, 0.0, mp.z),
        spire_profile,
        segments=20,
        mat_name=m_verdigris.name,
        smooth=True,
    )
    min_pb.add_crescent_finial((mp.x, 60.65, mp.z), radius=0.34, thickness=0.06, mat_name=m_verdigris.name)

    min_pb.build_object(col, bevel_width=0.015, bevel_segments=1, auto_smooth_deg=38.0)

    out_path = OUTPUT_DIR / "el_qaed_ibrahim_mosque.glb"
    tris, bmin, bmax = export_glb(out_path)
    print(f"[EXPORT] {out_path.name}: {out_path.stat().st_size:,} bytes | {tris:,} tris | bounds min={bmin} max={bmax}")
    return out_path


# ---------------------------------------------------------------------------
# 2. Mahatet El Raml Station Terminal (raml_station_terminal.glb)
#    Photo-matched to el_raml_tram_station_above_rainy_day.jpg
#    & el_ramleh_at_night_2020s.jpg using exact OSM footprints!
# ---------------------------------------------------------------------------

_RAML_ROT_RAD = math.radians(29.8)
_RAML_COS = math.cos(_RAML_ROT_RAD)
_RAML_SIN = math.sin(_RAML_ROT_RAD)


def _raml_w2l(wx: float, wz: float) -> Tuple[float, float]:
    """Inverse of Godot rotate_y(deg_to_rad(29.8)): maps world (wx, wz) -> landmark local (lx, lz)."""
    return (wx * _RAML_COS - wz * _RAML_SIN, wx * _RAML_SIN + wz * _RAML_COS)


def _add_polyline_strip_y(
    pb: PartBuilder,
    pts_xz: Sequence[Tuple[float, float]],
    width: float,
    y0: float,
    y1: float,
    mat_name: str,
    closed: bool = True,
) -> None:
    """Adds a continuous wall/curb strip of given width & vertical span along an XZ polyline."""
    n = len(pts_xz)
    count = n if closed else n - 1
    cy = (y0 + y1) * 0.5
    h = abs(y1 - y0)
    for i in range(count):
        x0, z0 = pts_xz[i]
        x1, z1 = pts_xz[(i + 1) % n]
        dx, dz = x1 - x0, z1 - z0
        seg_len = math.hypot(dx, dz)
        if seg_len < 1e-4:
            continue
        yaw = math.atan2(dx, dz)
        pb.add_box(((x0 + x1) * 0.5, cy, (z0 + z1) * 0.5), (width, h, seg_len + width * 0.45), mat_name, yaw=yaw)


def _add_outer_blue_shelter_from_quad(
    pb: PartBuilder,
    quad_xz: Sequence[Tuple[float, float]],
    m_conc: str,
    m_blue: str,
    m_sky: str,
    m_cream: str,
    m_iron: str,
    m_glow: str,
) -> None:
    """Builds a slim outer blue platform shelter aligned to its exact 4-corner OSM footprint."""
    p_start = Vector(((quad_xz[0][0] + quad_xz[1][0]) * 0.5, 0.0, (quad_xz[0][1] + quad_xz[1][1]) * 0.5))
    p_end = Vector(((quad_xz[2][0] + quad_xz[3][0]) * 0.5, 0.0, (quad_xz[2][1] + quad_xz[3][1]) * 0.5))
    w0 = math.hypot(quad_xz[1][0] - quad_xz[0][0], quad_xz[1][1] - quad_xz[0][1])
    w1 = math.hypot(quad_xz[3][0] - quad_xz[2][0], quad_xz[3][1] - quad_xz[2][1])
    width = max(1.4, min(3.2, (w0 + w1) * 0.5))
    delta = p_end - p_start
    length = delta.length
    mid = (p_start + p_end) * 0.5
    yaw = math.atan2(delta.x, delta.z)

    # Low concrete platform apron (y=0..0.28)
    pb.add_box((mid.x, 0.14, mid.z), (width * 0.92, 0.28, length), m_conc, yaw=yaw)
    # Steel columns along centerline
    for t in (0.08, 0.36, 0.64, 0.92):
        sp = p_start.lerp(p_end, t)
        pb.add_box((sp.x, 0.32, sp.z), (0.24, 0.08, 0.24), m_iron, yaw=yaw)
        pb.add_cylinder((sp.x, 0.32, sp.z), (sp.x, 3.28, sp.z), 0.09, 0.08, 10, m_cream)
    # Slim corrugated blue shelter canopy (y=3.26..3.52)
    pb.add_box((mid.x, 3.38, mid.z), (width + 0.16, 0.18, length + 0.10), m_sky, yaw=yaw)
    pb.add_box((mid.x, 3.27, mid.z), (width + 0.20, 0.10, length + 0.12), m_blue, yaw=yaw)
    pb.add_box((mid.x, 3.20, mid.z), (0.24, 0.05, length - 1.2), m_glow, yaw=yaw)


def build_raml_station_terminal() -> Path:
    col = reset_scene()

    # Materials matched directly to el_raml_tram_station_above_rainy_day.jpg & el_ramleh_at_night_2020s.jpg
    m_canopy_deck = make_material("RamlCanopyOchreDeck", "#C99A63", roughness=0.72)
    m_canopy_fascia = make_material("RamlCanopyBuffFascia", "#E2D6C2", roughness=0.76)
    m_soffit = make_material("RamlCanopySoffit", "#CFC4B0", roughness=0.80)
    m_cream = make_material("RamlLimestoneCream", "#DFD2BC", roughness=0.78)
    m_stone_trim = make_material("RamlLimestoneWarm", "#CBB99B", roughness=0.80)
    m_brick = make_material("RamlClockDarkBrick", "#6E3E2E", roughness=0.84)
    m_plaza_red = make_material("RamlPlazaTerracottaTile", "#9C5B52", roughness=0.68)
    m_plaza_border = make_material("RamlPlazaStoneBorder", "#D2C5B0", roughness=0.78)
    m_eave_tile = make_material("RamlHeadhouseEaveTile", "#7B4A36", roughness=0.74)
    m_roof_dark = make_material("RamlHeadhouseDarkRoof", "#25272B", roughness=0.88)
    m_conc = make_material("RamlPlatformConcrete", "#8C867C", roughness=0.86)
    m_iron = make_material("RamlDarkSteel", "#282C32", roughness=0.42, metallic=0.72)
    m_glass = make_material("RamlDarkGlazing", "#1B2630", roughness=0.10, metallic=0.15)
    m_blue = make_material("RamlOuterBlueFascia", "#1F3A6D", roughness=0.46, metallic=0.12)
    m_sky = make_material("RamlOuterSkyCanopy", "#3D85B2", roughness=0.44, metallic=0.14)

    # Polychrome Alexandrian mosaic mural palette (for curved headhouse mural band)
    m_mural_cobalt = make_material("RamlMuralCobalt", "#2D5F9A", roughness=0.58)
    m_mural_teal = make_material("RamlMuralTeal", "#2C7D87", roughness=0.58)
    m_mural_gold = make_material("RamlMuralGold", "#D49B42", roughness=0.58)
    m_mural_terra = make_material("RamlMuralTerracotta", "#B85A3E", roughness=0.60)
    m_mural_ivory = make_material("RamlMuralIvory", "#EAE0CC", roughness=0.62)
    m_mural_indigo = make_material("RamlMuralIndigo", "#23375E", roughness=0.58)

    m_downlight = make_material(
        "RamlSoffitDownlight",
        "#FFF6DF",
        roughness=0.20,
        emission_hex="#FFE3A8",
        emission_strength=3.0,
    )
    m_tower_glow = make_material(
        "RamlTowerLatticeGlow",
        "#F5C77A",
        roughness=0.25,
        emission_hex="#FFB84D",
        emission_strength=1.4,
    )
    m_clock = make_material(
        "RamlClockFaceGlow",
        "#FFF9EC",
        roughness=0.22,
        emission_hex="#FFF2D6",
        emission_strength=2.4,
    )

    mats = [
        m_canopy_deck,
        m_canopy_fascia,
        m_soffit,
        m_cream,
        m_stone_trim,
        m_brick,
        m_plaza_red,
        m_plaza_border,
        m_eave_tile,
        m_roof_dark,
        m_conc,
        m_iron,
        m_glass,
        m_blue,
        m_sky,
        m_mural_cobalt,
        m_mural_teal,
        m_mural_gold,
        m_mural_terra,
        m_mural_ivory,
        m_mural_indigo,
        m_downlight,
        m_tower_glow,
        m_clock,
    ]
    pb = PartBuilder("RamlStationTerminal", mats)

    # =========================================================================
    # BUILDING 1: Sweeping U-Shaped Concrete/Terrazzo Canopy (OSM Way 614224641)
    # =========================================================================
    canopy_world = [
        (14.458, -18.340),  # V00 (North wing east outer)
        (15.868, -16.843),  # V01 (North wing east inner)
        (-8.530, 3.880),    # V02 (U-slot north inner corner)
        (-3.069, 10.067),   # V03 (U-slot south inner corner)
        (20.957, -10.845),  # V04 (South wing east inner)
        (23.597, -8.217),   # V05 (South wing east outer)
        (4.041, 12.184),    # V06 (South wing transition to prow)
        (-0.486, 16.908),   # V07 (Curved SW prow start)
        (-3.641, 18.327),   # V08
        (-7.091, 18.704),   # V09
        (-10.474, 17.983),  # V10
        (-13.476, 16.254),  # V11
        (-15.782, 13.681),  # V12 (SW prow apex)
        (-17.107, 10.721),  # V13
        (-17.517, 7.505),   # V14
        (-16.954, 4.323),   # V15
        (-15.477, 1.429),   # V16
        (-13.209, -0.899),  # V17 (North wing transition from prow)
    ]
    canopy_local = [_raml_w2l(wx, wz) for (wx, wz) in canopy_world]

    # Canopy structural soffit slab (Y = 4.62..4.98 m)
    pb.add_extruded_polygon_y(canopy_local, 4.62, 4.98, m_soffit.name)
    # Warm ochre/buff concrete/terrazzo roof deck top (Y = 4.98..5.10 m)
    pb.add_extruded_polygon_y(canopy_local, 4.98, 5.10, m_canopy_deck.name)
    # Crisp raised perimeter fascia/curb lip (Y = 4.60..5.22 m) wrapping outer & inner U-edges
    _add_polyline_strip_y(pb, canopy_local, width=0.28, y0=4.60, y1=5.22, mat_name=m_canopy_fascia.name, closed=True)
    # Subtle dark shadow drip reveal along underside perimeter (Y = 4.56..4.62 m)
    _add_polyline_strip_y(pb, canopy_local, width=0.14, y0=4.56, y1=4.62, mat_name=m_iron.name, closed=True)

    # Neat concrete/steel columns down to Y = 0 under North wing, South wing, and Curved Prow
    def _add_canopy_column(cx: float, cz: float) -> None:
        pb.add_cylinder((cx, 0.0, cz), (cx, 0.35, cz), 0.24, 0.22, 12, m_iron.name)
        pb.add_cylinder((cx, 0.35, cz), (cx, 4.48, cz), 0.17, 0.15, 12, m_cream.name)
        pb.add_cylinder((cx, 4.48, cz), (cx, 4.64, cz), 0.16, 0.28, 12, m_canopy_fascia.name)

    # North wing centerline: from mid(V02, V17) to mid(V00, V01)
    nw_p0 = Vector(((canopy_local[2][0] + canopy_local[17][0]) * 0.5, 0.0, (canopy_local[2][1] + canopy_local[17][1]) * 0.5))
    nw_p1 = Vector(((canopy_local[0][0] + canopy_local[1][0]) * 0.5, 0.0, (canopy_local[0][1] + canopy_local[1][1]) * 0.5))
    for i in range(6):
        t = 0.06 + 0.88 * (i / 5.0)
        cp = nw_p0.lerp(nw_p1, t)
        _add_canopy_column(cp.x, cp.z)
        # Warm recessed soffit downlight next to each bay
        pb.add_cylinder((cp.x, 4.56, cp.z), (cp.x, 4.62, cp.z), 0.32, 0.32, 12, m_downlight.name)

    # South wing centerline: from mid(V03, V06) to mid(V04, V05)
    sw_p0 = Vector(((canopy_local[3][0] + canopy_local[6][0]) * 0.5, 0.0, (canopy_local[3][1] + canopy_local[6][1]) * 0.5))
    sw_p1 = Vector(((canopy_local[4][0] + canopy_local[5][0]) * 0.5, 0.0, (canopy_local[4][1] + canopy_local[5][1]) * 0.5))
    for i in range(6):
        t = 0.06 + 0.88 * (i / 5.0)
        cp = sw_p0.lerp(sw_p1, t)
        _add_canopy_column(cp.x, cp.z)
        pb.add_cylinder((cp.x, 4.56, cp.z), (cp.x, 4.62, cp.z), 0.32, 0.32, 12, m_downlight.name)

    # Curved southwest prow columns & perimeter ring of bright warm recessed soffit downlights
    prow_center = Vector((-9.2, 0.0, 3.6))
    for idx in (7, 8, 9, 10, 11, 12, 13, 14, 15, 16):
        vx, vz = canopy_local[idx]
        v = Vector((vx, 0.0, vz))
        inward = (prow_center - v).normalized()
        # Downlight recessed 1.1 m inside the curved prow fascia (glows dramatically at night!)
        lp = v + inward * 1.15
        pb.add_cylinder((lp.x, 4.56, lp.z), (lp.x, 4.62, lp.z), 0.38, 0.38, 12, m_downlight.name)
        # Columns every other vertex inset 2.8 m inside the curved prow
        if idx in (8, 10, 12, 14, 16):
            cp = v + inward * 2.85
            _add_canopy_column(cp.x, cp.z)

    # Small recessed glass ticket/dispatch booth under the curved prow (seen in night photo)
    pb.add_box((-14.2, 1.55, 3.8), (3.4, 3.10, 5.2), m_cream.name, yaw=0.19)
    pb.add_box((-14.2, 1.85, 3.8), (3.52, 1.80, 4.6), m_glass.name, yaw=0.19)
    pb.add_box((-14.2, 3.12, 3.8), (3.68, 0.24, 5.45), m_stone_trim.name, yaw=0.19)

    # =========================================================================
    # CENTRAL DARK-BRICK RECTANGULAR CLOCK TOWER (right in the U-slot!)
    # =========================================================================
    # Midpoint of V02..V03 is (-8.50, 3.17); wing axis is (+0.982, -0.189), yaw = +0.190 rad
    tower_yaw = math.atan2(0.189, 0.982)
    t_fwd = Vector((math.cos(tower_yaw), 0.0, -math.sin(tower_yaw)))  # along wings (+NE)
    t_right = Vector((math.sin(tower_yaw), 0.0, math.cos(tower_yaw)))  # across slot (+SE)
    # Centered at (-6.85, 2.85) — right in the head of the U-slot, clear of tracks starting at x=0.0!
    tower = Vector((-6.85, 0.0, 2.85))

    # Stone plinth base (Y = 0.0..0.95 m)
    pb.add_box((tower.x, 0.48, tower.z), (3.70, 0.96, 3.70), m_cream.name, yaw=tower_yaw)
    pb.add_box((tower.x, 1.02, tower.z), (3.55, 0.18, 3.55), m_stone_trim.name, yaw=tower_yaw)

    # Main weathered dark-brick rectangular tower shaft (Y = 1.05..14.45 m)
    pb.add_box((tower.x, 7.75, tower.z), (3.24, 13.40, 3.24), m_brick.name, yaw=tower_yaw)

    # Limestone corner quoins climbing all 4 corners (alternating long/short carved blocks)
    for qi in range(18):
        qy = 1.45 + qi * 0.72
        qw = 0.54 if qi % 2 == 0 else 0.38
        qd = 0.38 if qi % 2 == 0 else 0.54
        for sx in (-1.50, 1.50):
            for sz in (-1.50, 1.50):
                qp = tower + t_fwd * sx + t_right * sz
                pb.add_box((qp.x, qy, qp.z), (qw, 0.44, qd), m_cream.name, yaw=tower_yaw)

    # Tall arched lattice windows below the clock (on all 4 faces, wider on front/back)
    for side_idx in range(4):
        s_yaw = tower_yaw + side_idx * (math.pi * 0.5)
        sfwd = Vector((math.sin(s_yaw), 0.0, math.cos(s_yaw)))
        sright = Vector((math.cos(s_yaw), 0.0, -math.sin(s_yaw)))
        wp = tower + sfwd * 1.63
        # Cream stone surround frame (Y = 5.4..10.8 m)
        pb.add_box((wp.x, 8.10, wp.z), (1.12, 5.40, 0.16), m_cream.name, yaw=s_yaw)
        pb.add_box((wp.x + sfwd.x * 0.05, 8.10, wp.z + sfwd.z * 0.05), (0.78, 4.95, 0.10), m_tower_glow.name, yaw=s_yaw)
        # Fine stone lattice grille (vertical center mullion + horizontal transoms)
        pb.add_box((wp.x + sfwd.x * 0.10, 8.10, wp.z + sfwd.z * 0.10), (0.07, 4.95, 0.06), m_cream.name, yaw=s_yaw)
        for ty in range(8):
            ly = 6.00 + ty * 0.60
            pb.add_box((wp.x + sfwd.x * 0.10, ly, wp.z + sfwd.z * 0.10), (0.82, 0.07, 0.06), m_cream.name, yaw=s_yaw)
        # Semicircular stone arch hood over lattice window
        pb.add_arch_frame(
            (wp.x + sfwd.x * 0.06, 0.0, wp.z + sfwd.z * 0.06),
            s_yaw,
            inner_w=0.78,
            outer_w=1.14,
            spring_y=10.55,
            arch_h=0.45,
            depth=0.18,
            segments=10,
            mat_name=m_cream.name,
            pointed=False,
            smooth=False,
        )

        # Round illuminated white clock face at Y = 12.65 m on all 4 sides
        fc = tower + Vector((0.0, 12.65, 0.0)) + sfwd * 1.66
        pb.add_cylinder(
            (fc.x - sfwd.x * 0.04, fc.y, fc.z - sfwd.z * 0.04),
            (fc.x + sfwd.x * 0.06, fc.y, fc.z + sfwd.z * 0.06),
            0.78,
            0.78,
            24,
            m_cream.name,
        )
        pb.add_cylinder(
            (fc.x, fc.y, fc.z),
            (fc.x + sfwd.x * 0.08, fc.y, fc.z + sfwd.z * 0.08),
            0.66,
            0.66,
            24,
            m_clock.name,
        )
        hp = fc + sfwd * 0.10
        pb.add_box((hp.x, hp.y + 0.18, hp.z), (0.05, 0.38, 0.04), m_iron.name, yaw=s_yaw)
        pb.add_box((hp.x, hp.y, hp.z), (0.28, 0.05, 0.04), m_iron.name, yaw=s_yaw)

    # Stepped top parapet & crown rising to Y = 16.50 m
    pb.add_box((tower.x, 14.55, tower.z), (3.58, 0.34, 3.58), m_cream.name, yaw=tower_yaw)
    pb.add_box((tower.x, 14.95, tower.z), (3.32, 0.48, 3.32), m_brick.name, yaw=tower_yaw)
    pb.add_box((tower.x, 15.32, tower.z), (3.46, 0.26, 3.46), m_cream.name, yaw=tower_yaw)
    # Stepped corner parapet piers & central crown block
    for sx in (-1.42, 1.42):
        for sz in (-1.42, 1.42):
            pp = tower + t_fwd * sx + t_right * sz
            pb.add_box((pp.x, 15.72, pp.z), (0.58, 0.56, 0.58), m_cream.name, yaw=tower_yaw)
    pb.add_box((tower.x, 15.80, tower.z), (2.20, 0.72, 2.20), m_brick.name, yaw=tower_yaw)
    pb.add_box((tower.x, 16.28, tower.z), (2.36, 0.24, 2.36), m_cream.name, yaw=tower_yaw)
    pb.add_box((tower.x, 16.45, tower.z), (1.30, 0.12, 1.30), m_stone_trim.name, yaw=tower_yaw)

    # =========================================================================
    # OUTER BLUE PLATFORM SHELTERS (OSM Ways 614224646 & 614224647)
    # =========================================================================
    shelter_n_local = [_raml_w2l(wx, wz) for (wx, wz) in [
        (14.458, -18.340), (15.868, -16.843), (32.175, -30.037), (31.231, -30.913),
    ]]
    shelter_s_local = [_raml_w2l(wx, wz) for (wx, wz) in [
        (20.957, -10.845), (23.597, -8.217), (38.255, -24.593), (37.578, -25.403),
    ]]
    _add_outer_blue_shelter_from_quad(
        pb, shelter_n_local, m_conc.name, m_blue.name, m_sky.name, m_cream.name, m_iron.name, m_downlight.name,
    )
    _add_outer_blue_shelter_from_quad(
        pb, shelter_s_local, m_conc.name, m_blue.name, m_sky.name, m_cream.name, m_iron.name, m_downlight.name,
    )

    # =========================================================================
    # BUILDING 2: Curved West Headhouse / "محطة الرمل" Mural Building (OSM Way 614226967)
    # =========================================================================
    headhouse_world = [
        (-41.90, 18.97),  # V00 (North corner, plaza side)
        (-53.95, 27.08),  # V01 (NW corner, street side)
        (-52.11, 32.15),  # V02 (Curved SW front)
        (-49.48, 37.00),  # V03
        (-46.60, 40.57),  # V04 (Center of curved SW front)
        (-42.93, 44.29),  # V05
        (-37.91, 48.43),  # V06
        (-32.80, 50.89),  # V07 (SW corner, street side)
        (-23.55, 40.57),  # V08 (South corner, plaza side)
    ]
    hh_local = [_raml_w2l(wx, wz) for (wx, wz) in headhouse_world]
    hh_center = Vector((
        sum(p[0] for p in hh_local) / len(hh_local),
        0.0,
        sum(p[1] for p in hh_local) / len(hh_local),
    ))

    # Main single-story Belle Epoque stone hall body (Y = 0.0..4.48 m)
    pb.add_extruded_polygon_y(hh_local, 0.0, 4.48, m_cream.name)
    # Dark waterproof flat roof membrane (Y = 4.48..4.56 m, inset slightly inside parapet)
    hh_roof_inset = [
        (p[0] + (hh_center.x - p[0]) * 0.05, p[1] + (hh_center.z - p[1]) * 0.05)
        for p in hh_local
    ]
    pb.add_extruded_polygon_y(hh_roof_inset, 4.48, 4.56, m_roof_dark.name)

    # Stepped limestone parapet wall wrapping the entire headhouse roofline (Y = 4.48..5.10 m)
    _add_polyline_strip_y(pb, hh_local, width=0.44, y0=4.48, y1=5.06, mat_name=m_cream.name, closed=True)
    _add_polyline_strip_y(pb, hh_local, width=0.56, y0=5.04, y1=5.18, mat_name=m_stone_trim.name, closed=True)

    # Curved southwest front (V01..V07): overhanging tiled eave, rhythmic parapet pilasters,
    # and colorful multi-panel Alexandrian mosaic mural band!
    mural_palette = [
        m_mural_cobalt.name,
        m_mural_ivory.name,
        m_mural_teal.name,
        m_mural_gold.name,
        m_mural_indigo.name,
        m_mural_terra.name,
        m_mural_cobalt.name,
        m_mural_gold.name,
        m_mural_teal.name,
        m_mural_ivory.name,
        m_mural_indigo.name,
        m_mural_terra.name,
    ]
    mural_idx = 0
    for seg_i in range(1, 7):  # Edges V01->V02 .. V06->V07
        p0 = Vector((hh_local[seg_i][0], 0.0, hh_local[seg_i][1]))
        p1 = Vector((hh_local[seg_i + 1][0], 0.0, hh_local[seg_i + 1][1]))
        seg_v = p1 - p0
        seg_len = seg_v.length
        mid = (p0 + p1) * 0.5
        yaw = math.atan2(seg_v.x, seg_v.z)
        # Outward normal pointing away from headhouse center
        n_cand = Vector((seg_v.z, 0.0, -seg_v.x)).normalized()
        if (mid + n_cand - hh_center).length < (mid - n_cand - hh_center).length:
            n_cand = -n_cand
        out = n_cand

        # Limestone dado base along bottom (Y = 0.0..0.70 m)
        pb.add_box((mid.x + out.x * 0.10, 0.35, mid.z + out.z * 0.10), (0.22, 0.70, seg_len + 0.12), m_stone_trim.name, yaw=yaw)

        # Overhanging pitched terracotta-tiled eave / awning (Y = 3.28..3.65 m, projecting 1.35 m)
        eave_pos = mid + out * 0.72
        pb.add_box((eave_pos.x, 3.44, eave_pos.z), (1.42, 0.22, seg_len + 0.28), m_eave_tile.name, yaw=yaw)
        # Crisp warm fascia rim along outer eave edge & under-eave warm lighting strip
        eave_tip = mid + out * 1.40
        pb.add_box((eave_tip.x, 3.36, eave_tip.z), (0.12, 0.18, seg_len + 0.30), m_stone_trim.name, yaw=yaw)
        light_pos = mid + out * 0.78
        pb.add_box((light_pos.x, 3.30, light_pos.z), (0.18, 0.06, seg_len - 0.10), m_downlight.name, yaw=yaw)

        # Parapet vertical pilasters & recessed classical stone frieze panels (Y = 3.65..5.28 m)
        for sub_t in (0.0, 0.5, 1.0):
            pp = p0.lerp(p1, sub_t) + out * 0.24
            pb.add_box((pp.x, 4.46, pp.z), (0.28, 1.62, 0.36), m_stone_trim.name, yaw=yaw)
            pb.add_box((pp.x, 5.26, pp.z), (0.34, 0.16, 0.44), m_cream.name, yaw=yaw)

        # Colorful multi-panel Alexandrian mosaic mural band across curved SW front (Y = 0.72..3.18 m)
        # Edges V01->V02 and V06->V07 are cream rusticated end wings; V02->V06 carry the vibrant mosaic mural!
        if 2 <= seg_i <= 5:
            # Stone mural frame rails top & bottom
            pb.add_box((mid.x + out.x * 0.12, 0.74, mid.z + out.z * 0.12), (0.16, 0.12, seg_len + 0.08), m_cream.name, yaw=yaw)
            pb.add_box((mid.x + out.x * 0.12, 3.16, mid.z + out.z * 0.12), (0.16, 0.12, seg_len + 0.08), m_cream.name, yaw=yaw)
            # Subdivide each edge into 3 polychrome mosaic panels with accent bands (upper/middle/lower motifs)
            n_sub = 3
            sub_len = seg_len / n_sub
            for k in range(n_sub):
                t_c = (k + 0.5) / n_sub
                mp_pos = p0.lerp(p1, t_c) + out * 0.10
                c_main = mural_palette[mural_idx % len(mural_palette)]
                c_top = mural_palette[(mural_idx + 2) % len(mural_palette)]
                c_accent = mural_palette[(mural_idx + 4) % len(mural_palette)]
                mural_idx += 1
                # Main mosaic field
                pb.add_box((mp_pos.x, 1.95, mp_pos.z), (0.10, 2.30, sub_len - 0.08), c_main, yaw=yaw)
                # Decorative horizontal & medallion mosaic inlays for rich Alexandrian artwork texture
                pb.add_box((mp_pos.x + out.x * 0.03, 2.72, mp_pos.z + out.z * 0.03), (0.06, 0.48, sub_len - 0.18), c_top, yaw=yaw)
                pb.add_box((mp_pos.x + out.x * 0.04, 1.88, mp_pos.z + out.z * 0.04), (0.06, 0.86, sub_len * 0.48), c_accent, yaw=yaw)
                pb.add_box((mp_pos.x + out.x * 0.03, 1.12, mp_pos.z + out.z * 0.03), (0.06, 0.36, sub_len - 0.18), m_mural_ivory.name, yaw=yaw)
        else:
            # Rusticated horizontal stone courses on the two curved end bays (matching night photo)
            for ry in (1.15, 1.65, 2.15, 2.65):
                pb.add_box((mid.x + out.x * 0.08, ry, mid.z + out.z * 0.08), (0.12, 0.10, seg_len - 0.10), m_stone_trim.name, yaw=yaw)

    # Central raised "محطة الرمل" Belle Epoque stone pediment / cartouche at V03..V04..V05
    p_v3 = Vector((hh_local[3][0], 0.0, hh_local[3][1]))
    p_v4 = Vector((hh_local[4][0], 0.0, hh_local[4][1]))
    p_v5 = Vector((hh_local[5][0], 0.0, hh_local[5][1]))
    ped_tan = (p_v5 - p_v3).normalized()
    ped_yaw = math.atan2(ped_tan.x, ped_tan.z)
    ped_out = Vector((ped_tan.z, 0.0, -ped_tan.x)).normalized()
    if (p_v4 + ped_out - hh_center).length < (p_v4 - ped_out - hh_center).length:
        ped_out = -ped_out
    ped_pos = p_v4 + ped_out * 0.30
    # Raised central pediment tablet (Y = 4.20..5.72 m, width 6.4 m)
    pb.add_box((ped_pos.x, 4.96, ped_pos.z), (0.48, 1.52, 6.40), m_cream.name, yaw=ped_yaw)
    pb.add_box((ped_pos.x + ped_out.x * 0.18, 4.92, ped_pos.z + ped_out.z * 0.18), (0.16, 1.12, 5.70), m_stone_trim.name, yaw=ped_yaw)
    pb.add_box((ped_pos.x + ped_out.x * 0.10, 5.76, ped_pos.z + ped_out.z * 0.10), (0.58, 0.22, 6.70), m_cream.name, yaw=ped_yaw)
    # Scrolled corner volute shoulders flanking the cartouche
    for side_s in (-3.35, 3.35):
        sp = ped_pos + ped_tan * side_s
        pb.add_box((sp.x, 5.20, sp.z), (0.52, 0.92, 0.44), m_cream.name, yaw=ped_yaw)
        pb.add_box((sp.x, 5.68, sp.z), (0.46, 0.28, 0.38), m_stone_trim.name, yaw=ped_yaw)
    # Sculpted dark-bronze Arabic relief calligraphy bars ("محطة الرمل") on the cartouche face
    cal_base = ped_pos + ped_out * 0.28
    for cz_off, clen, ch in (
        (-1.45, 0.95, 0.16),
        (-0.55, 0.62, 0.22),
        (0.25, 0.78, 0.18),
        (1.25, 1.05, 0.16),
    ):
        cp = cal_base + ped_tan * cz_off
        pb.add_box((cp.x, 4.88, cp.z), (0.06, ch, clen), m_brick.name, yaw=ped_yaw)
    # Vertical ascender strokes of Arabic lettering
    for cz_off in (-1.65, -0.82, 0.55, 1.15, 1.62):
        cp = cal_base + ped_tan * cz_off
        pb.add_box((cp.x, 5.08, cp.z), (0.06, 0.44, 0.08), m_brick.name, yaw=ped_yaw)

    # Plaza-facing northeast facade of Building 2 (V08 -> V00): stepped pediment & arched transit doors
    p_v8 = Vector((hh_local[8][0], 0.0, hh_local[8][1]))
    p_v0 = Vector((hh_local[0][0], 0.0, hh_local[0][1]))
    back_v = p_v0 - p_v8
    back_len = back_v.length
    back_mid = (p_v8 + p_v0) * 0.5
    back_yaw = math.atan2(back_v.x, back_v.z)
    back_out = Vector((back_v.z, 0.0, -back_v.x)).normalized()
    if (back_mid + back_out - hh_center).length < (back_mid - back_out - hh_center).length:
        back_out = -back_out
    # Central stepped pediment on plaza side (seen at bottom of rainy day photo)
    pb.add_box((back_mid.x + back_out.x * 0.15, 5.15, back_mid.z + back_out.z * 0.15), (0.48, 1.25, 9.20), m_cream.name, yaw=back_yaw)
    pb.add_box((back_mid.x + back_out.x * 0.15, 5.88, back_mid.z + back_out.z * 0.15), (0.54, 0.24, 9.50), m_stone_trim.name, yaw=back_yaw)
    # 5 glazed passenger hall entry bays facing the red plaza
    for bi in range(5):
        bt = 0.18 + 0.64 * (bi / 4.0)
        bp = p_v8.lerp(p_v0, bt) + back_out * 0.08
        pb.add_box((bp.x, 1.85, bp.z), (0.20, 3.20, 2.40), m_glass.name, yaw=back_yaw)
        pb.add_box((bp.x + back_out.x * 0.06, 3.55, bp.z + back_out.z * 0.06), (0.24, 0.22, 2.65), m_stone_trim.name, yaw=back_yaw)

    # =========================================================================
    # WARM RED-TERRACOTTA TILED CONCOURSE PLAZA APRON (Y = 0.02 m)
    # Connecting Building 2 (V00..V08) across to Building 1's curved prow (V07..V17)
    # =========================================================================
    plaza_local = [
        hh_local[0],       # Building 2 north plaza corner
        canopy_local[17],  # Building 1 north prow shoulder
        canopy_local[16],
        canopy_local[15],
        canopy_local[14],
        canopy_local[13],
        canopy_local[12],
        canopy_local[11],
        canopy_local[10],
        canopy_local[9],
        canopy_local[8],
        canopy_local[7],   # Building 1 south prow shoulder
        hh_local[8],       # Building 2 south plaza corner
    ]
    pb.add_extruded_polygon_y(plaza_local, -0.02, 0.02, m_plaza_red.name)
    # Pale limestone pedestrian border bands framing the red-tiled concourse
    _add_polyline_strip_y(pb, [hh_local[0], canopy_local[17]], width=1.10, y0=-0.01, y1=0.03, mat_name=m_plaza_border.name, closed=False)
    _add_polyline_strip_y(pb, [hh_local[8], canopy_local[7]], width=1.10, y0=-0.01, y1=0.03, mat_name=m_plaza_border.name, closed=False)

    # Two symmetrical square plaza ticket/newsstand kiosks flanking the red concourse
    # (clearly visible in both rainy-day and night reference photos, well clear of tracks)
    for k_pos in (Vector((-27.5, 0.0, -0.8)), Vector((-24.8, 0.0, 12.8))):
        pb.add_box((k_pos.x, 1.30, k_pos.z), (2.50, 2.60, 2.50), m_stone_trim.name, yaw=tower_yaw)
        pb.add_box((k_pos.x, 1.45, k_pos.z), (2.56, 1.20, 1.80), m_glass.name, yaw=tower_yaw)
        pb.add_box((k_pos.x, 2.70, k_pos.z), (3.15, 0.24, 3.15), m_cream.name, yaw=tower_yaw)
        pb.add_box((k_pos.x, 2.94, k_pos.z), (2.20, 0.26, 2.20), m_stone_trim.name, yaw=tower_yaw)

    pb.build_object(col, bevel_width=0.012, bevel_segments=1, auto_smooth_deg=38.0)

    out_path = OUTPUT_DIR / "raml_station_terminal.glb"
    tris, bmin, bmax = export_glb(out_path)
    print(f"[EXPORT] {out_path.name}: {out_path.stat().st_size:,} bytes | {tris:,} tris | bounds min={bmin} max={bmax}")
    return out_path


# ---------------------------------------------------------------------------
# 3. El Azarita Station Waiting Shelter (azarita_station_shelter.glb)
# ---------------------------------------------------------------------------

def build_azarita_station_shelter() -> Path:
    col = reset_scene()

    m_cream = make_material("AzaritaCreamSteel", "#EDE3D2", roughness=0.45, metallic=0.35)
    m_blue = make_material("AzaritaRamlBlue", "#1F3A6D", roughness=0.42, metallic=0.25)
    m_sky = make_material("AzaritaCanopySky", "#3D85B2", roughness=0.38, metallic=0.20)
    m_iron = make_material("AzaritaWroughtIron", "#232528", roughness=0.45, metallic=0.80)
    m_wood = make_material("AzaritaBenchWood", "#7A4F33", roughness=0.68)
    m_glass = make_material("AzaritaGlassDark", "#1D2B36", roughness=0.08, metallic=0.15)
    m_light = make_material(
        "AzaritaCanopyLight",
        "#FFF6E5",
        roughness=0.25,
        emission_hex="#FFE7BA",
        emission_strength=2.2,
    )
    m_route = make_material(
        "AzaritaRouteBoardGlow",
        "#EBF4FF",
        roughness=0.25,
        emission_hex="#D2E8FF",
        emission_strength=1.8,
    )

    mats = [m_cream, m_blue, m_sky, m_iron, m_wood, m_glass, m_light, m_route]
    pb = PartBuilder("AzaritaStationShelter", mats)

    # Sits on Qibly platform at y_base = 0.32 m, x in [-6.1..6.1], z in [+2.36..+4.32]
    yb = 0.32

    # Structural steel stanchions (x = -5.6, -2.8, 0.0, 2.8, 5.6)
    for px in (-5.6, -2.8, 0.0, 2.8, 5.6):
        # Rear column (z=4.08) + base flange
        pb.add_box((px, yb + 0.03, 4.08), (0.26, 0.06, 0.26), m_iron.name)
        pb.add_cylinder((px, yb + 0.04, 4.08), (px, yb + 2.80, 4.08), 0.075, 0.070, 12, m_cream.name)
        # Front column (z=2.60) + base flange
        pb.add_box((px, yb + 0.03, 2.60), (0.22, 0.06, 0.22), m_iron.name)
        pb.add_cylinder((px, yb + 0.04, 2.60), (px, yb + 2.76, 2.60), 0.065, 0.060, 12, m_cream.name)
        # Steel canopy cross-rib tucked cleanly under curved roof skin
        pb.add_box((px, yb + 2.74, 3.34), (0.10, 0.14, 1.82), m_cream.name)
        pb.add_box((px, yb + 2.86, 3.34), (0.08, 0.12, 1.25), m_blue.name)

    # Rear windbreak wall: Raml-blue lower dado (0..1.05 m) + glass panels (1.05..2.58 m)
    pb.add_box((0.0, yb + 0.54, 4.08), (11.35, 1.00, 0.14), m_blue.name)
    pb.add_box((0.0, yb + 1.08, 4.08), (11.40, 0.08, 0.18), m_cream.name)
    for bx in (-4.2, -1.4, 1.4, 4.2):
        # Recessed dark reflective glass panel inside steel frame
        pb.add_box((bx, yb + 1.86, 4.08), (2.62, 1.46, 0.04), m_glass.name)
        pb.add_box((bx, yb + 2.62, 4.08), (2.70, 0.08, 0.14), m_cream.name)

    # Rear wrought-iron guardrail along z = 4.24
    pb.add_box((0.0, yb + 1.02, 4.24), (12.20, 0.06, 0.08), m_iron.name)
    pb.add_box((0.0, yb + 0.14, 4.24), (12.20, 0.05, 0.06), m_iron.name)
    for gx_i in range(-24, 25):
        pb.add_cylinder((gx_i * 0.25, yb + 0.02, 4.24), (gx_i * 0.25, yb + 1.02, 4.24), 0.018, 0.018, 6, m_iron.name)

    # Curved/pitched steel-and-glass passenger canopy (y = yb+2.76..yb+3.38)
    segs = 8
    hw = 0.98
    canopy_pts = []
    for i in range(segs + 1):
        u = (i / segs) * 2.0 - 1.0
        canopy_pts.append((u * hw, yb + 2.84 + 0.48 * (1.0 - u * u)))
    for i in range(segs, -1, -1):
        u = (i / segs) * 2.0 - 1.0
        canopy_pts.append((u * hw, yb + 2.76 + 0.46 * (1.0 - u * u)))
    pb.add_extruded_profile_z(canopy_pts, -6.10, 6.10, (0.0, 0.0, 3.34), math.pi * 0.5, m_sky.name, smooth=True)
    # Central translucent tinted glass skylight strip along canopy crown
    pb.add_box((0.0, yb + 3.28, 3.34), (11.80, 0.06, 0.72), m_glass.name)
    # Bold Raml-blue fascia band & cream trim along front eave (z = 2.38)
    pb.add_box((0.0, yb + 2.82, 2.38), (12.24, 0.24, 0.10), m_blue.name)
    pb.add_box((0.0, yb + 2.95, 2.37), (12.26, 0.05, 0.12), m_cream.name)
    # Under-canopy linear luminaire
    pb.add_box((0.0, yb + 2.74, 3.34), (10.60, 0.06, 0.24), m_light.name)
    # Front station fascia sign board (3.40 x 0.65 at z = 2.32)
    pb.add_box((0.0, yb + 3.06, 2.32), (3.42, 0.66, 0.10), m_blue.name)
    pb.add_box((0.0, yb + 3.06, 2.26), (3.24, 0.50, 0.04), m_route.name)

    # Two detailed wooden-slat & cast-iron waiting benches (x = -2.8, +2.8, z = 3.55)
    for bx in (-2.8, 2.8):
        for lx in (-1.08, 0.0, 1.08):
            pb.add_box((bx + lx, yb + 0.23, 3.55), (0.07, 0.46, 0.48), m_iron.name)
            pb.add_box((bx + lx, yb + 0.54, 3.55), (0.06, 0.18, 0.44), m_iron.name)
            pb.add_box((bx + lx, yb + 0.72, 3.80), (0.07, 0.56, 0.08), m_iron.name)
        for sz_off in (-0.18, -0.06, 0.06, 0.18):
            pb.add_box((bx, yb + 0.48, 3.55 + sz_off), (2.46, 0.04, 0.09), m_wood.name)
        for sy_off in (0.62, 0.74, 0.86, 0.98):
            pb.add_box((bx, yb + sy_off, 3.77), (2.46, 0.08, 0.04), m_wood.name)

    # Illuminated route board / station totem at x = -6.25, z = 3.40
    pb.add_box((-6.25, yb + 0.03, 3.40), (0.28, 0.06, 0.28), m_iron.name)
    pb.add_cylinder((-6.25, yb + 0.04, 3.40), (-6.25, yb + 2.52, 3.40), 0.06, 0.055, 12, m_iron.name)
    # Illuminated route map cabinet (y = yb+1.05..yb+2.05)
    pb.add_box((-6.25, yb + 1.55, 3.40), (0.14, 0.98, 1.15), m_blue.name)
    pb.add_box((-6.25, yb + 1.55, 3.40), (0.155, 0.88, 1.05), m_glass.name)
    pb.add_box((-6.25, yb + 1.55, 3.40), (0.170, 0.78, 0.95), m_route.name)
    # Top station totem header sign
    pb.add_box((-6.25, yb + 2.32, 3.40), (0.12, 0.48, 1.80), m_blue.name)
    pb.add_box((-6.25, yb + 2.32, 3.40), (0.14, 0.36, 1.66), m_route.name)

    pb.build_object(col, bevel_width=0.008, bevel_segments=2, auto_smooth_deg=38.0)

    out_path = OUTPUT_DIR / "azarita_station_shelter.glb"
    tris, bmin, bmax = export_glb(out_path)
    print(f"[EXPORT] {out_path.name}: {out_path.stat().st_size:,} bytes | {tris:,} tris | bounds min={bmin} max={bmax}")
    return out_path


# ---------------------------------------------------------------------------
# 4. Historic 2-Car Articulated Alexandria Raml Blue Tram (blue_raml_tram.glb)
# ---------------------------------------------------------------------------

def _add_bogie(
    pb: PartBuilder,
    z_center: float,
    m_iron: str,
    m_steel: str,
    m_blue: str,
) -> None:
    """Adds a 1.435 m gauge tram bogie with flanged wheels resting at Y=0.000."""
    wheel_r = 0.340
    flange_r = 0.356
    half_gauge = 0.7175  # 1.435 m standard gauge

    for dz in (-0.95, 0.95):
        az = z_center + dz
        # Steel axle shaft
        pb.add_cylinder((-0.82, wheel_r, az), (0.82, wheel_r, az), 0.065, 0.065, 12, m_iron)
        for side in (-1.0, 1.0):
            wx = side * half_gauge
            # Wheel tread (turned steel)
            pb.add_cylinder((wx - 0.055, wheel_r, az), (wx + 0.055, wheel_r, az), wheel_r, wheel_r, 24, m_steel)
            # Inner wheel flange (resting on inside of railhead)
            fx = side * (half_gauge - 0.058)
            pb.add_cylinder((fx - 0.015, wheel_r, az), (fx + 0.015, wheel_r, az), flange_r, flange_r, 24, m_steel)
            # Wheel hub
            pb.add_cylinder((wx - 0.085, wheel_r, az), (wx + 0.085, wheel_r, az), 0.13, 0.13, 16, m_iron)
            # Axlebox & primary coil spring
            pb.add_box((side * 0.92, wheel_r + 0.04, az), (0.18, 0.22, 0.26), m_iron)
            pb.add_cylinder((side * 0.92, wheel_r + 0.15, az), (side * 0.92, wheel_r + 0.32, az), 0.07, 0.07, 10, m_blue)

    # Bogie sideframe beams, bolster & magnetic track brake
    for side in (-1.0, 1.0):
        pb.add_box((side * 0.92, 0.48, z_center), (0.14, 0.16, 2.38), m_iron)
        pb.add_box((side * 0.72, 0.08, z_center), (0.10, 0.08, 0.90), m_iron)
    pb.add_box((0.0, 0.52, z_center), (1.92, 0.18, 0.42), m_iron)


def _add_tram_car_section(
    pb: PartBuilder,
    z_inner: float,
    z_outer: float,
    is_front: bool,
    m_cream: str,
    m_blue: str,
    m_iron: str,
    m_steel: str,
    m_glass: str,
    m_head: str,
    m_tail: str,
    m_roll: str,
) -> None:
    """
    Builds one half of the 2-car articulated tram from z_inner (near articulation) to z_outer (±11.0).
    """
    sign = 1.0 if is_front else -1.0
    z_nose_base = z_outer - sign * 0.95  # Straight body ends 0.95 m before tip
    z_mid = (z_inner + z_nose_base) * 0.5
    body_len = abs(z_nose_base - z_inner)
    hw = 1.23  # 2.46 m carbody width

    # Underbody skirt & equipment boxes (y=0.40..0.72)
    pb.add_box((0.0, 0.62, z_mid), (2.40, 0.20, body_len), m_iron)
    pb.add_box((0.0, 0.46, z_mid), (1.55, 0.26, body_len * 0.55), m_iron)

    # Lower Raml-blue body (y=0.72..1.72) & cream pinstripe (y=1.12..1.19) & belt rail (y=1.70..1.76)
    pb.add_box((0.0, 1.22, z_mid), (2.46, 1.00, body_len), m_blue)
    pb.add_box((0.0, 1.155, z_mid), (2.48, 0.07, body_len), m_cream)
    pb.add_box((0.0, 1.73, z_mid), (2.485, 0.07, body_len), m_cream)

    # Recessed upper body window wall (inner core x=±1.18, y=1.76..3.16)
    pb.add_box((0.0, 2.46, z_mid), (2.36, 1.40, body_len), m_cream)
    # Recessed dark reflective glass strip on both sides (x=±1.195)
    pb.add_box((0.0, 2.26, z_mid), (2.40, 0.90, body_len - 0.16), m_glass)
    # Outer cream upper header & lower sill framing window recesses
    pb.add_box((0.0, 2.94, z_mid), (2.46, 0.44, body_len), m_cream)
    pb.add_box((0.0, 1.79, z_mid), (2.46, 0.06, body_len), m_cream)
    # Raml-blue roof drip rail (y=3.16..3.24)
    pb.add_box((0.0, 3.19, z_mid), (2.48, 0.08, body_len), m_blue)

    # Cambered cream roof (y=3.22..3.46)
    segs = 8
    roof_pts = []
    for i in range(segs + 1):
        u = (i / segs) * 2.0 - 1.0
        roof_pts.append((u * hw, 3.22 + 0.24 * (1.0 - u * u)))
    for i in range(segs, -1, -1):
        u = (i / segs) * 2.0 - 1.0
        roof_pts.append((u * hw, 3.16 + 0.16 * (1.0 - u * u)))
    pb.add_extruded_profile_z(roof_pts, -body_len * 0.5, body_len * 0.5, (0.0, 0.0, z_mid), 0.0, m_cream, smooth=True)

    # Side window pillars, sliding transom bars & double passenger doors
    # Local bay intervals from z_inner toward z_nose_base
    door_zs = [z_inner + sign * 2.65, z_inner + sign * 7.85]
    # Vertical structural pillars every ~1.25 m
    n_pillars = 8
    for pi in range(n_pillars + 1):
        pz = z_inner + sign * (pi * (body_len / n_pillars))
        if any(abs(pz - dz) < 0.72 for dz in door_zs):
            continue
        pb.add_box((hw - 0.02, 2.26, pz), (0.07, 0.94, 0.14), m_cream)
        pb.add_box((-hw + 0.02, 2.26, pz), (0.07, 0.94, 0.14), m_cream)
    # Horizontal sliding-sash transom bars across recessed windows
    for side in (-1.0, 1.0):
        pb.add_box((side * (hw - 0.02), 2.48, z_mid), (0.04, 0.05, body_len - 0.10), m_steel)

    # Double bi-parting passenger doors on both sides
    for dz in door_zs:
        for side in (-1.0, 1.0):
            dx_back = side * (hw - 0.045)
            # Recessed dark door jamb & backing behind door leaves
            pb.add_box((dx_back, 1.72, dz), (0.04, 1.96, 1.32), m_iron)
            for leaf in (-0.31, 0.31):
                pb.add_box((side * (hw - 0.015), 1.32, dz + leaf), (0.045, 1.08, 0.58), m_blue)
                pb.add_box((side * (hw - 0.015), 2.24, dz + leaf), (0.045, 0.76, 0.58), m_cream)
                pb.add_box((side * (hw - 0.005), 2.24, dz + leaf), (0.045, 0.58, 0.42), m_glass)
            # Door threshold step & vertical center seam
            pb.add_box((side * (hw - 0.04), 0.72, dz), (0.14, 0.06, 1.28), m_steel)

    # Rounded front/rear cab nose (from z_nose_base to z_outer)
    nose_len = abs(z_outer - z_nose_base)
    nose_segs = 8
    nose_pts: List[Tuple[float, float]] = []
    # Build smooth 2D XZ planform for nose cap
    for i in range(nose_segs + 1):
        ang = math.pi * (i / nose_segs)  # 0 (+X) -> pi (-X)
        nx = hw * math.cos(ang)
        nz = z_nose_base + sign * nose_len * math.sin(ang)
        nose_pts.append((nx, nz))
    # Extrude lower Raml-blue cab skirt, pinstripe, belt, upper cab, roof cap
    pb.add_extruded_polygon_y(nose_pts, 0.58, 1.72, m_blue, smooth=True)
    # Pinstripe band around nose
    pin_pts = [(x * 1.008, z_nose_base + (z - z_nose_base) * 1.015) for (x, z) in nose_pts]
    pb.add_extruded_polygon_y(pin_pts, 1.12, 1.19, m_cream, smooth=True)
    pb.add_extruded_polygon_y(pin_pts, 1.70, 1.76, m_cream, smooth=True)
    # Upper cab cream shell & recessed windshield wrap
    inner_nose_pts = [(x * 0.96, z_nose_base + (z - z_nose_base) * 0.94) for (x, z) in nose_pts]
    pb.add_extruded_polygon_y(inner_nose_pts, 1.76, 2.74, m_glass, smooth=True)
    pb.add_extruded_polygon_y(nose_pts, 2.72, 3.16, m_cream, smooth=True)
    pb.add_extruded_polygon_y(pin_pts, 3.16, 3.24, m_blue, smooth=True)
    pb.add_extruded_polygon_y(inner_nose_pts, 3.24, 3.42, m_cream, smooth=True)

    # Front/rear windshield corner pillars & center mullion
    for ang_deg in (28.0, 68.0, 112.0, 152.0):
        ang = math.radians(ang_deg)
        px = hw * 0.98 * math.cos(ang)
        pz = z_nose_base + sign * nose_len * 0.97 * math.sin(ang)
        pb.add_box((px, 2.25, pz), (0.09, 0.98, 0.09), m_cream)

    # Anti-climber ribbed bumper & coupler at tip (z = z_outer)
    pb.add_box((0.0, 0.62, z_outer + sign * 0.03), (1.75, 0.20, 0.14), m_iron)
    pb.add_box((0.0, 0.54, z_outer + sign * 0.14), (0.28, 0.14, 0.22), m_iron)

    # Destination rollsign box above windshield (y=2.88..3.10)
    rz = z_outer - sign * 0.08
    pb.add_box((0.0, 2.99, rz), (1.18, 0.24, 0.14), m_iron)
    pb.add_box((0.0, 2.99, rz + sign * 0.06), (1.06, 0.16, 0.04), m_roll)

    # Central headlight & twin taillights
    hz = z_outer + sign * 0.01
    pb.add_cylinder((0.0, 1.15, hz - sign * 0.04), (0.0, 1.15, hz + sign * 0.04), 0.14, 0.14, 16, m_steel)
    pb.add_cylinder((0.0, 1.15, hz), (0.0, 1.15, hz + sign * 0.05), 0.11, 0.11, 16, m_head)
    for tx in (-0.84, 0.84):
        tz = z_nose_base + sign * nose_len * 0.68
        pb.add_cylinder((tx, 0.98, tz - sign * 0.04), (tx, 0.98, tz + sign * 0.04), 0.075, 0.075, 12, m_steel)
        pb.add_cylinder((tx, 0.98, tz), (tx, 0.98, tz + sign * 0.05), 0.058, 0.058, 12, m_tail)


def _add_diamond_pantograph(
    pb: PartBuilder,
    z_center: float,
    y_roof: float,
    y_contact: float,
    m_iron: str,
    m_steel: str,
    m_cream: str,
) -> None:
    """Builds a roof-mounted diamond pantograph from y_roof (3.45 m) to exact y_contact (5.70 m)."""
    # 4 ceramic insulators & base frame
    for ix in (-0.52, 0.52):
        for iz in (-0.58, 0.58):
            pb.add_cylinder((ix, y_roof - 0.03, z_center + iz), (ix, y_roof + 0.11, z_center + iz), 0.055, 0.045, 10, m_cream)
    pb.add_box((0.0, y_roof + 0.14, z_center), (1.12, 0.07, 1.24), m_iron)
    pb.add_box((0.0, y_roof + 0.18, z_center), (0.72, 0.10, 0.24), m_steel)

    # Diamond linkage geometry:
    # Lower pivot at y_low = y_roof + 0.18, z = z_center ± 0.18
    # Knee knuckle at y_mid = (y_low + y_top) * 0.5, z = z_center ± 1.08
    # Top collector base at y_top = y_contact - 0.08, z = z_center ± 0.14
    y_low = y_roof + 0.18
    y_top = y_contact - 0.08
    y_mid = (y_low + y_top) * 0.5
    z_knee = 1.08

    for side_x in (-0.42, 0.42):
        for dir_z in (-1.0, 1.0):
            p_base = (side_x, y_low, z_center + dir_z * 0.16)
            p_knee = (side_x, y_mid, z_center + dir_z * z_knee)
            p_head = (side_x, y_top, z_center + dir_z * 0.12)
            pb.add_cylinder(p_base, p_knee, 0.024, 0.022, 8, m_iron)
            pb.add_cylinder(p_knee, p_head, 0.022, 0.020, 8, m_iron)
            # Knee joint knuckle
            pb.add_cylinder((side_x - 0.03, y_mid, z_center + dir_z * z_knee), (side_x + 0.03, y_mid, z_center + dir_z * z_knee), 0.038, 0.038, 10, m_steel)

    # Crossbars at knees and base
    for dir_z in (-1.0, 1.0):
        pb.add_cylinder((-0.44, y_mid, z_center + dir_z * z_knee), (0.44, y_mid, z_center + dir_z * z_knee), 0.020, 0.020, 8, m_iron)
        pb.add_cylinder((-0.44, y_low, z_center + dir_z * 0.16), (0.44, y_low, z_center + dir_z * 0.16), 0.026, 0.026, 8, m_iron)

    # Collector pan & twin contact shoes reaching EXACTLY y = y_contact (5.700 m)
    pb.add_box((0.0, y_top + 0.02, z_center), (1.10, 0.04, 0.30), m_iron)
    for sz in (-0.09, 0.09):
        # Contact strip top sits at y_contact = 5.700 m
        pb.add_box((0.0, y_contact - 0.015, z_center + sz), (1.28, 0.030, 0.045), m_steel)
        # Upturned collector horns at x = ±0.74
        for sx in (-1.0, 1.0):
            pb.add_cylinder(
                (sx * 0.64, y_contact - 0.015, z_center + sz),
                (sx * 0.80, y_contact - 0.11, z_center + sz),
                0.016,
                0.012,
                8,
                m_steel,
            )


def build_blue_raml_tram() -> Path:
    col = reset_scene()

    m_cream = make_material("TramClassicCream", "#EDE3D2", roughness=0.35, metallic=0.10)
    m_blue = make_material("TramRamlBlue", "#1F3A6D", roughness=0.32, metallic=0.18)
    m_iron = make_material("TramUnderframeIron", "#22252A", roughness=0.52, metallic=0.72)
    m_steel = make_material("TramPolishedSteel", "#9AA3AD", roughness=0.25, metallic=0.90)
    m_rubber = make_material("TramBellowsRubber", "#1D1F22", roughness=0.85, metallic=0.02)
    m_glass = make_material("TramReflectiveGlass", "#15202B", roughness=0.08, metallic=0.18, ior=1.52)
    m_head = make_material(
        "TramHeadlightEmissive",
        "#FFF8E6",
        roughness=0.15,
        emission_hex="#FFF1C2",
        emission_strength=3.5,
    )
    m_tail = make_material(
        "TramTaillightEmissive",
        "#FF2E2E",
        roughness=0.20,
        emission_hex="#FF1E1E",
        emission_strength=2.8,
    )
    m_roll = make_material(
        "TramRollsignEmissive",
        "#FFE6A3",
        roughness=0.25,
        emission_hex="#FFCC66",
        emission_strength=2.0,
    )

    mats = [m_cream, m_blue, m_iron, m_steel, m_rubber, m_glass, m_head, m_tail, m_roll]
    pb = PartBuilder("BlueRamlTram", mats)

    # 3 Bogies (Front +6.8, Center Jacobs 0.0, Rear -6.8) with 1.435 m gauge wheels resting at Y=0.0
    for bz in (-6.80, 0.0, 6.80):
        _add_bogie(pb, bz, m_iron.name, m_steel.name, m_blue.name)

    # Front Car A (z=+0.38..+11.00) & Rear Car B (z=-11.00..-0.38)
    _add_tram_car_section(
        pb, 0.38, 11.00, True,
        m_cream.name, m_blue.name, m_iron.name, m_steel.name, m_glass.name,
        m_head.name, m_tail.name, m_roll.name,
    )
    _add_tram_car_section(
        pb, -0.38, -11.00, False,
        m_cream.name, m_blue.name, m_iron.name, m_steel.name, m_glass.name,
        m_head.name, m_tail.name, m_roll.name,
    )

    # Central Articulation Accordion Bellows (z=-0.42..+0.42)
    for bi in range(7):
        bz = -0.36 + bi * 0.12
        bw = 2.22 if bi % 2 == 0 else 2.12
        bh = 2.66 if bi % 2 == 0 else 2.58
        pb.add_box((0.0, 1.92, bz), (bw, bh, 0.075), m_rubber.name)
    pb.add_box((0.0, 0.56, 0.0), (1.96, 0.12, 0.84), m_iron.name)

    # Rooftop resistor grids & ventilation cowls
    for rz in (-3.2, 2.4):
        pb.add_box((0.0, 3.52, rz), (1.28, 0.18, 1.65), m_iron.name)
    for vz in (-8.2, -5.2, 8.2):
        pb.add_cylinder((0.0, 3.44, vz), (0.0, 3.56, vz), 0.24, 0.26, 12, m_cream.name)

    # Roof-mounted Diamond Pantograph on Car A reaching exact Y = 5.700 m
    _add_diamond_pantograph(pb, z_center=6.00, y_roof=3.45, y_contact=5.700, m_iron=m_iron.name, m_steel=m_steel.name, m_cream=m_cream.name)

    pb.build_object(col, bevel_width=0.008, bevel_segments=2, auto_smooth_deg=38.0)

    out_path = OUTPUT_DIR / "blue_raml_tram.glb"
    tris, bmin, bmax = export_glb(out_path)
    print(f"[EXPORT] {out_path.name}: {out_path.stat().st_size:,} bytes | {tris:,} tris | bounds min={bmin} max={bmax}")
    return out_path


# ---------------------------------------------------------------------------
# Main Entrypoint
# ---------------------------------------------------------------------------

def main() -> None:
    print(f"Building hero GLBs in Blender {bpy.app.version_string} -> {OUTPUT_DIR}")
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    outputs = [
        build_el_qaed_ibrahim_mosque(),
        build_raml_station_terminal(),
        build_azarita_station_shelter(),
        build_blue_raml_tram(),
    ]
    print("All 4 hero GLBs exported successfully:")
    for p in outputs:
        print(f"  - {p.relative_to(REPO_ROOT)} ({p.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
