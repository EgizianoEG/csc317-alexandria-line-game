"""Phase 2A: CC0 PBR Asset Downloader, 2048x2048 Trim-Sheet Builder & Bilingual Sign Generator.

Downloads real photo-scanned CC0 PBR maps from ambientCG (with Poly Haven fallback and
graceful TLS/timeout error handling), calibrates swatches against
`assets/map_data/blueprints/visual_reference_brief.json`, assembles 2048x2048 Albedo / Normal /
ORM / Emissive trim-sheets + 1024x256 bilingual Arabic/English station signs in
`assets/textures/world/`, and writes complete CC0 attributions to `docs/CREDITS.md`.

Run via:
    py -3.13 tools/map_compiler/build_textures.py
"""

from __future__ import annotations

import io
import json
import math
import os
import tempfile
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
import requests
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[2]
BRIEF_PATH = REPO_ROOT / "assets" / "map_data" / "blueprints" / "visual_reference_brief.json"
OUT_DIR = REPO_ROOT / "assets" / "textures" / "world"
CREDITS_PATH = REPO_ROOT / "docs" / "CREDITS.md"
CACHE_DIR = Path(tempfile.gettempdir()) / "alexandria_cc0_pbr_cache"

REQUEST_TIMEOUT_S = 20
TRIM_SIZE = 2048


@dataclass(frozen=True)
class CC0AssetSpec:
    role: str
    acg_id: str
    polyhaven_id: str
    display_name: str
    category: str


ASSET_SPECS: list[CC0AssetSpec] = [
    CC0AssetSpec("asphalt", "Asphalt033", "asphalt_02", "Asphalt 033", "Road Asphalt"),
    CC0AssetSpec("plaster", "Plaster001", "beige_wall_001", "Plaster 001", "Stucco & Plaster"),
    CC0AssetSpec("gravel", "Gravel022", "gravel_floor", "Gravel 022", "Track Gravel Ballast"),
    CC0AssetSpec("concrete", "Concrete034", "concrete_floor_02", "Concrete 034", "Platform & Marine Concrete"),
    CC0AssetSpec("paving", "PavingStones131", "cobblestone_floor_04", "Paving Stones 131", "Granite Sett & Promenade Paving"),
    CC0AssetSpec("masonry", "Bricks059", "stone_wall", "Bricks 059", "Corniche Ashlar Masonry"),
]


@dataclass
class DownloadedPBR:
    role: str
    name: str
    author: str
    source_url: str
    download_url: str
    license_name: str
    is_procedural_fallback: bool
    maps: dict[str, Image.Image]


# ---------------------------------------------------------------------------
# Pure-Python Arabic Contextual Shaping & RTL Ordering (no raqm/bidi needed)
# ---------------------------------------------------------------------------
# Tuple format: (isolated, final, initial, medial) -- None if non-connecting on left
ARABIC_FORMS: dict[int, tuple[int, int, int | None, int | None]] = {
    0x0621: (0xFE80, 0xFE80, None, None),        # HAMZA
    0x0622: (0xFE81, 0xFE82, None, None),        # ALEF WITH MADDA ABOVE
    0x0623: (0xFE83, 0xFE84, None, None),        # ALEF WITH HAMZA ABOVE
    0x0624: (0xFE85, 0xFE86, None, None),        # WAW WITH HAMZA ABOVE
    0x0625: (0xFE87, 0xFE88, None, None),        # ALEF WITH HAMZA BELOW
    0x0626: (0xFE89, 0xFE8A, 0xFE8B, 0xFE8C),    # YEH WITH HAMZA ABOVE
    0x0627: (0xFE8D, 0xFE8E, None, None),        # ALEF
    0x0628: (0xFE8F, 0xFE90, 0xFE91, 0xFE92),    # BEH
    0x0629: (0xFE93, 0xFE94, None, None),        # TEH MARBUTA
    0x062A: (0xFE95, 0xFE96, 0xFE97, 0xFE98),    # TEH
    0x062B: (0xFE99, 0xFE9A, 0xFE9B, 0xFE9C),    # THEH
    0x062C: (0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0),    # JEEM
    0x062D: (0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4),    # HAH
    0x062E: (0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8),    # KHAH
    0x062F: (0xFEA9, 0xFEAA, None, None),        # DAL
    0x0630: (0xFEAB, 0xFEAC, None, None),        # THAL
    0x0631: (0xFEAD, 0xFEAE, None, None),        # REH
    0x0632: (0xFEAF, 0xFEB0, None, None),        # ZAIN
    0x0633: (0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4),    # SEEN
    0x0634: (0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8),    # SHEEN
    0x0635: (0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC),    # SAD
    0x0636: (0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0),    # DAD
    0x0637: (0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4),    # TAH
    0x0638: (0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8),    # ZAH
    0x0639: (0xFEC9, 0xFECA, 0xFECB, 0xFECC),    # AIN
    0x063A: (0xFECD, 0xFECE, 0xFECF, 0xFED0),    # GHAIN
    0x0641: (0xFED1, 0xFED2, 0xFED3, 0xFED4),    # FEH
    0x0642: (0xFED5, 0xFED6, 0xFED7, 0xFED8),    # QAF
    0x0643: (0xFED9, 0xFEDA, 0xFEDB, 0xFEDC),    # KAF
    0x0644: (0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0),    # LAM
    0x0645: (0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4),    # MEEM
    0x0646: (0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8),    # NOON
    0x0647: (0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC),    # HEH
    0x0648: (0xFEED, 0xFEEE, None, None),        # WAW
    0x0649: (0xFEEF, 0xFEF0, None, None),        # ALEF MAKSURA
    0x064A: (0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4),    # YEH
}

LAM_ALEF_LIGATURES: dict[int, tuple[int, int]] = {
    0x0622: (0xFEF5, 0xFEF6),  # LAM + ALEF MADDA
    0x0623: (0xFEF7, 0xFEF8),  # LAM + ALEF HAMZA ABOVE
    0x0625: (0xFEF9, 0xFEFA),  # LAM + ALEF HAMZA BELOW
    0x0627: (0xFEFB, 0xFEFC),  # LAM + ALEF
}


