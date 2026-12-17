r"""
Build and export the 17 modular streetscape prop GLBs for The Alexandria Line.

Run with Blender 5.3+:
    & 'H:\Blender Foundation\Blender 5.3\blender.exe' --background --python tools/blender/build_props.py

All geometry is authored in Godot local space:
    +X = right (outward from building wall for awnings)
    +Y = up
    +Z = forward tangent (-X faces track/roadway for side masts & corridor streetlamps)

Before GLB export (`export_yup=True`), meshes are rotated +90 deg around X so
Blender (X, Y, Z) -> GLB (X, Z, -Y) maps 1:1 back to Godot (gx, gy, gz).
Each GLB contains a single joined Mesh object with applied identity transforms.
"""

from __future__ import annotations

import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "world", "props_glb")

GODOT_TO_BLENDER = Matrix.Rotation(math.pi * 0.5, 4, "X")


# ---------------------------------------------------------------------------
# Color & Material Utilities
# ---------------------------------------------------------------------------

def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(hex_str: str, alpha: float = 1.0) -> tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r = srgb_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def make_material(
    name: str,
    hex_color: str,
    roughness: float = 0.5,
    metallic: float = 0.0,
    emission_hex: str | None = None,
    emission_strength: float = 0.0,
    double_sided: bool = False,
    coat_weight: float = 0.0,
    coat_roughness: float = 0.1,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_backface_culling = not double_sided
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = hex_to_linear_rgba(hex_color)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if "Coat Weight" in bsdf.inputs and coat_weight > 0.0:
            bsdf.inputs["Coat Weight"].default_value = coat_weight
            bsdf.inputs["Coat Roughness"].default_value = coat_roughness
        if emission_hex is not None and emission_strength > 0.0:
            bsdf.inputs["Emission Color"].default_value = hex_to_linear_rgba(emission_hex)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------------------
# BMesh Builders (authored strictly in Godot space: +X right, +Y up, +Z fwd)
# ---------------------------------------------------------------------------

def _assign_faces(faces: list[bmesh.types.BMFace], mat_idx: int, smooth: bool) -> None:
    for f in faces:
        f.material_index = mat_idx
        f.smooth = smooth


def add_box(
    bm: bmesh.types.BMesh,
    center: tuple[float, float, float],
    size: tuple[float, float, float],
    mat_idx: int = 0,
    rot_euler_xyz: tuple[float, float, float] = (0.0, 0.0, 0.0),
    bevel: float = 0.0,
    smooth: bool = False,
) -> None:
    sx, sy, sz = size
    scale_mat = Matrix.Diagonal((sx, sy, sz, 1.0))
    rot_mat = Euler(rot_euler_xyz, "XYZ").to_matrix().to_4x4()
    trans_mat = Matrix.Translation(center)
    xform = trans_mat @ rot_mat @ scale_mat

    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=xform)
    verts = ret["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    _assign_faces(faces, mat_idx, smooth)

    if bevel > 0.0:
        edges = list({e for f in faces for e in f.edges})
        b_ret = bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel,
            offset_type="OFFSET",
            segments=1,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
        new_faces = [f for f in (set(faces) | set(b_ret.get("faces", [])) | set(b_ret.get("verts", []))) if isinstance(f, bmesh.types.BMFace) and f.is_valid]
        _assign_faces(new_faces, mat_idx, smooth)


def _ortho_basis_from_dir(axis_dir: Vector) -> tuple[Vector, Vector, Vector]:
    up = axis_dir.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(up.dot(Vector((0.0, 1.0, 0.0)))) > 0.95 else Vector((0.0, 1.0, 0.0))
    tangent = up.cross(ref).normalized()
    bitangent = up.cross(tangent).normalized()
    return up, tangent, bitangent


def add_tapered_cyl(
    bm: bmesh.types.BMesh,
    p0: tuple[float, float, float],
    p1: tuple[float, float, float],
    r0: float,
    r1: float,
    sides: int = 12,
    mat_idx: int = 0,
    cap_bottom: bool = True,
    cap_top: bool = True,
    smooth: bool = True,
) -> None:
    v0 = Vector(p0)
    v1 = Vector(p1)
    axis = v1 - v0
    if axis.length < 1e-5:
        return
    _, tangent, bitangent = _ortho_basis_from_dir(axis)

    ring0 = []
    ring1 = []
    for i in range(sides):
        ang = (2.0 * math.pi * i) / sides
        d = tangent * math.cos(ang) + bitangent * math.sin(ang)
        ring0.append(bm.verts.new(v0 + d * r0))
        ring1.append(bm.verts.new(v1 + d * r1))

    side_faces = []
    for i in range(sides):
        ni = (i + 1) % sides
        f = bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
        side_faces.append(f)
    _assign_faces(side_faces, mat_idx, smooth)

    cap_faces = []
    if cap_bottom and r0 > 1e-5:
        cap_faces.append(bm.faces.new(list(reversed(ring0))))
    if cap_top and r1 > 1e-5:
        cap_faces.append(bm.faces.new(ring1))
    _assign_faces(cap_faces, mat_idx, False)


def add_lathe_profile(
    bm: bmesh.types.BMesh,
    profile_yr: list[tuple[float, float]],
    center: tuple[float, float, float] = (0.0, 0.0, 0.0),
    axis: str = "Y",
    sides: int = 16,
    mat_idx: int = 0,
    smooth: bool = True,
    cap_bottom: bool = True,
    cap_top: bool = True,
) -> None:
    cx, cy, cz = center
    rings: list[list[bmesh.types.BMVert]] = []
    for h_val, rad in profile_yr:
        ring = []
        r = max(rad, 1e-4)
        for i in range(sides):
            ang = (2.0 * math.pi * i) / sides
            ca = math.cos(ang) * r
            sa = math.sin(ang) * r
            if axis == "Y":
                pos = (cx + ca, cy + h_val, cz + sa)
            elif axis == "X":
                pos = (cx + h_val, cy + ca, cz + sa)
            else:
                pos = (cx + ca, cy + sa, cz + h_val)
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    side_faces = []
    for j in range(len(rings) - 1):
        r_a = rings[j]
        r_b = rings[j + 1]
        for i in range(sides):
            ni = (i + 1) % sides
            side_faces.append(bm.faces.new((r_a[i], r_a[ni], r_b[ni], r_b[i])))
    _assign_faces(side_faces, mat_idx, smooth)

    cap_faces = []
    if cap_bottom and profile_yr[0][1] > 1e-4:
        cap_faces.append(bm.faces.new(list(reversed(rings[0]))))
    if cap_top and profile_yr[-1][1] > 1e-4:
        cap_faces.append(bm.faces.new(rings[-1]))
    _assign_faces(cap_faces, mat_idx, False)


def add_tube_path(
    bm: bmesh.types.BMesh,
    points: list[tuple[float, float, float]],
    radii: float | list[float],
    sides: int = 8,
    mat_idx: int = 0,
    smooth: bool = True,
    cap_ends: bool = True,
) -> None:
    n = len(points)
    if n < 2:
        return
    r_list = [radii] * n if isinstance(radii, (int, float)) else radii
    vecs = [Vector(p) for p in points]

    rings: list[list[bmesh.types.BMVert]] = []
    prev_tan: Vector | None = None
    prev_bit: Vector | None = None

    for idx in range(n):
        if idx == 0:
            fwd = (vecs[1] - vecs[0]).normalized()
        elif idx == n - 1:
            fwd = (vecs[-1] - vecs[-2]).normalized()
        else:
            d1 = (vecs[idx] - vecs[idx - 1]).normalized()
            d2 = (vecs[idx + 1] - vecs[idx]).normalized()
            fwd = (d1 + d2)
            fwd = fwd.normalized() if fwd.length > 1e-5 else d2

        if prev_tan is None:
            _, tan, bit = _ortho_basis_from_dir(fwd)
        else:
            # Parallel transport to avoid twist
            tan = prev_tan - fwd * prev_tan.dot(fwd)
            if tan.length < 1e-5:
                _, tan, bit = _ortho_basis_from_dir(fwd)
            else:
                tan.normalize()
                bit = fwd.cross(tan).normalized()
        prev_tan = tan
        prev_bit = bit

        ring = []
        rad = r_list[idx]
        for i in range(sides):
            ang = (2.0 * math.pi * i) / sides
            offset = tan * (math.cos(ang) * rad) + bit * (math.sin(ang) * rad)
            ring.append(bm.verts.new(vecs[idx] + offset))
        rings.append(ring)

    side_faces = []
    for j in range(n - 1):
        r_a = rings[j]
        r_b = rings[j + 1]
        for i in range(sides):
            ni = (i + 1) % sides
            side_faces.append(bm.faces.new((r_a[i], r_a[ni], r_b[ni], r_b[i])))
    _assign_faces(side_faces, mat_idx, smooth)

    if cap_ends:
        cap_faces = [bm.faces.new(list(reversed(rings[0]))), bm.faces.new(rings[-1])]
        _assign_faces(cap_faces, mat_idx, False)


def add_quad(
    bm: bmesh.types.BMesh,
    p0: tuple[float, float, float],
    p1: tuple[float, float, float],
    p2: tuple[float, float, float],
    p3: tuple[float, float, float],
    mat_idx: int = 0,
    smooth: bool = False,
) -> None:
    verts = [bm.verts.new(p) for p in (p0, p1, p2, p3)]
    f = bm.faces.new(verts)
    f.material_index = mat_idx
    f.smooth = smooth


def add_tri(
    bm: bmesh.types.BMesh,
    p0: tuple[float, float, float],
    p1: tuple[float, float, float],
    p2: tuple[float, float, float],
    mat_idx: int = 0,
    smooth: bool = False,
) -> None:
    verts = [bm.verts.new(p) for p in (p0, p1, p2)]
    f = bm.faces.new(verts)
    f.material_index = mat_idx
    f.smooth = smooth


def add_lofted_rings(
    bm: bmesh.types.BMesh,
    rings_xyz: list[list[tuple[float, float, float]]],
    mat_idx: int = 0,
    smooth: bool = True,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    bm_rings = [[bm.verts.new(pt) for pt in ring] for ring in rings_xyz]
    count = len(bm_rings[0])
    side_faces = []
    for j in range(len(bm_rings) - 1):
        ra = bm_rings[j]
        rb = bm_rings[j + 1]
        for i in range(count):
            ni = (i + 1) % count
            side_faces.append(bm.faces.new((ra[i], ra[ni], rb[ni], rb[i])))
    _assign_faces(side_faces, mat_idx, smooth)

    caps = []
    if cap_start:
        caps.append(bm.faces.new(list(reversed(bm_rings[0]))))
    if cap_end:
        caps.append(bm.faces.new(bm_rings[-1]))
    _assign_faces(caps, mat_idx, False)


def finalize_and_export(
    prop_name: str,
    bm: bmesh.types.BMesh,
    materials: list[bpy.types.Material],
    recalc_normals: bool = True,
) -> str:
    bmesh.ops.transform(bm, matrix=GODOT_TO_BLENDER, verts=bm.verts)
    if recalc_normals and len(bm.faces) > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(prop_name)
    bm.to_mesh(mesh)
    bm.free()

    for m in materials:
        mesh.materials.append(m)

    obj = bpy.data.objects.new(prop_name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, f"{prop_name}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
        export_apply=True,
    )
    return out_path


# ---------------------------------------------------------------------------
# Individual Prop Builders
# ---------------------------------------------------------------------------

def build_sedan(is_taxi: bool) -> None:
    reset_scene()
    name = "parked_car_taxi" if is_taxi else "parked_car_sedan"

    if is_taxi:
        m_lower = make_material("TaxiBlack", "#1B1D22", roughness=0.28, metallic=0.18, coat_weight=0.55)
        m_upper = make_material("TaxiYellow", "#E6A81C", roughness=0.26, metallic=0.12, coat_weight=0.55)
        mats = [m_lower, m_upper]
        idx_lower, idx_upper = 0, 1
    else:
        m_lower = make_material("SedanPaint", "#D5D0C5", roughness=0.28, metallic=0.28, coat_weight=0.55)
        mats = [m_lower]
        idx_lower, idx_upper = 0, 0

    m_glass = make_material("CarGlass", "#1C2733", roughness=0.06, metallic=0.42, coat_weight=0.8)
    m_trim = make_material("CarTrimBlack", "#1D1E22", roughness=0.68, metallic=0.10)
    m_tire = make_material("TireRubber", "#17181B", roughness=0.88, metallic=0.0)
    m_rim = make_material("AlloyRim", "#B4BAC2", roughness=0.28, metallic=0.82)
    m_head = make_material(
        "Headlight",
        "#F5EFE0",
        roughness=0.15,
        metallic=0.0,
        emission_hex="#FFF4D6",
        emission_strength=1.4,
    )
    m_tail = make_material(
        "Taillight",
        "#A61C1C",
        roughness=0.22,
        metallic=0.0,
        emission_hex="#D92626",
        emission_strength=0.9,
    )

    idx_glass = len(mats); mats.append(m_glass)
    idx_trim = len(mats); mats.append(m_trim)
    idx_tire = len(mats); mats.append(m_tire)
    idx_rim = len(mats); mats.append(m_rim)
    idx_head = len(mats); mats.append(m_head)
    idx_tail = len(mats); mats.append(m_tail)

    if is_taxi:
        m_sign = make_material(
            "TaxiSignGlow",
            "#F5B83D",
            roughness=0.25,
            emission_hex="#FFB833",
            emission_strength=2.2,
        )
        idx_sign = len(mats)
        mats.append(m_sign)

    bm = bmesh.new()

    # 1. Sculpted lower sedan body shell (4.24 m long along Z, 1.72 m wide along X)
    # Cross-section ring: 8 points CCW in XY (looking along +Z)
    def body_ring(z: float, hw_bot: float, hw_mid: float, hw_top: float, y_bot: float, y_mid: float, y_top: float) -> list[tuple[float, float, float]]:
        return [
            (-hw_bot, y_bot, z),
            (hw_bot, y_bot, z),
            (hw_mid, y_mid, z),
            (hw_top, y_top - 0.04, z),
            (hw_top - 0.06, y_top, z),
            (-(hw_top - 0.06), y_top, z),
            (-hw_top, y_top - 0.04, z),
            (-hw_mid, y_mid, z),
        ]

    lower_rings = [
        body_ring(-2.11, 0.72, 0.80, 0.75, 0.25, 0.44, 0.72),  # Rear tail
        body_ring(-1.95, 0.78, 0.85, 0.80, 0.22, 0.44, 0.79),  # Rear deck edge
        body_ring(-1.26, 0.81, 0.86, 0.81, 0.21, 0.45, 0.81),  # Trunk / C-pillar base
        body_ring(0.84, 0.81, 0.86, 0.81, 0.21, 0.45, 0.80),   # A-pillar / cowl
        body_ring(1.55, 0.80, 0.85, 0.79, 0.22, 0.44, 0.74),   # Mid hood
        body_ring(1.98, 0.76, 0.82, 0.76, 0.23, 0.42, 0.65),   # Nose curve
        body_ring(2.11, 0.70, 0.77, 0.70, 0.25, 0.40, 0.56),   # Front grille face
    ]
    add_lofted_rings(bm, lower_rings, mat_idx=idx_lower, smooth=True)

    # Taxi characteristic yellow upper shoulder beltline & hood/trunk panels (cleanly proud of body)
    if is_taxi:
        add_box(bm, (0.0, 0.77, -0.22), (1.65, 0.07, 2.24), mat_idx=idx_upper, bevel=0.012, smooth=True)
        # Yellow hood center bonnet (sloped cleanly above body hood from y=0.80@z=0.88 to y=0.66@z=1.96)
        add_lofted_rings(
            bm,
            [
                [(-0.62, 0.78, 0.88), (0.62, 0.78, 0.88), (0.58, 0.822, 0.88), (-0.58, 0.822, 0.88)],
                [(-0.62, 0.72, 1.54), (0.62, 0.72, 1.54), (0.58, 0.762, 1.54), (-0.58, 0.762, 1.54)],
                [(-0.56, 0.63, 1.97), (0.56, 0.63, 1.97), (0.52, 0.672, 1.97), (-0.52, 0.672, 1.97)],
            ],
            mat_idx=idx_upper,
            smooth=True,
        )
        # Yellow trunk deck lid
        add_lofted_rings(
            bm,
            [
                [(-0.64, 0.77, -1.94), (0.64, 0.77, -1.94), (0.60, 0.812, -1.94), (-0.60, 0.812, -1.94)],
                [(-0.66, 0.79, -1.28), (0.66, 0.79, -1.28), (0.62, 0.832, -1.28), (-0.62, 0.832, -1.28)],
            ],
            mat_idx=idx_upper,
            smooth=True,
        )
    else:
        # Subtle side protective rub strip on regular sedan
        add_box(bm, (-0.855, 0.46, 0.0), (0.03, 0.045, 2.05), mat_idx=idx_trim, bevel=0.006)
        add_box(bm, (0.855, 0.46, 0.0), (0.03, 0.045, 2.05), mat_idx=idx_trim, bevel=0.006)

    # 2. Greenhouse / Cabin (raked windshield + roof + rear glass + pillars)
    # Recessed glass core
    def cabin_ring(z0: float, z1: float, y: float, hw: float) -> list[tuple[float, float, float]]:
        return [
            (-hw, y, z0),
            (hw, y, z0),
            (hw, y, z1),
            (-hw, y, z1),
        ]

    glass_rings = [
        cabin_ring(-1.32, 0.90, 0.78, 0.73),
        cabin_ring(-0.82, 0.34, 1.33, 0.61),
    ]
    add_lofted_rings(bm, glass_rings, mat_idx=idx_glass, smooth=False, cap_start=False, cap_end=True)

    # Roof cap above glass
    roof_rings = [
        cabin_ring(-0.84, 0.36, 1.32, 0.64),
        cabin_ring(-0.78, 0.30, 1.41, 0.60),
        cabin_ring(-0.72, 0.24, 1.43, 0.56),
    ]
    add_lofted_rings(bm, roof_rings, mat_idx=idx_upper, smooth=True, cap_start=True, cap_end=True)

    # A-pillars, B-pillars, C-pillars framing the recessed glass
    for sx in (-1.0, 1.0):
        # A-pillar (sloped from cowl to roof front)
        add_tube_path(
            bm,
            [(sx * 0.74, 0.79, 0.88), (sx * 0.62, 1.36, 0.33)],
            [0.038, 0.032],
            sides=6,
            mat_idx=idx_upper,
            smooth=False,
        )
        # B-pillar (vertical center door pillar)
        add_tube_path(
            bm,
            [(sx * 0.74, 0.79, -0.18), (sx * 0.63, 1.35, -0.18)],
            [0.042, 0.036],
            sides=6,
            mat_idx=idx_upper,
            smooth=False,
        )
        # C-pillar (sloped rear pillar)
        add_tube_path(
            bm,
            [(sx * 0.74, 0.79, -1.30), (sx * 0.62, 1.36, -0.80)],
            [0.055, 0.045],
            sides=6,
            mat_idx=idx_upper,
            smooth=False,
        )
        # Side roof drip rail
        add_tube_path(
            bm,
            [(sx * 0.62, 1.35, 0.33), (sx * 0.62, 1.35, -0.80)],
            [0.026, 0.026],
            sides=6,
            mat_idx=idx_upper,
            smooth=False,
        )

    # 3. Wheel wells, flared arches, and 4 spoked wheels
    for sx in (-1.0, 1.0):
        for sz in (-1.32, 1.32):
            # Dark wheel-well backing cylinder (kept cleanly above y=0.0)
            add_tapered_cyl(
                bm,
                (sx * 0.60, 0.34, sz),
                (sx * 0.858, 0.34, sz),
                0.33,
                0.33,
                sides=14,
                mat_idx=idx_trim,
                smooth=True,
            )
            # Subtle fender arch flare along upper half
            arch_pts = []
            for k in range(7):
                a = math.pi * (k / 6.0)
                arch_pts.append((sx * 0.855, 0.32 + math.sin(a) * 0.36, sz + math.cos(a) * 0.36))
            add_tube_path(bm, arch_pts, 0.032, sides=6, mat_idx=idx_lower, smooth=True)

            # Tire (radius 0.30 m -> touches y=0.0!)
            wx_in = sx * 0.66
            wx_out = sx * 0.865
            add_tapered_cyl(
                bm,
                (wx_in, 0.30, sz),
                (wx_out, 0.30, sz),
                0.30,
                0.30,
                sides=16,
                mat_idx=idx_tire,
                smooth=True,
            )
            # Recessed inner brake-disc backing + outer rim lip + 5 crisp spokes
            add_tapered_cyl(
                bm,
                (sx * 0.76, 0.30, sz),
                (wx_out - sx * 0.012, 0.30, sz),
                0.185,
                0.185,
                sides=12,
                mat_idx=idx_trim,
                smooth=True,
            )
            add_tapered_cyl(
                bm,
                (wx_out - sx * 0.008, 0.30, sz),
                (wx_out + sx * 0.004, 0.30, sz),
                0.048,
                0.045,
                sides=10,
                mat_idx=idx_rim,
                smooth=True,
            )
            for sp in range(5):
                ang = (2.0 * math.pi * sp) / 5.0
                sy_sp = 0.30 + math.sin(ang) * 0.105
                sz_sp = sz + math.cos(ang) * 0.105
                add_box(
                    bm,
                    (wx_out + sx * 0.001, sy_sp, sz_sp),
                    (0.014, 0.030, 0.145),
                    mat_idx=idx_rim,
                    rot_euler_xyz=(ang, 0.0, 0.0),
                )

    # 4. Bumpers, radiator grille, side mirrors, headlights, taillights, taxi roof sign
    add_box(bm, (0.0, 0.29, 2.13), (1.70, 0.14, 0.11), mat_idx=idx_trim, bevel=0.025, smooth=True)
    add_box(bm, (0.0, 0.29, -2.13), (1.70, 0.14, 0.11), mat_idx=idx_trim, bevel=0.025, smooth=True)
    # Front grille
    add_box(bm, (0.0, 0.49, 2.11), (0.68, 0.14, 0.04), mat_idx=idx_trim, bevel=0.008)
    add_box(bm, (0.0, 0.50, 2.13), (0.62, 0.025, 0.02), mat_idx=idx_rim)
    # Side mirrors
    for sx in (-1.0, 1.0):
        add_box(bm, (sx * 0.87, 0.84, 0.58), (0.14, 0.09, 0.10), mat_idx=idx_trim if is_taxi else idx_upper, bevel=0.015, smooth=True)
    # Headlights (+Z)
    for sx in (-0.58, 0.58):
        add_box(bm, (sx, 0.50, 2.10), (0.28, 0.12, 0.06), mat_idx=idx_head, bevel=0.012, smooth=True)
    # Taillights (-Z)
    for sx in (-0.58, 0.58):
        add_box(bm, (sx, 0.56, -2.10), (0.30, 0.12, 0.05), mat_idx=idx_tail, bevel=0.012, smooth=True)

    if is_taxi:
        # Roof TAXI sign lightbox cleanly seated on black mounting plinth
        add_box(bm, (0.0, 1.44, 0.02), (0.46, 0.03, 0.18), mat_idx=idx_trim, bevel=0.005)
        add_box(bm, (0.0, 1.50, 0.02), (0.42, 0.10, 0.14), mat_idx=idx_sign, bevel=0.015, smooth=True)

    finalize_and_export(name, bm, mats)


def build_date_palm() -> None:
    reset_scene()
    m_bark = make_material("PalmBark", "#6E523A", roughness=0.92, metallic=0.0)
    m_crown = make_material("PalmCrownFiber", "#4B3828", roughness=0.95, metallic=0.0)
    m_frond_dark = make_material("PalmFrondDark", "#3A642E", roughness=0.70, metallic=0.0, double_sided=True)
    m_frond_light = make_material("PalmFrondSun", "#4D7D39", roughness=0.64, metallic=0.0, double_sided=True)
    mats = [m_bark, m_crown, m_frond_dark, m_frond_light]

    bm = bmesh.new()

    # Gently curved segmented trunk (12.5 m tall) with flared petiole leaf-scar rings
    # Keep flat root collar strictly vertical at y=0.0 so min_y == 0.000
    t_collar = 0.55 / 12.5
    p_collar = (
        math.sin(t_collar * math.pi * 0.75) * 0.65,
        0.55,
        (1.0 - math.cos(t_collar * math.pi * 0.5)) * 0.25,
    )
    add_tapered_cyl(bm, (p_collar[0], 0.0, p_collar[2]), p_collar, 0.38, 0.37, sides=8, mat_idx=0, cap_bottom=True, cap_top=False, smooth=False)
    ring_count = 22
    total_h = 12.5
    for i in range(ring_count):
        t0 = max(i / ring_count, 0.55 / total_h if i == 0 else i / ring_count)
        t1 = (i + 1) / ring_count
        p0 = (
            math.sin(t0 * math.pi * 0.75) * 0.65,
            t0 * total_h,
            (1.0 - math.cos(t0 * math.pi * 0.5)) * 0.25,
        )
        p1 = (
            math.sin(t1 * math.pi * 0.75) * 0.65,
            t1 * total_h,
            (1.0 - math.cos(t1 * math.pi * 0.5)) * 0.25,
        )
        r_base = 0.37 - (0.37 - 0.20) * t0
        r_flare = (0.37 - (0.37 - 0.20) * t1) * 1.12
        add_tapered_cyl(bm, p0, p1, r_base, r_flare, sides=8, mat_idx=0, cap_bottom=False, cap_top=(i == ring_count - 1), smooth=False)

    crown_pos = Vector((
        math.sin(math.pi * 0.75) * 0.65,
        total_h,
        (1.0 - math.cos(math.pi * 0.5)) * 0.25,
    ))

    # Fibrous crown hub
    add_lathe_profile(
        bm,
        [(-0.42, 0.24), (-0.18, 0.34), (0.10, 0.32), (0.30, 0.18)],
        center=tuple(crown_pos),
        axis="Y",
        sides=10,
        mat_idx=1,
        smooth=True,
    )

    # 16 arched multi-segment pinnate palm fronds in 3 natural tiers
    frond_specs: list[tuple[float, float, float, int]] = []
    # Tier 1: 5 upper ascending fronds
    for k in range(5):
        frond_specs.append((k * (2.0 * math.pi / 5.0) + 0.15, 0.68, 3.25, 3))
    # Tier 2: 6 main arching fronds
    for k in range(6):
        frond_specs.append((k * (2.0 * math.pi / 6.0) + 0.42, 0.38, 3.85, 3 if k % 2 == 0 else 2))
    # Tier 3: 5 lower drooping fronds
    for k in range(5):
        frond_specs.append((k * (2.0 * math.pi / 5.0) + 0.78, 0.08, 3.65, 2))

    for yaw, elev, length, mat_idx in frond_specs:
        fwd = Vector((math.cos(yaw), 0.0, math.sin(yaw)))
        side = Vector((-math.sin(yaw), 0.0, math.cos(yaw)))
        segs = 7
        pts_spine: list[Vector] = []
        for s in range(segs + 1):
            t = s / segs
            h_arc = math.sin(t * math.pi * 0.72) * length * (0.28 + elev * 0.48) - (t * t) * 1.18
            pts_spine.append(crown_pos + fwd * (t * length) + Vector((0.0, h_arc, 0.0)))

        # Woody petiole rib along first 65%
        rib_pts = [tuple(p) for p in pts_spine[:5]]
        add_tube_path(bm, rib_pts, [0.045, 0.034, 0.025, 0.018, 0.010], sides=4, mat_idx=1, smooth=False)

        # Pinnate serrated leaflet pairs along each segment
        for s in range(segs):
            t0 = s / segs
            t1 = (s + 1) / segs
            p0 = pts_spine[s]
            p1 = pts_spine[s + 1]
            pm = p0.lerp(p1, 0.55)
            w_env0 = math.sin(min(max(t0 * 0.92 + 0.08, 0.05), 1.0) * math.pi) * 0.62
            w_env1 = math.sin(min(max(t1 * 0.92 + 0.08, 0.05), 1.0) * math.pi) * 0.62
            w_tip = max(w_env0, w_env1) * 1.08

            droop0 = Vector((0.0, -0.18 * w_env0, 0.0))
            droop_m = Vector((0.0, -0.24 * w_tip, 0.0))
            droop1 = Vector((0.0, -0.18 * w_env1, 0.0))

            # Left pinnate leaflet tooth
            l_base0 = p0 - side * (w_env0 * 0.25)
            l_tip = pm - side * w_tip + droop_m + fwd * 0.12
            l_base1 = p1 - side * (w_env1 * 0.25)
            add_tri(bm, tuple(p0), tuple(l_tip), tuple(p1), mat_idx=mat_idx)
            if s > 0:
                add_tri(bm, tuple(p0), tuple(l_base0 + droop0 * 0.4), tuple(l_tip), mat_idx=mat_idx)

            # Right pinnate leaflet tooth
            r_tip = pm + side * w_tip + droop_m + fwd * 0.12
            r_base0 = p0 + side * (w_env0 * 0.25)
            add_tri(bm, tuple(p0), tuple(p1), tuple(r_tip), mat_idx=mat_idx)
            if s > 0:
                add_tri(bm, tuple(p0), tuple(r_tip), tuple(r_base0 + droop0 * 0.4), mat_idx=mat_idx)

            # Central blade V-web
            add_quad(
                bm,
                tuple(p0 - side * (w_env0 * 0.45) + droop0 * 0.5),
                tuple(p0),
                tuple(p1),
                tuple(p1 - side * (w_env1 * 0.45) + droop1 * 0.5),
                mat_idx=mat_idx,
            )
            add_quad(
                bm,
                tuple(p0),
                tuple(p0 + side * (w_env0 * 0.45) + droop0 * 0.5),
                tuple(p1 + side * (w_env1 * 0.45) + droop1 * 0.5),
                tuple(p1),
                mat_idx=mat_idx,
            )

    finalize_and_export("date_palm", bm, mats, recalc_normals=False)


def build_corniche_double_lantern() -> None:
    reset_scene()
    m_iron = make_material("CornicheCastIron", "#1F2226", roughness=0.45, metallic=0.68)
    m_glow = make_material(
        "CornicheLanternGlow",
        "#F5B242",
        roughness=0.20,
        metallic=0.0,
        emission_hex="#F5A83B",
        emission_strength=2.5,
    )
    mats = [m_iron, m_glow]

    bm = bmesh.new()

    # Ornate stepped cast-iron plinth + fluted shaft (7.55 m tall)
    add_lathe_profile(
        bm,
        [
            (0.00, 0.32),
            (0.14, 0.30),
            (0.18, 0.25),
            (0.50, 0.22),
            (0.55, 0.26),
            (0.60, 0.20),
            (1.15, 0.14),
            (1.22, 0.17),
            (1.28, 0.12),
            (6.38, 0.070),
            (6.45, 0.105),
            (6.52, 0.072),
            (6.72, 0.068),
            (6.82, 0.10),
            (6.92, 0.055),
            (7.52, 0.015),
        ],
        sides=12,
        mat_idx=0,
        smooth=True,
    )

    # Fluted ribs around lower pedestal (0.62 to 1.14 m)
    for k in range(8):
        ang = (2.0 * math.pi * k) / 8.0
        ca, sa = math.cos(ang), math.sin(ang)
        add_tapered_cyl(
            bm,
            (ca * 0.19, 0.62, sa * 0.19),
            (ca * 0.135, 1.14, sa * 0.135),
            0.022,
            0.015,
            sides=6,
            mat_idx=0,
        )

    # Twin curved swan-neck brackets along +/-X with scrolled filigree and glowing bell lanterns
    for s in (-1.0, 1.0):
        arm_pts = [
            (0.0, 6.45, 0.0),
            (s * 0.22, 6.90, 0.0),
            (s * 0.48, 7.22, 0.0),
            (s * 0.78, 7.36, 0.0),
            (s * 1.02, 7.28, 0.0),
            (s * 1.14, 7.04, 0.0),
        ]
        add_tube_path(bm, arm_pts, [0.032, 0.028, 0.026, 0.024, 0.022, 0.022], sides=8, mat_idx=0, smooth=True)

        # Decorative lower scroll C-bracket
        scroll_pts = [
            (s * 0.08, 6.18, 0.0),
            (s * 0.28, 6.32, 0.0),
            (s * 0.45, 6.62, 0.0),
            (s * 0.56, 6.95, 0.0),
            (s * 0.44, 7.18, 0.0),
        ]
        add_tube_path(bm, scroll_pts, 0.015, sides=6, mat_idx=0, smooth=True)

        # Lantern hood + finial (centered at x = s * 1.14, y ~ 6.95)
        cx = s * 1.14
        add_lathe_profile(
            bm,
            [(6.90, 0.20), (6.94, 0.18), (7.02, 0.08), (7.08, 0.03), (7.14, 0.012)],
            center=(cx, 0.0, 0.0),
            sides=12,
            mat_idx=0,
            smooth=True,
        )
        # Glowing lantern globe (y = 6.56 .. 6.90)
        add_lathe_profile(
            bm,
            [(6.56, 0.06), (6.64, 0.13), (6.78, 0.17), (6.90, 0.14)],
            center=(cx, 0.0, 0.0),
            sides=12,
            mat_idx=1,
            smooth=True,
        )
        # Bottom finial tip
        add_tapered_cyl(bm, (cx, 6.56, 0.0), (cx, 6.46, 0.0), 0.055, 0.01, sides=8, mat_idx=0)

    finalize_and_export("corniche_double_lantern", bm, mats)


def build_corridor_streetlamp() -> None:
    reset_scene()
    m_steel = make_material("StreetlampSteel", "#7D8389", roughness=0.48, metallic=0.68)
    m_hood = make_material("LuminaireAlloy", "#5E646B", roughness=0.45, metallic=0.60)
    m_glow = make_material(
        "SodiumLens",
        "#F5B242",
        roughness=0.18,
        metallic=0.0,
        emission_hex="#F5A83B",
        emission_strength=2.5,
    )
    mats = [m_steel, m_hood, m_glow]

    bm = bmesh.new()

    # Base flange + tapered pole shaft (0 to 7.80 m)
    add_lathe_profile(
        bm,
        [
            (0.00, 0.21),
            (0.05, 0.20),
            (0.06, 0.16),
            (0.70, 0.135),
            (0.75, 0.15),
            (0.78, 0.115),
            (7.55, 0.062),
        ],
        sides=12,
        mat_idx=0,
        smooth=True,
    )

    # Curved outreach arm pointing along -X toward roadway/track
    arm_pts = [
        (0.00, 7.50, 0.0),
        (-0.14, 7.82, 0.0),
        (-0.46, 8.15, 0.0),
        (-0.92, 8.38, 0.0),
        (-1.40, 8.49, 0.0),
        (-1.84, 8.51, 0.0),
    ]
    add_tube_path(bm, arm_pts, [0.056, 0.050, 0.044, 0.040, 0.036, 0.034], sides=8, mat_idx=0, smooth=True)

    # Cobra-head luminaire centered around (-2.05, 8.48, 0.0)
    add_box(bm, (-2.06, 8.50, 0.0), (0.58, 0.11, 0.28), mat_idx=1, bevel=0.035, smooth=True)
    add_box(bm, (-1.90, 8.54, 0.0), (0.28, 0.07, 0.22), mat_idx=1, bevel=0.02, smooth=True)
    # Warm glowing recessed sodium lens underneath
    add_box(bm, (-2.08, 8.43, 0.0), (0.42, 0.04, 0.19), mat_idx=2, bevel=0.015, smooth=True)

    finalize_and_export("corridor_streetlamp", bm, mats)


def build_catenary_mast(is_center: bool) -> None:
    reset_scene()
    name = "catenary_mast_center" if is_center else "catenary_mast_side"

    m_steel = make_material("GalvanizedSteel", "#80868C", roughness=0.45, metallic=0.72)
    m_concrete = make_material("PlinthConcrete", "#9C978E", roughness=0.90, metallic=0.0)
    m_iron = make_material("MastDarkIron", "#26292D", roughness=0.52, metallic=0.62)
    m_ceramic = make_material("CeramicInsulator", "#7E4B3C", roughness=0.22, metallic=0.05)
    mats = [m_steel, m_concrete, m_iron, m_ceramic]

    bm = bmesh.new()

    # Concrete plinth (0.0 to 0.45 m)
    add_lathe_profile(
        bm,
        [(0.00, 0.24), (0.40, 0.20), (0.45, 0.18)],
        sides=8,
        mat_idx=1,
        smooth=False,
    )
    # Bolted steel base flange + 4 anchor bolts
    add_tapered_cyl(bm, (0.0, 0.45, 0.0), (0.0, 0.49, 0.0), 0.20, 0.20, sides=8, mat_idx=2, smooth=False)
    for bx, bz in ((-0.14, -0.14), (0.14, -0.14), (0.14, 0.14), (-0.14, 0.14)):
        add_tapered_cyl(bm, (bx, 0.49, bz), (bx, 0.53, bz), 0.018, 0.018, sides=6, mat_idx=2, smooth=False)

    # Tapered tubular steel pole (0.49 to 8.80 m) + finial cap
    base_r = 0.145 if is_center else 0.150
    add_tapered_cyl(bm, (0.0, 0.49, 0.0), (0.0, 8.80, 0.0), base_r, 0.085, sides=10, mat_idx=0, smooth=True)
    add_tapered_cyl(bm, (0.0, 8.80, 0.0), (0.0, 8.95, 0.0), 0.105, 0.022, sides=10, mat_idx=0, smooth=True)

    # Helper to place a 3-shed ribbed ceramic insulator along a segment
    def add_ribbed_insulator(p_start: Vector, p_end: Vector, t_pos: float, length: float = 0.24) -> None:
        d = (p_end - p_start).normalized()
        c = p_start.lerp(p_end, t_pos)
        a = c - d * (length * 0.5)
        b = c + d * (length * 0.5)
        # Core rod + end clamps
        add_tapered_cyl(bm, tuple(a), tuple(b), 0.034, 0.034, sides=8, mat_idx=2, smooth=True)
        # 3 porcelain insulator sheds
        for k in (-0.30, 0.0, 0.30):
            s0 = c + d * (k * length - 0.018)
            s1 = c + d * (k * length + 0.018)
            add_tapered_cyl(bm, tuple(s0), tuple(s1), 0.056, 0.050, sides=10, mat_idx=3, smooth=True)

    if is_center:
        # Twin +/-X cantilevers for double-track spacing (+/-2.01 m)
        for s in (-1.0, 1.0):
            wire_x = s * 2.01
            reach_x = s * 2.05
            up_a = Vector((0.0, 7.65, 0.0))
            up_b = Vector((reach_x, 6.55, 0.0))
            lo_a = Vector((0.0, 5.75, 0.0))
            lo_b = Vector((reach_x, 5.70, 0.0))

            # Mast collar bands
            add_tapered_cyl(bm, (0.0, 7.60, 0.0), (0.0, 7.70, 0.0), 0.115, 0.115, sides=10, mat_idx=2)
            add_tapered_cyl(bm, (0.0, 5.70, 0.0), (0.0, 5.80, 0.0), 0.128, 0.128, sides=10, mat_idx=2)

            # Tubes
            add_tapered_cyl(bm, tuple(up_a), tuple(up_b), 0.028, 0.026, sides=8, mat_idx=0)
            add_tapered_cyl(bm, tuple(lo_a), tuple(lo_b), 0.026, 0.024, sides=8, mat_idx=0)
            add_tapered_cyl(bm, (s * 1.35, 6.90, 0.0), (wire_x, 5.72, 0.0), 0.018, 0.018, sides=6, mat_idx=0)

            # Ribbed ceramic insulators
            add_ribbed_insulator(up_a, up_b, 0.20, 0.26)
            add_ribbed_insulator(lo_a, lo_b, 0.18, 0.24)

            # Wire clamps at exact (wire_x, 6.55, 0) and (wire_x, 5.70, 0)
            add_box(bm, (wire_x, 6.55, 0.0), (0.08, 0.10, 0.12), mat_idx=2, bevel=0.01)
            add_box(bm, (wire_x, 5.70, 0.0), (0.08, 0.08, 0.14), mat_idx=2, bevel=0.01)
    else:
        # Single cantilever on -X side (nominal 2.40 m clearance)
        wire_x = -2.40
        reach_x = -2.45
        up_a = Vector((0.0, 7.75, 0.0))
        up_b = Vector((reach_x, 6.55, 0.0))
        lo_a = Vector((0.0, 5.78, 0.0))
        lo_b = Vector((reach_x, 5.70, 0.0))

        add_tapered_cyl(bm, (0.0, 7.70, 0.0), (0.0, 7.80, 0.0), 0.118, 0.118, sides=10, mat_idx=2)
        add_tapered_cyl(bm, (0.0, 5.73, 0.0), (0.0, 5.83, 0.0), 0.132, 0.132, sides=10, mat_idx=2)

        add_tapered_cyl(bm, tuple(up_a), tuple(up_b), 0.030, 0.028, sides=8, mat_idx=0)
        add_tapered_cyl(bm, tuple(lo_a), tuple(lo_b), 0.028, 0.026, sides=8, mat_idx=0)
        add_tapered_cyl(bm, (-1.60, 6.95, 0.0), (wire_x, 5.72, 0.0), 0.018, 0.018, sides=6, mat_idx=0)

        add_ribbed_insulator(up_a, up_b, 0.18, 0.28)
        add_ribbed_insulator(lo_a, lo_b, 0.16, 0.26)

        add_box(bm, (wire_x, 6.55, 0.0), (0.09, 0.10, 0.14), mat_idx=2, bevel=0.01)
        add_box(bm, (wire_x, 5.70, 0.0), (0.09, 0.08, 0.16), mat_idx=2, bevel=0.01)

    finalize_and_export(name, bm, mats)


def build_concrete_tetrapod() -> None:
    reset_scene()
    m_conc = make_material("TetrapodConcrete", "#9A958C", roughness=0.92, metallic=0.0)
    bm = bmesh.new()

    hub = Vector((0.0, 0.78, 0.0))
    dirs = [
        Vector((0.0, 1.0, 0.0)),
        Vector((0.9428, -0.3333, 0.0)).normalized(),
        Vector((-0.4714, -0.3333, 0.8165)).normalized(),
        Vector((-0.4714, -0.3333, -0.8165)).normalized(),
    ]
    for d in dirs:
        p_collar = hub + d * 0.35
        p_main = hub + d * 1.18
        p_tip = hub + d * 1.28
        add_tapered_cyl(bm, tuple(hub), tuple(p_collar), 0.44, 0.38, sides=8, mat_idx=0, cap_bottom=False, cap_top=False, smooth=False)
        add_tapered_cyl(bm, tuple(p_collar), tuple(p_main), 0.38, 0.26, sides=8, mat_idx=0, cap_bottom=False, cap_top=False, smooth=False)
        add_tapered_cyl(bm, tuple(p_main), tuple(p_tip), 0.26, 0.18, sides=8, mat_idx=0, cap_bottom=False, cap_top=True, smooth=False)

    finalize_and_export("concrete_tetrapod", bm, [m_conc])


def build_corniche_parapet_pier() -> None:
    reset_scene()
    m_stone = make_material("CornicheLimestone", "#B6A593", roughness=0.86, metallic=0.0)
    m_recess = make_material("CornicheLimestoneShadow", "#A49380", roughness=0.90, metallic=0.0)
    bm = bmesh.new()

    # 0.60 m high carved limestone Corniche pier
    add_box(bm, (0.0, 0.06, 0.0), (0.76, 0.12, 0.76), mat_idx=0, bevel=0.015)
    add_box(bm, (0.0, 0.30, 0.0), (0.64, 0.36, 0.64), mat_idx=0, bevel=0.01)
    # Recessed carved panels on all 4 vertical sides
    add_box(bm, (0.0, 0.30, 0.0), (0.66, 0.24, 0.40), mat_idx=1, bevel=0.008)
    add_box(bm, (0.0, 0.30, 0.0), (0.40, 0.24, 0.66), mat_idx=1, bevel=0.008)
    # Molded overhanging coping cap
    add_box(bm, (0.0, 0.52, 0.0), (0.74, 0.08, 0.74), mat_idx=0, bevel=0.015)
    add_box(bm, (0.0, 0.58, 0.0), (0.62, 0.04, 0.62), mat_idx=0, bevel=0.012)

    finalize_and_export("corniche_parapet_pier", bm, [m_stone, m_recess])


def build_bollard() -> None:
    reset_scene()
    m_iron = make_material("BollardIron", "#222428", roughness=0.52, metallic=0.60)
    m_yellow = make_material("BollardHazard", "#E0AD2B", roughness=0.38, metallic=0.05)
    bm = bmesh.new()

    # Turned cast-iron profile (1.00 m tall)
    add_lathe_profile(
        bm,
        [
            (0.00, 0.115),
            (0.05, 0.105),
            (0.07, 0.068),
            (0.18, 0.064),
            (0.21, 0.074),
            (0.24, 0.060),
            (0.76, 0.054),
        ],
        sides=12,
        mat_idx=0,
        smooth=True,
    )
    # Hazard yellow reflective collar band
    add_lathe_profile(
        bm,
        [(0.76, 0.056), (0.86, 0.056)],
        sides=12,
        mat_idx=1,
        smooth=True,
    )
    # Acorn dome finial
    add_lathe_profile(
        bm,
        [(0.86, 0.058), (0.90, 0.064), (0.95, 0.048), (0.99, 0.020), (1.01, 0.006)],
        sides=12,
        mat_idx=0,
        smooth=True,
    )
    # Chain lugs along +/-Z
    add_box(bm, (0.0, 0.71, 0.0), (0.04, 0.04, 0.24), mat_idx=0, bevel=0.006)

    finalize_and_export("bollard", bm, [m_iron, m_yellow])


def build_shopfront_awning() -> None:
    reset_scene()
    m_terra = make_material("AwningTerracotta", "#A84232", roughness=0.85, metallic=0.0, double_sided=True)
    m_cream = make_material("AwningCream", "#EDE3D2", roughness=0.85, metallic=0.0, double_sided=True)
    m_iron = make_material("AwningIron", "#232528", roughness=0.55, metallic=0.60)
    bm = bmesh.new()

    half_w = 1.90
    proj_x = 1.40
    drop_y = -0.58
    stripes = 7

    # Striped canopy panels along Z (projecting outward along +X)
    for i in range(stripes):
        z0 = -half_w + (2.0 * half_w * i) / stripes
        z1 = -half_w + (2.0 * half_w * (i + 1)) / stripes
        mat_idx = 0 if i % 2 == 0 else 1

        # Top sloped canvas with slight mid-ridge crown
        xm = proj_x * 0.5
        ym = drop_y * 0.5 + 0.03
        add_quad(bm, (0.0, 0.0, z0), (0.0, 0.0, z1), (xm, ym, z1), (xm, ym, z0), mat_idx=mat_idx)
        add_quad(bm, (xm, ym, z0), (xm, ym, z1), (proj_x, drop_y, z1), (proj_x, drop_y, z0), mat_idx=mat_idx)

        # Front scalloped valance flap
        add_quad(
            bm,
            (proj_x, drop_y - 0.22, z0),
            (proj_x, drop_y - 0.22, z1),
            (proj_x, drop_y, z1),
            (proj_x, drop_y, z0),
            mat_idx=mat_idx,
        )

    # End gusset panels matching the crowned canopy seam with zero gap
    xm = proj_x * 0.5
    ym = drop_y * 0.5 + 0.03
    add_quad(bm, (0.0, 0.0, -half_w), (xm, ym, -half_w), (proj_x, drop_y, -half_w), (0.0, drop_y, -half_w), mat_idx=0)
    add_quad(bm, (0.0, 0.0, half_w), (0.0, drop_y, half_w), (proj_x, drop_y, half_w), (xm, ym, half_w), mat_idx=0)

    # Wrought-iron front roller bar & wall support arms
    add_tapered_cyl(bm, (proj_x - 0.02, drop_y - 0.02, -half_w), (proj_x - 0.02, drop_y - 0.02, half_w), 0.022, 0.022, sides=6, mat_idx=2)
    for z_arm in (-half_w + 0.12, 0.0, half_w - 0.12):
        add_tapered_cyl(bm, (0.0, drop_y - 0.14, z_arm), (proj_x - 0.06, drop_y - 0.02, z_arm), 0.018, 0.018, sides=6, mat_idx=2)

    finalize_and_export("shopfront_awning", bm, [m_terra, m_cream, m_iron], recalc_normals=False)


def build_rooftop_water_tank() -> None:
    reset_scene()
    m_tank = make_material("WaterTankPoly", "#C8D2D9", roughness=0.45, metallic=0.05)
    m_frame = make_material("TankFrameIron", "#2C3036", roughness=0.62, metallic=0.60)
    m_cap = make_material("TankHatchBlack", "#1D1F22", roughness=0.50, metallic=0.10)
    bm = bmesh.new()

    # 4-legged steel angle cradle (0.0 to 0.60 m) + diagonal braces
    for sx in (-0.42, 0.42):
        for sz in (-0.42, 0.42):
            add_box(bm, (sx, 0.30, sz), (0.055, 0.60, 0.055), mat_idx=1)
    add_box(bm, (0.0, 0.58, 0.0), (0.96, 0.06, 0.96), mat_idx=1, bevel=0.01)
    add_tapered_cyl(bm, (-0.42, 0.08, -0.42), (0.42, 0.54, -0.42), 0.018, 0.018, sides=5, mat_idx=1)
    add_tapered_cyl(bm, (-0.42, 0.08, 0.42), (0.42, 0.54, 0.42), 0.018, 0.018, sides=5, mat_idx=1)

    # Ribbed cylindrical poly tank + domed top (0.60 to 2.04 m)
    add_lathe_profile(
        bm,
        [
            (0.60, 0.56),
            (0.66, 0.58),
            (0.98, 0.58),
            (1.03, 0.605),
            (1.08, 0.58),
            (1.44, 0.58),
            (1.49, 0.605),
            (1.54, 0.58),
            (1.88, 0.58),
            (1.98, 0.46),
            (2.04, 0.24),
        ],
        sides=16,
        mat_idx=0,
        smooth=True,
    )
    # Threaded hatch lid + PVC outlet pipe stub
    add_tapered_cyl(bm, (0.0, 2.04, 0.0), (0.0, 2.12, 0.0), 0.22, 0.21, sides=12, mat_idx=2, smooth=True)
    add_tapered_cyl(bm, (0.56, 0.72, 0.0), (0.72, 0.72, 0.0), 0.032, 0.032, sides=8, mat_idx=2)

    finalize_and_export("rooftop_water_tank", bm, [m_tank, m_frame, m_cap])


def build_rooftop_ac_unit() -> None:
    reset_scene()
    m_body = make_material("ACBodyBeige", "#CFC8BC", roughness=0.62, metallic=0.15)
    m_dark = make_material("ACGrilleDark", "#25282C", roughness=0.55, metallic=0.50)
    m_metal = make_material("ACFanBlade", "#767C82", roughness=0.40, metallic=0.75)
    bm = bmesh.new()

    # Mounting feet
    add_box(bm, (0.0, 0.035, -0.26), (0.36, 0.07, 0.09), mat_idx=1)
    add_box(bm, (0.0, 0.035, 0.26), (0.36, 0.07, 0.09), mat_idx=1)
    # Condenser cabinet
    add_box(bm, (0.0, 0.38, 0.0), (0.34, 0.62, 0.88), mat_idx=0, bevel=0.02)
    # Fan shroud + blades + protective grille ring on +X face
    add_tapered_cyl(bm, (0.165, 0.38, 0.14), (0.19, 0.38, 0.14), 0.23, 0.23, sides=14, mat_idx=1)
    add_tapered_cyl(bm, (0.185, 0.38, 0.14), (0.205, 0.38, 0.14), 0.06, 0.055, sides=8, mat_idx=2)
    for k in range(3):
        ang = (2.0 * math.pi * k) / 3.0
        add_box(bm, (0.195, 0.38 + math.sin(ang) * 0.11, 0.14 + math.cos(ang) * 0.11), (0.012, 0.06, 0.14), mat_idx=2, rot_euler_xyz=(ang, 0.0, 0.0))
    # Louvered side grille & valve block
    add_box(bm, (0.175, 0.38, -0.26), (0.02, 0.44, 0.20), mat_idx=1)
    add_box(bm, (0.0, 0.24, -0.46), (0.12, 0.16, 0.05), mat_idx=1)

    finalize_and_export("rooftop_ac_unit", bm, [m_body, m_dark, m_metal])


def build_traffic_officer_kiosk() -> None:
    reset_scene()
    m_white = make_material("KioskWhite", "#ECEAE4", roughness=0.72, metallic=0.05)
    m_black = make_material("KioskBlack", "#202226", roughness=0.72, metallic=0.08)
    m_steel = make_material("KioskSteel", "#7D8287", roughness=0.45, metallic=0.68)
    m_blue = make_material("KioskPoliceBlue", "#1F3A6D", roughness=0.74, metallic=0.04, double_sided=True)
    bm = bmesh.new()

    # Circular tiered podium (0.28 m tall) with alternating black & white curb blocks
    add_tapered_cyl(bm, (0.0, 0.0, 0.0), (0.0, 0.14, 0.0), 0.74, 0.70, sides=16, mat_idx=1, smooth=True)
    add_tapered_cyl(bm, (0.0, 0.14, 0.0), (0.0, 0.28, 0.0), 0.68, 0.66, sides=16, mat_idx=0, smooth=True)
    for k in range(12):
        ang = (2.0 * math.pi * k) / 12.0
        bx = math.cos(ang) * 0.68
        bz = math.sin(ang) * 0.68
        add_box(bm, (bx, 0.14, bz), (0.09, 0.10, 0.18), mat_idx=(0 if k % 2 == 0 else 1), rot_euler_xyz=(0.0, -ang, 0.0))

    # Offset umbrella mast behind officer standing spot (x = -0.34)
    add_tapered_cyl(bm, (-0.34, 0.28, 0.0), (-0.34, 0.33, 0.0), 0.075, 0.070, sides=8, mat_idx=1)
    add_tapered_cyl(bm, (-0.34, 0.33, 0.0), (-0.34, 2.58, 0.0), 0.032, 0.026, sides=8, mat_idx=2)

    # Octagonal police shade umbrella canopy + white valance skirt
    add_tapered_cyl(bm, (0.0, 2.28, 0.0), (0.0, 2.62, 0.0), 1.20, 0.08, sides=8, mat_idx=3, smooth=False)
    add_tapered_cyl(bm, (0.0, 2.18, 0.0), (0.0, 2.28, 0.0), 1.22, 1.20, sides=8, mat_idx=0, cap_bottom=False, smooth=False)
    add_tapered_cyl(bm, (0.0, 2.62, 0.0), (0.0, 2.72, 0.0), 0.05, 0.015, sides=8, mat_idx=2)

    finalize_and_export("traffic_officer_kiosk", bm, [m_white, m_black, m_steel, m_blue], recalc_normals=False)


def build_traffic_officer_figure() -> None:
    reset_scene()
    m_navy = make_material("OfficerNavy", "#1D283A", roughness=0.78, metallic=0.02)
    m_white = make_material("OfficerWhiteTunic", "#ECEAE4", roughness=0.74, metallic=0.02)
    m_skin = make_material("OfficerSkin", "#C58C68", roughness=0.68, metallic=0.0)
    m_leather = make_material("OfficerLeather", "#1C1D20", roughness=0.45, metallic=0.10)
    m_brass = make_material("OfficerBrass", "#D6A83A", roughness=0.28, metallic=0.80)
    bm = bmesh.new()

    # Feet at y = 0.0, facing +Z
    for sx in (-0.11, 0.11):
        add_box(bm, (sx, 0.055, 0.04), (0.10, 0.11, 0.22), mat_idx=3, bevel=0.02)
        add_tapered_cyl(bm, (sx, 0.11, 0.0), (sx * 0.92, 0.90, 0.0), 0.072, 0.095, sides=8, mat_idx=0)

    # White summer tunic torso + belt + cross-strap + shoulder epaulettes
    add_box(bm, (0.0, 1.18, 0.0), (0.41, 0.56, 0.23), mat_idx=1, bevel=0.04, smooth=True)
    add_box(bm, (0.0, 0.94, 0.0), (0.43, 0.06, 0.25), mat_idx=3, bevel=0.01)
    add_box(bm, (0.0, 0.94, 0.13), (0.06, 0.07, 0.02), mat_idx=4)  # Belt buckle
    add_tapered_cyl(bm, (-0.16, 0.95, 0.12), (0.16, 1.44, 0.12), 0.024, 0.024, sides=6, mat_idx=3)
    add_box(bm, (-0.17, 1.46, 0.0), (0.11, 0.03, 0.08), mat_idx=0)
    add_box(bm, (0.17, 1.46, 0.0), (0.11, 0.03, 0.08), mat_idx=0)

    # Articulated arms (right raised directing, left extended outward) + white gloves
    add_tube_path(bm, [(0.21, 1.40, 0.0), (0.36, 1.50, 0.12), (0.48, 1.68, 0.24)], [0.055, 0.048, 0.042], sides=8, mat_idx=1)
    add_box(bm, (0.50, 1.72, 0.26), (0.07, 0.10, 0.07), mat_idx=1, bevel=0.015)  # White glove
    add_tube_path(bm, [(-0.21, 1.40, 0.0), (-0.36, 1.30, 0.08), (-0.49, 1.24, 0.18)], [0.055, 0.048, 0.042], sides=8, mat_idx=1)
    add_box(bm, (-0.52, 1.22, 0.20), (0.07, 0.08, 0.08), mat_idx=1, bevel=0.015)

    # Neck, head, and peaked traffic cap (+Z visor)
    add_tapered_cyl(bm, (0.0, 1.45, 0.0), (0.0, 1.53, 0.0), 0.055, 0.050, sides=8, mat_idx=2)
    add_lathe_profile(
        bm,
        [(1.50, 0.06), (1.56, 0.095), (1.64, 0.105), (1.70, 0.085), (1.72, 0.04)],
        sides=10,
        mat_idx=2,
        smooth=True,
    )
    # Cap band, visor peak (+Z), white crown, and gold badge
    add_tapered_cyl(bm, (0.0, 1.68, 0.0), (0.0, 1.73, 0.0), 0.112, 0.115, sides=10, mat_idx=3)
    add_box(bm, (0.0, 1.69, 0.11), (0.16, 0.022, 0.11), mat_idx=3, rot_euler_xyz=(0.15, 0.0, 0.0), bevel=0.008)
    add_tapered_cyl(bm, (0.0, 1.73, 0.0), (0.0, 1.82, 0.0), 0.116, 0.142, sides=10, mat_idx=1)
    add_box(bm, (0.0, 1.76, 0.125), (0.035, 0.04, 0.02), mat_idx=4)

    finalize_and_export("traffic_officer_figure", bm, [m_navy, m_white, m_skin, m_leather, m_brass])


def build_switch_lever_base() -> None:
    reset_scene()
    m_iron = make_material("SwitchIron", "#232528", roughness=0.58, metallic=0.55)
    m_yellow = make_material("SwitchHazardYellow", "#E0AD2B", roughness=0.50, metallic=0.08)
    bm = bmesh.new()

    # Hazard yellow chamfered baseplate (0.0 to 0.08 m) + 4 corner bolts
    add_box(bm, (0.0, 0.04, 0.0), (0.58, 0.08, 0.42), mat_idx=1, bevel=0.012)
    for bx in (-0.23, 0.23):
        for bz in (-0.15, 0.15):
            add_tapered_cyl(bm, (bx, 0.08, bz), (bx, 0.10, bz), 0.016, 0.016, sides=6, mat_idx=0)

    # Pedestal housing & throw-rod clevis lug
    add_box(bm, (0.0, 0.21, 0.0), (0.36, 0.26, 0.26), mat_idx=0, bevel=0.015)
    add_box(bm, (-0.19, 0.16, 0.0), (0.18, 0.10, 0.12), mat_idx=0, bevel=0.01)

    # Quadrant guide cheeks flanking pivot slot at y = 0.22..0.38
    add_box(bm, (0.0, 0.36, 0.085), (0.44, 0.11, 0.035), mat_idx=0, bevel=0.01)
    add_box(bm, (0.0, 0.36, -0.085), (0.44, 0.11, 0.035), mat_idx=0, bevel=0.01)

    finalize_and_export("switch_lever_base", bm, [m_iron, m_yellow])


def build_switch_lever_arm() -> None:
    reset_scene()
    m_iron = make_material("LeverArmIron", "#232528", roughness=0.55, metallic=0.60)
    m_red = make_material("LeverWeightRed", "#B83A2D", roughness=0.48, metallic=0.15)
    m_yellow = make_material("LeverVaneYellow", "#E0AD2B", roughness=0.45, metallic=0.08)
    bm = bmesh.new()

    # Pivot hub strictly at local origin (0, 0, 0) along Z axis
    add_tapered_cyl(bm, (0.0, 0.0, -0.065), (0.0, 0.0, 0.065), 0.056, 0.056, sides=10, mat_idx=0, smooth=True)
    add_tapered_cyl(bm, (0.0, 0.0, -0.08), (0.0, 0.0, 0.08), 0.025, 0.025, sides=8, mat_idx=0)

    # Forged shaft extending upward along +Y
    add_tapered_cyl(bm, (0.0, 0.0, 0.0), (0.0, 0.96, 0.0), 0.022, 0.020, sides=8, mat_idx=0, smooth=True)

    # Red cast-iron counterweight ball/drum at y = 0.44
    add_lathe_profile(
        bm,
        [(0.35, 0.03), (0.39, 0.075), (0.44, 0.088), (0.49, 0.075), (0.53, 0.03)],
        sides=10,
        mat_idx=1,
        smooth=True,
    )

    # High-vis yellow target vane + ergonomic grip handle at tip
    add_box(bm, (0.0, 0.90, 0.0), (0.20, 0.14, 0.03), mat_idx=2, bevel=0.008)
    add_tapered_cyl(bm, (0.0, 0.96, 0.0), (0.0, 1.10, 0.0), 0.028, 0.026, sides=8, mat_idx=0, smooth=True)

    finalize_and_export("switch_lever_arm", bm, [m_iron, m_red, m_yellow])


# ---------------------------------------------------------------------------
# Verification & Main Runner
# ---------------------------------------------------------------------------

def inspect_glb(glb_path: str) -> dict:
    with open(glb_path, "rb") as f:
        data = f.read()
    chunk_len = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20 : 20 + chunk_len])

    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    accessors = gltf.get("accessors", [])

    # Compute triangle count & bounding box across all primitives of mesh 0
    tris = 0
    min_xyz = [1e9, 1e9, 1e9]
    max_xyz = [-1e9, -1e9, -1e9]
    mat_slots = 0
    if meshes:
        prims = meshes[0].get("primitives", [])
        mat_slots = len(prims)
        for prim in prims:
            pos_acc = accessors[prim["attributes"]["POSITION"]]
            for i in range(3):
                min_xyz[i] = min(min_xyz[i], pos_acc["min"][i])
                max_xyz[i] = max(max_xyz[i], pos_acc["max"][i])
            if "indices" in prim:
                idx_acc = accessors[prim["indices"]]
                tris += idx_acc["count"] // 3
            else:
                tris += pos_acc["count"] // 3

    has_node_xform = any(
        any(k in n for k in ("translation", "rotation", "scale", "matrix"))
        for n in nodes
    )
    return {
        "file": os.path.basename(glb_path),
        "bytes": len(data),
        "nodes": len(nodes),
        "meshes": len(meshes),
        "mat_slots": mat_slots,
        "tris": tris,
        "has_node_xform": has_node_xform,
        "min": [round(v, 3) for v in min_xyz],
        "max": [round(v, 3) for v in max_xyz],
    }