def shape_arabic_rtl(text: str) -> str:
    """Shape Arabic text into Unicode Presentation Forms-B and reverse for Pillow LTR draw."""
    words = text.split(" ")
    shaped_words: list[str] = []

    for word in words:
        cps = [ord(ch) for ch in word]
        tokens: list[tuple[int, bool, bool]] = []
        i = 0
        while i < len(cps):
            cp = cps[i]
            if cp == 0x0644 and i + 1 < len(cps) and cps[i + 1] in LAM_ALEF_LIGATURES:
                iso_lig, fin_lig = LAM_ALEF_LIGATURES[cps[i + 1]]
                tokens.append((cp, True, False))  # handled via ligature map below
                # Store special negative marker for ligature
                tokens[-1] = (-(iso_lig * 65536 + fin_lig), True, False)
                i += 2
                continue
            if cp in ARABIC_FORMS:
                _, _, ini, med = ARABIC_FORMS[cp]
                connects_prev = True
                connects_next = ini is not None or med is not None
                tokens.append((cp, connects_prev, connects_next))
            else:
                tokens.append((cp, False, False))
            i += 1

        out_chars: list[str] = []
        for idx, (tok, conn_prev, conn_next) in enumerate(tokens):
            prev_conn_next = idx > 0 and tokens[idx - 1][2]
            next_conn_prev = idx + 1 < len(tokens) and tokens[idx + 1][1]

            if tok < 0:
                packed = -tok
                iso_lig = packed // 65536
                fin_lig = packed % 65536
                glyph = fin_lig if prev_conn_next else iso_lig
                out_chars.append(chr(glyph))
            elif tok in ARABIC_FORMS:
                iso, fin, ini, med = ARABIC_FORMS[tok]
                use_prev = prev_conn_next and conn_prev
                use_next = next_conn_prev and conn_next
                if use_prev and use_next and med is not None:
                    out_chars.append(chr(med))
                elif use_prev:
                    out_chars.append(chr(fin))
                elif use_next and ini is not None:
                    out_chars.append(chr(ini))
                else:
                    out_chars.append(chr(iso))
            else:
                out_chars.append(chr(tok))

        shaped_words.append("".join(reversed(out_chars)))

    return " ".join(reversed(shaped_words))


# ---------------------------------------------------------------------------
# Color & Image Helpers
# ---------------------------------------------------------------------------
def load_brief_colors() -> dict[str, tuple[int, int, int]]:
    with BRIEF_PATH.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    palette = data["color_palette"]
    return {k: tuple(int(c) for c in v["rgb_255"]) for k, v in palette.items()}


def make_requests_session() -> requests.Session:
    session = requests.Session()
    session.headers.update({"User-Agent": "AlexandriaLine-CSC317/1.0 (CC0 Texture Fetcher)"})
    return session


def _extract_maps_from_zip(zip_bytes: bytes) -> dict[str, Image.Image]:
    maps: dict[str, Image.Image] = {}
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        for name in zf.namelist():
            low = name.lower()
            if not (low.endswith(".jpg") or low.endswith(".png")):
                continue
            key: str | None = None
            if "_color" in low or "_diff" in low or "_albedo" in low:
                key = "color"
            elif "_normalgl" in low or "_nor_gl" in low:
                key = "normal"
            elif "_roughness" in low or "_rough" in low:
                key = "roughness"
            elif "_ambientocclusion" in low or "_ao" in low:
                key = "ao"
            elif "_displacement" in low or "_disp" in low:
                key = "displacement"
            if key and key not in maps:
                with zf.open(name) as f:
                    img = Image.open(io.BytesIO(f.read()))
                    img.load()
                    maps[key] = img
    return maps


def download_ambientcg(session: requests.Session, spec: CC0AssetSpec) -> DownloadedPBR | None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cache_zip = CACHE_DIR / f"{spec.acg_id}_1K-JPG.zip"
    dl_url = f"https://ambientcg.com/get?file={spec.acg_id}_1K-JPG.zip"
    page_url = f"https://ambientcg.com/a/{spec.acg_id}"

    zip_bytes: bytes | None = None
    if cache_zip.exists() and cache_zip.stat().st_size > 10_000:
        zip_bytes = cache_zip.read_bytes()
    else:
        for verify_tls in (True, False):
            try:
                resp = session.get(dl_url, timeout=REQUEST_TIMEOUT_S, verify=verify_tls)
                if resp.status_code == 200 and len(resp.content) > 10_000:
                    zip_bytes = resp.content
                    cache_zip.write_bytes(zip_bytes)
                    break
            except requests.exceptions.SSLError as exc:
                if not verify_tls:
                    print(f"[WARN] ambientCG SSL failed for {spec.acg_id}: {exc}")
                continue
            except requests.exceptions.RequestException as exc:
                print(f"[WARN] ambientCG request failed for {spec.acg_id}: {exc}")
                break

    if not zip_bytes:
        return None

    try:
        maps = _extract_maps_from_zip(zip_bytes)
    except zipfile.BadZipFile:
        return None

    if "color" not in maps or "normal" not in maps:
        return None

    return DownloadedPBR(
        role=spec.role,
        name=spec.display_name,
        author="Lennart Demes (ambientCG)",
        source_url=page_url,
        download_url=dl_url,
        license_name="CC0 1.0 Universal (Public Domain)",
        is_procedural_fallback=False,
        maps=maps,
    )


def download_polyhaven(session: requests.Session, spec: CC0AssetSpec) -> DownloadedPBR | None:
    meta_url = f"https://api.polyhaven.com/assets?t=textures"
    files_url = f"https://api.polyhaven.com/files/{spec.polyhaven_id}"
    page_url = f"https://polyhaven.com/a/{spec.polyhaven_id}"

    for verify_tls in (True, False):
        try:
            r_files = session.get(files_url, timeout=REQUEST_TIMEOUT_S, verify=verify_tls)
            if r_files.status_code != 200:
                return None
            files_json: dict[str, Any] = r_files.json()

            author = "Poly Haven Contributors"
            try:
                r_info = session.get(
                    f"https://api.polyhaven.com/info/{spec.polyhaven_id}",
                    timeout=REQUEST_TIMEOUT_S,
                    verify=verify_tls,
                )
                if r_info.status_code == 200:
                    authors_dict = r_info.json().get("authors", {})
                    if authors_dict:
                        author = ", ".join(authors_dict.keys())
            except requests.exceptions.RequestException:
                pass

            maps: dict[str, Image.Image] = {}
            wanted = {
                "color": ("Diffuse", "diff"),
                "normal": ("nor_gl",),
                "roughness": ("Rough", "rough"),
                "ao": ("AO", "ao"),
            }
            dl_record = ""
            for key, candidates in wanted.items():
                for cand in candidates:
                    if cand in files_json and "1k" in files_json[cand]:
                        fmt_block = files_json[cand]["1k"]
                        chosen = fmt_block.get("jpg") or fmt_block.get("png")
                        if chosen and "url" in chosen:
                            img_resp = session.get(
                                chosen["url"], timeout=REQUEST_TIMEOUT_S, verify=verify_tls
                            )
                            if img_resp.status_code == 200:
                                img = Image.open(io.BytesIO(img_resp.content))
                                img.load()
                                maps[key] = img
                                if not dl_record:
                                    dl_record = chosen["url"]
                                break

            if "color" in maps and "normal" in maps:
                return DownloadedPBR(
                    role=spec.role,
                    name=f"{spec.polyhaven_id} (Poly Haven)",
                    author=author,
                    source_url=page_url,
                    download_url=dl_record or files_url,
                    license_name="CC0 1.0 Universal (Public Domain)",
                    is_procedural_fallback=False,
                    maps=maps,
                )
            return None
        except requests.exceptions.SSLError:
            continue
        except requests.exceptions.RequestException as exc:
            print(f"[WARN] Poly Haven failed for {spec.polyhaven_id}: {exc}")
            return None
    return None


def make_procedural_pbr(spec: CC0AssetSpec) -> DownloadedPBR:
    """Fallback deterministic multi-octave PBR maps if remote hosts are unreachable."""
    rng = np.random.default_rng(abs(hash(spec.role)) % (2**32))
    size = 512
    h = np.zeros((size, size), dtype=np.float32)
    for octave, amp in [(16, 0.45), (32, 0.28), (64, 0.17), (128, 0.10)]:
        grid = rng.random((octave, octave), dtype=np.float32)
        pil_g = Image.fromarray((grid * 255).astype(np.uint8), mode="L").resize(
            (size, size), Image.Resampling.BICUBIC
        )
        h += (np.asarray(pil_g, dtype=np.float32) / 255.0) * amp
    h = np.clip(h, 0.0, 1.0)

    col_u8 = np.stack([h * 200 + 30] * 3, axis=-1).clip(0, 255).astype(np.uint8)
    nrm_u8 = height_to_normal(h, strength=2.2)
    rgh_u8 = ((0.65 + (1.0 - h) * 0.25) * 255).clip(0, 255).astype(np.uint8)
    ao_u8 = ((0.75 + h * 0.25) * 255).clip(0, 255).astype(np.uint8)

    return DownloadedPBR(
        role=spec.role,
        name=f"Procedural {spec.display_name} Fallback",
        author="Alexandria Line Build Pipeline",
        source_url="local://procedural",
        download_url="local://procedural",
        license_name="CC0 1.0 Universal (Generated)",
        is_procedural_fallback=True,
        maps={
            "color": Image.fromarray(col_u8, mode="RGB"),
            "normal": Image.fromarray(nrm_u8, mode="RGB"),
            "roughness": Image.fromarray(rgh_u8, mode="L"),
            "ao": Image.fromarray(ao_u8, mode="L"),
        },
    )


def fetch_all_cc0_pbr() -> dict[str, DownloadedPBR]:
    session = make_requests_session()
    results: dict[str, DownloadedPBR] = {}
    for spec in ASSET_SPECS:
        print(f"[PBR] Fetching {spec.acg_id} ({spec.role})...")
        asset = download_ambientcg(session, spec)
        if asset is None:
            print(f"[PBR] Trying Poly Haven fallback {spec.polyhaven_id}...")
            asset = download_polyhaven(session, spec)
        if asset is None:
            print(f"[PBR] Using procedural fallback for {spec.role}...")
            asset = make_procedural_pbr(spec)
        else:
            print(f"[PBR] Loaded {asset.name} maps={list(asset.maps.keys())}")
        results[spec.role] = asset
    return results


# ---------------------------------------------------------------------------
# Vectorized Numpy PBR Processing
# ---------------------------------------------------------------------------
def height_to_normal(height: np.ndarray, strength: float = 2.0) -> np.ndarray:
    """Convert 2D float32 height [0..1] to OpenGL tangent-space RGB normal uint8."""
    # Wrap-around central differences for seamless horizontal tiling
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nrm = np.stack([nx * inv_len * 0.5 + 0.5, ny * inv_len * 0.5 + 0.5, nz * inv_len * 0.5 + 0.5], axis=-1)
    return (np.clip(nrm, 0.0, 1.0) * 255.0).astype(np.uint8)


def blend_normals_udn(base_u8: np.ndarray, detail_u8: np.ndarray, detail_weight: float = 1.0) -> np.ndarray:
    """Blend two OpenGL tangent-space uint8 normal maps cleanly."""
    b = base_u8.astype(np.float32) / 255.0 * 2.0 - 1.0
    d = detail_u8.astype(np.float32) / 255.0 * 2.0 - 1.0
    nx = b[..., 0] + d[..., 0] * detail_weight
    ny = b[..., 1] + d[..., 1] * detail_weight
    nz = np.maximum(b[..., 2], 0.05)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)
    return (np.clip(out, 0.0, 1.0) * 255.0).astype(np.uint8)


def tile_pbr_band(
    pbr: DownloadedPBR, width: int, height: int, repeat_u: int, repeat_v: int
) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Tile Color, NormalGL, Roughness, and AO seamlessly into (height, width) arrays."""
    tile_w = max(1, width // repeat_u)
    tile_h = max(1, height // repeat_v)

    def _tile_img(img: Image.Image, mode: str) -> np.ndarray:
        conv = img.convert(mode).resize((tile_w, tile_h), Image.Resampling.LANCZOS)
        arr = np.asarray(conv)
        tiled = np.tile(arr, (repeat_v + 1, repeat_u + 1, 1) if arr.ndim == 3 else (repeat_v + 1, repeat_u + 1))
        return tiled[:height, :width]

    col = _tile_img(pbr.maps["color"], "RGB")
    nrm = _tile_img(pbr.maps["normal"], "RGB")

    if "roughness" in pbr.maps:
        rgh = _tile_img(pbr.maps["roughness"], "L")
    else:
        rgh = np.full((height, width), 205, dtype=np.uint8)

    if "ao" in pbr.maps:
        ao = _tile_img(pbr.maps["ao"], "L")
    elif "displacement" in pbr.maps:
        disp = _tile_img(pbr.maps["displacement"], "L").astype(np.float32) / 255.0
        ao = np.clip((0.72 + disp * 0.28) * 255.0, 0, 255).astype(np.uint8)
    else:
        ao = np.full((height, width), 235, dtype=np.uint8)

    return col, nrm, rgh, ao


def calibrate_albedo(
    albedo_u8: np.ndarray,
    target_rgb: tuple[int, int, int],
    contrast: float = 1.0,
    blend_original_hue: float = 0.25,
) -> np.ndarray:
    """Shift a photo-scanned albedo's mean color to match a calibrated Alexandria swatch."""
    arr = albedo_u8.astype(np.float32) / 255.0
    lum = 0.299 * arr[..., 0] + 0.587 * arr[..., 1] + 0.114 * arr[..., 2]
    mean_lum = max(float(lum.mean()), 0.05)
    rel = (lum / mean_lum - 1.0) * contrast + 1.0
    rel = np.clip(rel, 0.22, 1.85)[..., None]

    tgt = np.array(target_rgb, dtype=np.float32) / 255.0
    tinted = np.clip(tgt[None, None, :] * rel, 0.0, 1.0)

    mean_col = np.maximum(arr.mean(axis=(0, 1), keepdims=True), 0.05)
    orig_norm = np.clip(arr * (tgt[None, None, :] / mean_col), 0.0, 1.0)
    out = tinted * (1.0 - blend_original_hue) + orig_norm * blend_original_hue
    return (np.clip(out, 0.0, 1.0) * 255.0).astype(np.uint8)