def main() -> None:
    builders = [
        lambda: build_sedan(True),
        lambda: build_sedan(False),
        build_date_palm,
        build_corniche_double_lantern,
        build_corridor_streetlamp,
        lambda: build_catenary_mast(True),
        lambda: build_catenary_mast(False),
        build_concrete_tetrapod,
        build_corniche_parapet_pier,
        build_bollard,
        build_shopfront_awning,
        build_rooftop_water_tank,
        build_rooftop_ac_unit,
        build_traffic_officer_kiosk,
        build_traffic_officer_figure,
        build_switch_lever_base,
        build_switch_lever_arm,
    ]

    for fn in builders:
        fn()

    glb_files = sorted(f for f in os.listdir(OUT_DIR) if f.endswith(".glb"))
    print(f"\n=== Exported {len(glb_files)} GLB props to {OUT_DIR} ===")
    all_ok = True
    for fname in glb_files:
        info = inspect_glb(os.path.join(OUT_DIR, fname))
        ok = (
            info["bytes"] > 0
            and info["nodes"] == 1
            and info["meshes"] == 1
            and not info["has_node_xform"]
            and info["tris"] > 0
        )
        all_ok = all_ok and ok
        status = "OK" if ok else "FAIL"
        print(
            f"[{status}] {info['file']:30s} | {info['bytes']:7d} B | "
            f"tris={info['tris']:4d} | slots={info['mat_slots']} | "
            f"min={info['min']} max={info['max']}"
        )

    if len(glb_files) != 17 or not all_ok:
        sys.exit(1)


if __name__ == "__main__":
    main()