def make_fBm_noise(h: int, w: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    for freq, weight in [(8, 0.45), (24, 0.30), (64, 0.15), (128, 0.10)]:
        g = rng.random((freq, freq), dtype=np.float32)
        pil = Image.fromarray((g * 255).astype(np.uint8), mode="L").resize((w, h), Image.Resampling.BILINEAR)
        acc += (np.asarray(pil, dtype=np.float32) / 255.0) * weight
    return np.clip(acc, 0.0, 1.0)


# ---------------------------------------------------------------------------
# Trim-Sheet 1: Alexandria Facade (2048x2048)
# ---------------------------------------------------------------------------
def build_facade_trim_sheet(
    pbr: dict[str, DownloadedPBR], colors: dict[str, tuple[int, int, int]]
) -> None:
    """Build alexandria_facade_{albedo,normal,orm,emissive_mask}.png (2048x2048).

    Vertical v bands (top=0.0 -> bottom=1.0):
      [0.00, 0.25] (y=0..512):    Ground-floor commercial colonnade / shopfront arches & dark stone plinth
      [0.25, 0.65] (y=512..1331): Upper residential stucco bays (Belle Epoque green shutters + mid-rise brown shutters)
      [0.65, 0.85] (y=1331..1741): Decorative dentiled cornice, stone parapet & wrought-iron balcony trim
      [0.85, 1.00] (y=1741..2048): Plain weathered stucco wall band
    """
    S = TRIM_SIZE
    plaster_col, plaster_nrm, plaster_rgh, plaster_ao = tile_pbr_band(pbr["plaster"], S, S, 4, 4)
    conc_col, conc_nrm, conc_rgh, conc_ao = tile_pbr_band(pbr["concrete"], S, S, 4, 4)

    # Neutral light tintable stucco base (shader multiplies by per-building swatch)
    stucco_base = calibrate_albedo(plaster_col, (240, 238, 234), contrast=0.72, blend_original_hue=0.15)

    albedo_img = Image.fromarray(stucco_base, mode="RGB")
    tint_mask_img = Image.new("L", (S, S), 255)  # 255 = tintable stucco, 0 = fixed-color shutter/iron/glass
    height_img = Image.new("L", (S, S), 192)     # Architectural relief heightfield for crisp beveled normals
    ao_img = Image.fromarray(plaster_ao, mode="L")
    rough_img = Image.fromarray(np.clip(plaster_rgh.astype(np.float32) * 0.95 + 12, 160, 248).astype(np.uint8), mode="L")
    metal_img = Image.new("L", (S, S), 0)
    em_r_img = Image.new("L", (S, S), 0)  # Residential windows
    em_g_img = Image.new("L", (S, S), 0)  # Commercial shopfronts
    em_b_img = Image.new("L", (S, S), 0)  # Per-window deterministic cell hash

    d_alb = ImageDraw.Draw(albedo_img)
    d_tnt = ImageDraw.Draw(tint_mask_img)
    d_hgt = ImageDraw.Draw(height_img)
    d_ao = ImageDraw.Draw(ao_img)
    d_rgh = ImageDraw.Draw(rough_img)
    d_met = ImageDraw.Draw(metal_img)
    d_emr = ImageDraw.Draw(em_r_img)
    d_emg = ImageDraw.Draw(em_g_img)
    d_emb = ImageDraw.Draw(em_b_img)

    shutter_green = colors["shutter_mediterranean_green"]
    shutter_brown = colors["shutter_dark_brown"]
    iron_dark = colors["wrought_iron_dark"]
    plinth_stone = (104, 98, 92)
    glass_dark = (28, 36, 44)
    shop_interior = (184, 152, 108)

    # Helper to draw louvered shutter
    def draw_shutter(x0: int, y0: int, x1: int, y1: int, rgb: tuple[int, int, int]) -> None:
        d_alb.rectangle([x0, y0, x1, y1], fill=rgb, outline=(24, 24, 24), width=2)
        d_tnt.rectangle([x0, y0, x1, y1], fill=0)
        d_hgt.rectangle([x0, y0, x1, y1], fill=215)
        d_ao.rectangle([x0, y0, x1, y1], fill=205)
        d_rgh.rectangle([x0, y0, x1, y1], fill=175)
        # Louver slats
        slat_col = tuple(max(0, c - 26) for c in rgb)
        for sy in range(y0 + 8, y1 - 6, 9):
            d_alb.line([(x0 + 4, sy), (x1 - 4, sy)], fill=slat_col, width=2)
            d_hgt.line([(x0 + 4, sy), (x1 - 4, sy)], fill=150, width=2)
            d_ao.line([(x0 + 4, sy), (x1 - 4, sy)], fill=140, width=2)

    # ------------------------------------------------------------------
    # Band 1: v in [0.00, 0.25] -> y in [0, 512) Ground-Floor Colonnade
    # ------------------------------------------------------------------
    bay_w = S // 4  # 512 px per bay
    plinth_y = 456
    # Dark stone plinth along bottom of ground floor
    d_alb.rectangle([0, plinth_y, S, 512], fill=plinth_stone)
    d_tnt.rectangle([0, plinth_y, S, 512], fill=0)
    d_hgt.rectangle([0, plinth_y, S, 512], fill=225)
    d_ao.rectangle([0, plinth_y, S, 512], fill=185)
    d_rgh.rectangle([0, plinth_y, S, 512], fill=215)

    # Horizontal architrave band at top of colonnade
    d_hgt.rectangle([0, 0, S, 24], fill=232)
    d_hgt.rectangle([0, 24, S, 36], fill=165)
    d_ao.rectangle([0, 24, S, 36], fill=155)

    for b in range(4):
        bx = b * bay_w
        cx = bx + bay_w // 2
        # Pilaster stone rustication lines
        for py in range(40, plinth_y, 38):
            d_hgt.line([(bx, py), (bx + 68, py)], fill=155, width=3)
            d_hgt.line([(bx + bay_w - 68, py), (bx + bay_w, py)], fill=155, width=3)
            d_ao.line([(bx, py), (bx + 68, py)], fill=160, width=3)
            d_ao.line([(bx + bay_w - 68, py), (bx + bay_w, py)], fill=160, width=3)

        # Arched opening bounds
        ax0, ay0, ax1, ay1 = bx + 72, 64, bx + bay_w - 72, plinth_y
        arch_r = (ax1 - ax0) // 2
        arch_cy = ay0 + arch_r

        # Archivolt molding rim (tintable stucco)
        d_hgt.pieslice([ax0 - 18, ay0 - 18, ax1 + 18, ay0 + 2 * arch_r + 18], 180, 360, fill=230)
        d_hgt.rectangle([ax0 - 18, arch_cy, ax0, ay1], fill=230)
        d_hgt.rectangle([ax1, arch_cy, ax1 + 18, ay1], fill=230)

        # Recessed shopfront interior & glazing
        d_alb.pieslice([ax0, ay0, ax1, ay0 + 2 * arch_r], 180, 360, fill=(44, 48, 54))
        d_alb.rectangle([ax0, arch_cy, ax1, ay1], fill=(56, 54, 50))
        d_tnt.pieslice([ax0, ay0, ax1, ay0 + 2 * arch_r], 180, 360, fill=0)
        d_tnt.rectangle([ax0, arch_cy, ax1, ay1], fill=0)
        d_hgt.pieslice([ax0, ay0, ax1, ay0 + 2 * arch_r], 180, 360, fill=70)
        d_hgt.rectangle([ax0, arch_cy, ax1, ay1], fill=70)
        d_ao.pieslice([ax0, ay0, ax1, ay0 + 2 * arch_r], 180, 360, fill=95)
        d_ao.rectangle([ax0, arch_cy, ax1, ay1], fill=110)

        # Lit commercial shopfront interior rectangle
        sx0, sy0, sx1, sy1 = ax0 + 24, arch_cy + 14, ax1 - 24, ay1 - 12
        d_alb.rectangle([sx0, sy0, sx1, sy1], fill=shop_interior)
        d_rgh.rectangle([sx0, sy0, sx1, sy1], fill=42)
        d_emg.rectangle([sx0, sy0, sx1, sy1], fill=235)
        d_emb.rectangle([ax0, ay0, ax1, ay1], fill=int((b * 61 + 43) % 256))

        # Transom & vertical shopfront mullions (dark timber/iron)
        d_alb.rectangle([ax0, arch_cy - 6, ax1, arch_cy + 14], fill=shutter_brown)
        d_hgt.rectangle([ax0, arch_cy - 6, ax1, arch_cy + 14], fill=185)
        d_emg.rectangle([ax0, arch_cy - 6, ax1, arch_cy + 14], fill=0)
        for mx in (cx - 65, cx + 65):
            d_alb.rectangle([mx - 5, arch_cy + 14, mx + 5, ay1], fill=iron_dark)
            d_emg.rectangle([mx - 5, arch_cy + 14, mx + 5, ay1], fill=0)

    # ------------------------------------------------------------------
    # Band 2: v in [0.25, 0.65] -> y in [512, 1331) Upper Residential Bays
    #   Tier A: y in [512, 922)  Belle Epoque arched casements + green shutters
    #   Tier B: y in [922, 1331) Mid-rise tall casements + brown shutters
    # ------------------------------------------------------------------
    for tier_idx, (ty0, ty1, shutter_col, arched) in enumerate([
        (512, 922, shutter_green, True),
        (922, 1331, shutter_brown, False),
    ]):
        # Floor cornice stringcourse
        d_hgt.rectangle([0, ty0, S, ty0 + 16], fill=225)
        d_ao.rectangle([0, ty0 + 16, S, ty0 + 24], fill=160)

        for b in range(4):
            bx = b * bay_w
            cx = bx + bay_w // 2
            wx0, wy0, wx1, wy1 = cx - 86, ty0 + 68, cx + 86, ty1 - 54

            # Pediment / hood mold above window
            if arched:
                d_hgt.polygon([(wx0 - 24, wy0 - 12), (cx, wy0 - 52), (wx1 + 24, wy0 - 12)], fill=236)
                d_ao.rectangle([wx0 - 24, wy0 - 12, wx1 + 24, wy0], fill=145)
            else:
                d_hgt.rectangle([wx0 - 18, wy0 - 24, wx1 + 18, wy0 - 4], fill=232)
                d_ao.rectangle([wx0 - 18, wy0 - 4, wx1 + 18, wy0 + 4], fill=150)

            # Recessed window frame & glass
            d_alb.rectangle([wx0, wy0, wx1, wy1], fill=glass_dark, outline=(218, 212, 202), width=6)
            d_tnt.rectangle([wx0 + 6, wy0 + 6, wx1 - 6, wy1 - 6], fill=0)
            d_hgt.rectangle([wx0, wy0, wx1, wy1], fill=82)
            d_ao.rectangle([wx0, wy0, wx1, wy1], fill=115)
            d_rgh.rectangle([wx0 + 6, wy0 + 6, wx1 - 6, wy1 - 6], fill=28)

            # Emissive residential interior panes + unique cell hash
            d_emr.rectangle([wx0 + 10, wy0 + 10, wx1 - 10, wy1 - 10], fill=225)
            cell_hash = int(((tier_idx * 4 + b) * 73 + 29) % 255)
            d_emb.rectangle([wx0, wy0, wx1, wy1], fill=max(10, cell_hash))

            # French casement central & horizontal mullions
            d_alb.rectangle([cx - 5, wy0 + 6, cx + 5, wy1 - 6], fill=(222, 218, 210))
            d_emr.rectangle([cx - 5, wy0 + 6, cx + 5, wy1 - 6], fill=0)
            for my in range(wy0 + 68, wy1 - 24, 68):
                d_alb.rectangle([wx0 + 6, my - 3, wx1 - 6, my + 3], fill=(222, 218, 210))
                d_emr.rectangle([wx0 + 6, my - 3, wx1 - 6, my + 3], fill=0)

            # Flanking louvered shutters
            draw_shutter(wx0 - 74, wy0 + 4, wx0 - 4, wy1 - 4, shutter_col)
            draw_shutter(wx1 + 4, wy0 + 4, wx1 + 74, wy1 - 4, shutter_col)

            # Bracketed stone sill
            d_hgt.rectangle([wx0 - 20, wy1, wx1 + 20, wy1 + 18], fill=236)
            d_ao.rectangle([wx0 - 16, wy1 + 18, wx1 + 16, wy1 + 28], fill=140)

    # ------------------------------------------------------------------
    # Band 3: v in [0.65, 0.85] -> y in [1331, 1741) Cornice, Parapet & Balcony Iron
    # ------------------------------------------------------------------
    # 3A. Dentiled cornice (y = 1331..1475)
    d_hgt.rectangle([0, 1331, S, 1362], fill=242)
    d_hgt.rectangle([0, 1362, S, 1378], fill=155)
    d_ao.rectangle([0, 1362, S, 1378], fill=135)
    for dx in range(0, S, 36):
        d_hgt.rectangle([dx + 6, 1378, dx + 26, 1424], fill=236)
        d_ao.rectangle([dx + 26, 1378, dx + 36, 1428], fill=145)
    d_hgt.rectangle([0, 1430, S, 1475], fill=222)

    # 3B. Parapet balustrade panels (y = 1475..1605)
    for px in range(0, S, 256):
        d_hgt.rectangle([px, 1475, px + 44, 1605], fill=232)
        d_hgt.rectangle([px + 44, 1495, px + 256, 1585], fill=145)
        d_ao.rectangle([px + 44, 1495, px + 256, 1585], fill=165)
        for bx in range(px + 60, px + 244, 34):
            d_hgt.rectangle([bx, 1502, bx + 16, 1578], fill=215)

    # 3C. Wrought-iron balcony scrollwork trim (y = 1605..1741)
    # Stone balcony deck lip at bottom (1704..1741)
    d_hgt.rectangle([0, 1704, S, 1741], fill=236)
    # Dark wrought-iron railing zone (1605..1704)
    d_alb.rectangle([0, 1605, S, 1704], fill=(42, 44, 48))
    d_tnt.rectangle([0, 1605, S, 1704], fill=0)
    d_hgt.rectangle([0, 1605, S, 1704], fill=115)
    d_ao.rectangle([0, 1605, S, 1704], fill=130)
    # Top & bottom horizontal rails
    d_alb.rectangle([0, 1609, S, 1621], fill=iron_dark)
    d_alb.rectangle([0, 1690, S, 1700], fill=iron_dark)
    d_hgt.rectangle([0, 1609, S, 1621], fill=210)
    d_hgt.rectangle([0, 1690, S, 1700], fill=210)
    d_met.rectangle([0, 1609, S, 1700], fill=140)
    d_rgh.rectangle([0, 1609, S, 1700], fill=120)
    for rx in range(0, S, 32):
        d_alb.rectangle([rx + 12, 1621, rx + 20, 1690], fill=iron_dark)
        d_hgt.rectangle([rx + 12, 1621, rx + 20, 1690], fill=205)
        if rx % 64 == 0:
            d_alb.ellipse([rx + 4, 1634, rx + 28, 1674], outline=iron_dark, width=4)
            d_hgt.ellipse([rx + 4, 1634, rx + 28, 1674], outline=205, width=4)

    # ------------------------------------------------------------------
    # Band 4: v in [0.85, 1.00] -> y in [1741, 2048) Plain Weathered Stucco
    # ------------------------------------------------------------------
    # Subtle masonry/stucco patina variation from concrete AO
    plain_band = conc_ao[1741:2048, :].astype(np.float32) / 255.0
    ao_arr = np.asarray(ao_img, dtype=np.uint8).copy()
    ao_arr[1741:2048, :] = np.clip(ao_arr[1741:2048, :] * (0.85 + plain_band * 0.15), 0, 255).astype(np.uint8)
    ao_img = Image.fromarray(ao_arr, mode="L")

    # Save opaque RGB albedo (shader identifies tintable stucco cleanly via neutral high-luma pixels)
    albedo_img.save(OUT_DIR / "alexandria_facade_albedo.png")

    # Combine photo-scanned plaster micro-normals with architectural relief height normals
    hgt_arr = np.asarray(height_img.filter(ImageFilter.GaussianBlur(radius=1.2)), dtype=np.float32) / 255.0
    arch_nrm = height_to_normal(hgt_arr, strength=5.0)
    final_nrm = blend_normals_udn(plaster_nrm, arch_nrm, detail_weight=1.0)
    Image.fromarray(final_nrm, mode="RGB").save(OUT_DIR / "alexandria_facade_normal.png")

    # Pack ORM
    orm = np.stack([
        np.asarray(ao_img, dtype=np.uint8),
        np.asarray(rough_img, dtype=np.uint8),
        np.asarray(metal_img, dtype=np.uint8),
    ], axis=-1)
    Image.fromarray(orm, mode="RGB").save(OUT_DIR / "alexandria_facade_orm.png")

    # Pack Emissive Mask
    em = np.stack([
        np.asarray(em_r_img, dtype=np.uint8),
        np.asarray(em_g_img, dtype=np.uint8),
        np.asarray(em_b_img, dtype=np.uint8),
    ], axis=-1)
    Image.fromarray(em, mode="RGB").save(OUT_DIR / "alexandria_facade_emissive_mask.png")


# ---------------------------------------------------------------------------
# Trim-Sheet 2: Road, Rail, Ballast, Concrete & Tactile Curb (2048x2048)
# ---------------------------------------------------------------------------
def build_road_rail_trim_sheet(
    pbr: dict[str, DownloadedPBR], colors: dict[str, tuple[int, int, int]]
) -> None:
    """Build road_rail_{albedo,normal,orm}.png (2048x2048).

    Horizontal v bands:
      [0.00, 0.25] (y=0..512):    Worn Alexandrian asphalt (#525254)
      [0.25, 0.50] (y=512..1024): Granite sett tramway paving (#6E625C)
      [0.50, 0.72] (y=1024..1475):Crushed gravel ballast
      [0.72, 0.90] (y=1475..1843):Weathered concrete platform & curb (#9C978E)
      [0.90, 0.96] (y=1843..1966):Safety yellow tactile blister strip (#E0AD2B)
      [0.96, 1.00] (y=1966..2048):Alternating yellow (#E0AD2B) & charcoal (#232528) curb blocks
    """
    S = TRIM_SIZE
    alb = np.zeros((S, S, 3), dtype=np.uint8)
    nrm = np.zeros((S, S, 3), dtype=np.uint8)
    rgh = np.zeros((S, S), dtype=np.uint8)
    ao = np.zeros((S, S), dtype=np.uint8)
    met = np.zeros((S, S), dtype=np.uint8)

    # 1. Asphalt (y = 0..512)
    h1 = 512
    c, n, r, a = tile_pbr_band(pbr["asphalt"], S, h1, 4, 1)
    c = calibrate_albedo(c, colors["asphalt_weathered"], contrast=1.1, blend_original_hue=0.2)
    # Subtle dusty tire wear polish along middle of asphalt band
    wear = np.sin(np.linspace(0, math.pi, h1))[:, None]
    c = np.clip(c.astype(np.float32) * (1.0 - 0.08 * wear[..., None]), 0, 255).astype(np.uint8)
    r = np.clip(r.astype(np.float32) - 24.0 * wear, 95, 250).astype(np.uint8)
    alb[0:512], nrm[0:512], rgh[0:512], ao[0:512] = c, n, r, a

    # 2. Granite sett tramway paving (y = 512..1024)
    h2 = 512
    c, n, r, a = tile_pbr_band(pbr["paving"], S, h2, 6, 2)
    c = calibrate_albedo(c, colors["granite_sett_paving"], contrast=1.15, blend_original_hue=0.3)
    alb[512:1024], nrm[512:1024], rgh[512:1024], ao[512:1024] = c, n, r, a

    # 3. Crushed gravel ballast (y = 1024..1475)
    h3 = 1475 - 1024
    c, n, r, a = tile_pbr_band(pbr["gravel"], S, h3, 5, 1)
    c = calibrate_albedo(c, (124, 118, 110), contrast=1.2, blend_original_hue=0.45)
    alb[1024:1475], nrm[1024:1475], rgh[1024:1475], ao[1024:1475] = c, n, r, a

    # 4. Weathered concrete platform/curb (y = 1475..1843)
    h4 = 1843 - 1475
    c, n, r, a = tile_pbr_band(pbr["concrete"], S, h4, 4, 1)
    c = calibrate_albedo(c, colors["platform_concrete"], contrast=1.0, blend_original_hue=0.25)
    # Add concrete slab expansion joints every 512 px
    joint_h = np.zeros((h4, S), dtype=np.float32)
    for jx in range(0, S, 512):
        joint_h[:, jx:jx + 5] = -0.65
        c[:, jx:jx + 5] = np.clip(c[:, jx:jx + 5].astype(np.int16) - 28, 0, 255).astype(np.uint8)
        a[:, jx:jx + 5] = 145
    joint_h[0:5, :] = -0.5
    joint_n = height_to_normal(joint_h, strength=3.0)
    n = blend_normals_udn(n, joint_n, 1.0)
    alb[1475:1843], nrm[1475:1843], rgh[1475:1843], ao[1475:1843] = c, n, r, a

    # 5. Safety yellow tactile warning strip (y = 1843..1966)
    h5 = 1966 - 1843
    tac_base = np.full((h5, S, 3), colors["platform_tactile_yellow"], dtype=np.float32)
    noise5 = make_fBm_noise(h5, S, seed=42)
    tac_base *= (0.90 + noise5[..., None] * 0.18)

    yy, xx = np.mgrid[0:h5, 0:S]
    cell = 32
    gx = (xx % cell) - cell * 0.5
    gy = (yy % cell) - cell * 0.5
    dist = np.sqrt(gx * gx + gy * gy)
    dome_r = 10.5
    dome_h = np.clip(1.0 - (dist / dome_r) ** 2, 0.0, 1.0)
    # Border recess
    dome_h[:8, :] = -0.2
    dome_h[-8:, :] = -0.2
    dome_n = height_to_normal(dome_h, strength=4.2)
    tac_ao = np.clip((0.76 + dome_h * 0.24) * 255.0, 135, 255).astype(np.uint8)
    tac_rgh = np.clip((0.55 - dome_h * 0.14) * 255.0, 95, 220).astype(np.uint8)

    alb[1843:1966] = np.clip(tac_base, 0, 255).astype(np.uint8)
    nrm[1843:1966] = tac_nrm = dome_n
    rgh[1843:1966] = tac_rgh
    ao[1843:1966] = tac_ao

    # 6. Alternating yellow / charcoal painted curb blocks (y = 1966..2048)
    h6 = S - 1966
    c6, n6, r6, a6 = tile_pbr_band(pbr["concrete"], S, h6, 4, 1)
    block_w = 256
    curb_mask = ((np.arange(S) // block_w) % 2) == 0
    yel = np.array(colors["platform_tactile_yellow"], dtype=np.float32)
    blk = np.array(colors["wrought_iron_dark"], dtype=np.float32)
    paint = np.where(curb_mask[None, :, None], yel, blk)
    lum6 = (c6.mean(axis=-1, keepdims=True) / max(float(c6.mean()), 1.0))
    c6_painted = np.clip(paint * (0.75 + lum6 * 0.30), 0, 255).astype(np.uint8)
    # Curb joint seams between painted blocks
    joint6 = np.zeros((h6, S), dtype=np.float32)
    for jx in range(0, S, block_w):
        joint6[:, jx:jx + 4] = -0.7
        a6[:, jx:jx + 4] = 135
    n6 = blend_normals_udn(n6, height_to_normal(joint6, strength=3.0), 1.0)
    alb[1966:S], nrm[1966:S], rgh[1966:S], ao[1966:S] = c6_painted, n6, r6, a6

    Image.fromarray(alb, mode="RGB").save(OUT_DIR / "road_rail_albedo.png")
    Image.fromarray(nrm, mode="RGB").save(OUT_DIR / "road_rail_normal.png")
    Image.fromarray(np.stack([ao, rgh, met], axis=-1), mode="RGB").save(OUT_DIR / "road_rail_orm.png")


# ---------------------------------------------------------------------------
# Trim-Sheet 3: Corniche Limestone, Promenade & Marine Concrete (2048x2048)
# ---------------------------------------------------------------------------
def build_corniche_stone_trim_sheet(
    pbr: dict[str, DownloadedPBR], colors: dict[str, tuple[int, int, int]]
) -> None:
    """Build corniche_stone_{albedo,normal,orm}.png (2048x2048).

    Horizontal v bands:
      [0.00, 0.42] (y=0..860):    Salt-weathered Corniche limestone ashlar seawall (#B5A492)
      [0.42, 0.75] (y=860..1536): Corniche promenade paving blocks
      [0.75, 1.00] (y=1536..2048):Weathered marine tetrapod concrete (#8E8A84)
    """
    S = TRIM_SIZE
    alb = np.zeros((S, S, 3), dtype=np.uint8)
    nrm = np.zeros((S, S, 3), dtype=np.uint8)
    rgh = np.zeros((S, S), dtype=np.uint8)
    ao = np.zeros((S, S), dtype=np.uint8)
    met = np.zeros((S, S), dtype=np.uint8)

    # 1. Corniche limestone ashlar seawall (y = 0..860)
    h1 = 860
    c1, n1, r1, a1 = tile_pbr_band(pbr["masonry"], S, h1, 4, 2)
    c1 = calibrate_albedo(c1, colors["corniche_limestone"], contrast=0.88, blend_original_hue=0.2)
    # Sea-spray damp gradient toward lower portion of seawall band
    spray = np.linspace(0.0, 1.0, h1)[:, None] ** 2.2
    c1 = np.clip(c1.astype(np.float32) * (1.0 - 0.24 * spray[..., None]), 0, 255).astype(np.uint8)
    r1 = np.clip(r1.astype(np.float32) - 35.0 * spray, 95, 250).astype(np.uint8)
    alb[0:860], nrm[0:860], rgh[0:860], ao[0:860] = c1, n1, r1, a1

    # 2. Corniche promenade stone paving blocks (y = 860..1536)
    h2 = 1536 - 860
    c2, n2, r2, a2 = tile_pbr_band(pbr["paving"], S, h2, 5, 2)
    c2 = calibrate_albedo(c2, (170, 158, 144), contrast=1.05, blend_original_hue=0.25)
    alb[860:1536], nrm[860:1536], rgh[860:1536], ao[860:1536] = c2, n2, r2, a2

    # 3. Weathered marine tetrapod concrete (y = 1536..2048)
    h3 = S - 1536
    c3, n3, r3, a3 = tile_pbr_band(pbr["concrete"], S, h3, 4, 1)
    c3 = calibrate_albedo(c3, colors["stucco_weathered_gray"], contrast=1.25, blend_original_hue=0.2)
    salt = make_fBm_noise(h3, S, seed=99)
    salt_crust = np.clip((salt - 0.62) * 2.5, 0.0, 1.0)[..., None]
    c3 = np.clip(c3.astype(np.float32) * (1.0 - salt_crust * 0.2) + 218.0 * salt_crust * 0.28, 0, 255).astype(np.uint8)
    r3 = np.clip(r3.astype(np.float32) + 18.0, 140, 255).astype(np.uint8)
    alb[1536:S], nrm[1536:S], rgh[1536:S], ao[1536:S] = c3, n3, r3, a3

    Image.fromarray(alb, mode="RGB").save(OUT_DIR / "corniche_stone_albedo.png")
    Image.fromarray(nrm, mode="RGB").save(OUT_DIR / "corniche_stone_normal.png")
    Image.fromarray(np.stack([ao, rgh, met], axis=-1), mode="RGB").save(OUT_DIR / "corniche_stone_orm.png")


# ---------------------------------------------------------------------------
# Bilingual Station Signs (1024x256)
# ---------------------------------------------------------------------------
def _pick_font(candidates: list[str], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def build_station_signs(colors: dict[str, tuple[int, int, int]]) -> None:
    signs = [
        ("sign_raml_station.png", "محطة الرمل", "MAHATTET EL RAML"),
        ("sign_qaed_ibrahim.png", "جامع القائد إبراهيم", "EL QAED IBRAHIM"),
        ("sign_azarita.png", "محطة الأزاريطة", "EL AZARITA"),
    ]
    cobalt = colors["tram_raml_cobalt_blue"]      # #1F3A6D
    cream = colors["stucco_cream"]                # #EDE3D2
    sky_blue = colors["canopy_raml_blue_trim"]    # #3D85B2

    ar_font = _pick_font(
        ["C:/Windows/Fonts/tahomabd.ttf", "C:/Windows/Fonts/arialbd.ttf"], 66
    )
    en_font = _pick_font(
        ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"], 42
    )

    W, H = 1024, 256
    for filename, ar_raw, en_text in signs:
        # Subtle enamel gradient background in Raml cobalt blue
        grad = np.linspace(1.06, 0.88, H)[:, None, None]
        bg = np.clip(np.array(cobalt, dtype=np.float32)[None, None, :] * grad, 0, 255).astype(np.uint8)
        bg = np.broadcast_to(bg, (H, W, 3)).copy()
        img = Image.fromarray(bg, mode="RGB")
        draw = ImageDraw.Draw(img)

        # Cream outer border + sky-cobalt inner trim rule
        draw.rectangle([8, 8, W - 9, H - 9], outline=cream, width=6)
        draw.rectangle([20, 20, W - 21, H - 21], outline=sky_blue, width=3)

        # Corner enamel mounting rivets
        for rx, ry in [(34, 34), (W - 35, 34), (34, H - 35), (W - 35, H - 35)]:
            draw.ellipse([rx - 5, ry - 5, rx + 5, ry + 5], fill=cream, outline=sky_blue, width=1)

        # Arabic title (shaped & RTL-ordered)
        ar_shaped = shape_arabic_rtl(ar_raw)
        ar_box = draw.textbbox((0, 0), ar_shaped, font=ar_font)
        ar_w = ar_box[2] - ar_box[0]
        ar_h = ar_box[3] - ar_box[1]
        ar_x = (W - ar_w) // 2 - ar_box[0]
        ar_y = 42 - ar_box[1]
        draw.text((ar_x + 2, ar_y + 3), ar_shaped, font=ar_font, fill=(12, 24, 48))
        draw.text((ar_x, ar_y), ar_shaped, font=ar_font, fill=cream)

        # Cream divider bar
        draw.rectangle([160, 146, W - 160, 150], fill=cream)

        # English uppercase title
        en_box = draw.textbbox((0, 0), en_text, font=en_font)
        en_w = en_box[2] - en_box[0]
        en_x = (W - en_w) // 2 - en_box[0]
        en_y = 170 - en_box[1]
        draw.text((en_x + 2, en_y + 2), en_text, font=en_font, fill=(12, 24, 48))
        draw.text((en_x, en_y), en_text, font=en_font, fill=cream)

        img.save(OUT_DIR / filename)


# ---------------------------------------------------------------------------
# Credits Writer
# ---------------------------------------------------------------------------
def write_credits(pbr_assets: dict[str, DownloadedPBR]) -> None:
    lines = [
        "# Asset Credits & Licensing — Alexandria Line",
        "",
        "All third-party photo-scanned PBR materials below are released under the **CC0 1.0 Universal (Public Domain)** license and calibrated against empirical swatches in `assets/map_data/blueprints/visual_reference_brief.json` via `tools/map_compiler/build_textures.py`.",
        "",
        "## CC0 Photo-Scanned PBR Textures",
        "",
        "| Role | Asset Name | Author | Source URL | License | Maps Used |",
        "| :--- | :--- | :--- | :--- | :--- | :--- |",
    ]
    for role, asset in pbr_assets.items():
        maps_list = ", ".join(sorted(asset.maps.keys()))
        lines.append(
            f"| {role} | {asset.name} | {asset.author} | {asset.source_url} | {asset.license_name} | {maps_list} |"
        )

    lines.extend([
        "",
        "## Project-Generated Trim-Sheets & Station Signage (`CC0` / Project Original)",
        "",
        "- `assets/textures/world/alexandria_facade_albedo.png`, `_normal.png`, `_orm.png`, `_emissive_mask.png` — `2048x2048` Belle Époque & mid-rise facade trim-sheet assembled by `tools/map_compiler/build_textures.py` from CC0 plaster/concrete PBR maps + procedural architectural moldings, louvered shutters, wrought ironwork, and window emission masks.",
        "- `assets/textures/world/road_rail_albedo.png`, `_normal.png`, `_orm.png` — `2048x2048` road/rail/platform trim-sheet assembled from CC0 asphalt, granite paving, gravel ballast, concrete PBR maps + procedural tactile warning strip and hazard curb blocks.",
        "- `assets/textures/world/corniche_stone_albedo.png`, `_normal.png`, `_orm.png` — `2048x2048` Corniche seawall, promenade paving, and marine tetrapod concrete trim-sheet assembled from CC0 masonry, paving, and concrete PBR maps.",
        "- `assets/textures/world/sign_raml_station.png`, `sign_qaed_ibrahim.png`, `sign_azarita.png` — `1024x256` bilingual Arabic/English enamel station sign textures in Raml cobalt blue (`#1F3A6D`) & cream (`#EDE3D2`).",
        "",
    ])
    CREDITS_PATH.parent.mkdir(parents=True, exist_ok=True)
    CREDITS_PATH.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    colors = load_brief_colors()
    pbr_assets = fetch_all_cc0_pbr()

    print("[BUILD] Assembling 2048x2048 alexandria_facade trim-sheet...")
    build_facade_trim_sheet(pbr_assets, colors)

    print("[BUILD] Assembling 2048x2048 road_rail trim-sheet...")
    build_road_rail_trim_sheet(pbr_assets, colors)

    print("[BUILD] Assembling 2048x2048 corniche_stone trim-sheet...")
    build_corniche_stone_trim_sheet(pbr_assets, colors)

    print("[BUILD] Generating 1024x256 bilingual station signs...")
    build_station_signs(colors)

    print("[BUILD] Writing docs/CREDITS.md...")
    write_credits(pbr_assets)
    print("[DONE] All Phase 2A textures and credits generated successfully.")


if __name__ == "__main__":
    main()
