#!/usr/bin/env python3
"""Fetch extra CC0 PBR texture sets and 3D models from the Poly Haven API.

Downloads:
- 2 PBR texture sets (2K .jpg: albedo, normal_gl, rough, ao) into:
  - assets/textures/pbr/grass/ (leafy_grass)
  - assets/textures/pbr/brick/ (red_brick_03)
- 4 CC0 3D models (1K glTF + bin + textures) into assets/models/cc0/<slug>/:
  - grass_medium_01
  - fern_02
  - CoffeeCart_01
  - fire_hydrant

If a PBR asset lacks a standalone AO map but provides an ARM map, the red channel
is extracted into ao.jpg using Pillow.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

USER_AGENT = "AlexandriaLineGame/1.0"
POLYHAVEN_ASSETS_URL = "https://api.polyhaven.com/assets?t={asset_type}"
POLYHAVEN_FILES_URL = "https://api.polyhaven.com/files/{slug}"
MIN_VALID_IMAGE_BYTES = 10 * 1024
MIN_VALID_FILE_BYTES = 256

PBR_TARGETS: list[dict[str, str]] = [
    {
        "set_name": "grass",
        "slug": "leafy_grass",
        "resolution": "2k",
        "format": "jpg",
        "role": "Rich green Mediterranean park grass and turf",
    },
    {
        "set_name": "brick",
        "slug": "red_brick_03",
        "resolution": "2k",
        "format": "jpg",
        "role": "Weathered brown/red brick for Mahatet El Raml clock tower",
    },
]

MODEL_TARGETS: list[dict[str, str]] = [
    {
        "slug": "grass_medium_01",
        "resolution": "1k",
        "role": "Park grass foliage tufts",
    },
    {
        "slug": "fern_02",
        "resolution": "1k",
        "role": "Mediterranean park fern foliage",
    },
    {
        "slug": "CoffeeCart_01",
        "resolution": "1k",
        "role": "Alexandrian street vendor coffee cart prop",
    },
    {
        "slug": "fire_hydrant",
        "resolution": "1k",
        "role": "Urban street fire hydrant prop",
    },
]

MAP_KEY_MAPPING: dict[str, str] = {
    "albedo": "Diffuse",
    "normal_gl": "nor_gl",
    "rough": "Rough",
    "ao": "AO",
}


def fetch_json(url: str) -> dict[str, Any]:
    """Fetch and parse JSON from a Poly Haven API endpoint."""
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download_bytes(url: str) -> bytes:
    """Download raw bytes from URL with required User-Agent header."""
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=120) as resp:
        return resp.read()


def md5_matches(path: Path, expected_md5: str | None, min_bytes: int) -> bool:
    """Return True if file exists, exceeds min_bytes, and matches expected MD5."""
    if not path.is_file() or path.stat().st_size <= min_bytes:
        return False
    if not expected_md5:
        return True
    digest = hashlib.md5(path.read_bytes()).hexdigest()
    return digest.lower() == expected_md5.lower()


def download_file_verified(
    url: str,
    dest: Path,
    expected_md5: str | None = None,
    force: bool = False,
    min_bytes: int = MIN_VALID_IMAGE_BYTES,
) -> tuple[bool, int]:
    """Download a file to dest and verify MD5 + minimum size. Returns (downloaded, size)."""
    if not force and md5_matches(dest, expected_md5, min_bytes):
        return False, dest.stat().st_size

    dest.parent.mkdir(parents=True, exist_ok=True)
    data = download_bytes(url)
    if len(data) <= min_bytes:
        raise RuntimeError(f"Downloaded file too small ({len(data)} bytes): {url}")
    if expected_md5:
        actual_md5 = hashlib.md5(data).hexdigest()
        if actual_md5.lower() != expected_md5.lower():
            raise RuntimeError(
                f"MD5 mismatch for {dest.name}: expected {expected_md5}, got {actual_md5}"
            )
    dest.write_bytes(data)
    return True, len(data)


def extract_ao_from_arm(arm_bytes: bytes, dest: Path) -> int:
    """Extract the R (AO) channel from an ARM texture using Pillow."""
    from PIL import Image

    with Image.open(io.BytesIO(arm_bytes)) as img:
        rgb = img.convert("RGB")
        ao_channel = rgb.getchannel("R")
        dest.parent.mkdir(parents=True, exist_ok=True)
        ao_channel.save(dest, quality=95)

    size = dest.stat().st_size
    if size <= MIN_VALID_IMAGE_BYTES:
        raise RuntimeError(f"Extracted AO file too small ({size} bytes): {dest}")
    return size


def resolve_map_entry(
    files_meta: dict[str, Any],
    map_key: str,
    preferred_res: str,
    preferred_fmt: str,
) -> tuple[str, str, dict[str, Any]] | None:
    """Locate a map entry (url, md5, size) in Poly Haven files metadata."""
    map_dict = files_meta.get(map_key)
    if not isinstance(map_dict, dict):
        return None
    for res in (preferred_res, "2k", "1k"):
        res_dict = map_dict.get(res)
        if not isinstance(res_dict, dict):
            continue
        for fmt in (preferred_fmt, "jpg", "png"):
            entry = res_dict.get(fmt)
            if isinstance(entry, dict) and "url" in entry:
                return res, fmt, entry
    return None


def resolve_gltf_entry(
    files_meta: dict[str, Any],
    preferred_res: str,
) -> tuple[str, dict[str, Any]] | None:
    """Locate a glTF bundle entry in Poly Haven model files metadata."""
    gltf_dict = files_meta.get("gltf")
    if not isinstance(gltf_dict, dict):
        return None
    for res in (preferred_res, "1k", "2k"):
        res_dict = gltf_dict.get(res)
        if not isinstance(res_dict, dict):
            continue
        entry = res_dict.get("gltf")
        if isinstance(entry, dict) and "url" in entry:
            return res, entry
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--force",
        action="store_true",
        help="Re-download files even if already present and verified.",
    )
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parents[2]
    pbr_dir = repo_root / "assets" / "textures" / "pbr"
    models_dir = repo_root / "assets" / "models" / "cc0"

    print("Querying Poly Haven texture & model catalogs...")
    try:
        tex_catalog = fetch_json(POLYHAVEN_ASSETS_URL.format(asset_type="textures"))
        model_catalog = fetch_json(POLYHAVEN_ASSETS_URL.format(asset_type="models"))
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        print(f"ERROR: Failed to reach Poly Haven API: {exc}", file=sys.stderr)
        return 1

    for item in PBR_TARGETS:
        if item["slug"] not in tex_catalog:
            print(f"ERROR: Texture slug not found: {item['slug']}", file=sys.stderr)
            return 1
    for item in MODEL_TARGETS:
        if item["slug"] not in model_catalog:
            print(f"ERROR: Model slug not found: {item['slug']}", file=sys.stderr)
            return 1

    manifest: dict[str, Any] = {"pbr_sets": [], "models": []}
    total_bytes = 0

    print("\n--- Downloading Extra 2K PBR Texture Sets ---")
    for item in PBR_TARGETS:
        set_name = item["set_name"]
        slug = item["slug"]
        res = item["resolution"]
        fmt = item["format"]
        set_dir = pbr_dir / set_name
        files_meta = fetch_json(POLYHAVEN_FILES_URL.format(slug=slug))

        set_files: dict[str, str] = {}
        set_bytes = 0

        for out_stem, ph_key in MAP_KEY_MAPPING.items():
            resolved = resolve_map_entry(files_meta, ph_key, res, fmt)
            if resolved is not None:
                used_res, used_fmt, entry = resolved
                dest = set_dir / f"{out_stem}.{used_fmt}"
                downloaded, size = download_file_verified(
                    entry["url"],
                    dest,
                    entry.get("md5"),
                    force=args.force,
                    min_bytes=MIN_VALID_IMAGE_BYTES,
                )
                set_bytes += size
                set_files[out_stem] = str(dest.relative_to(repo_root)).replace("\\", "/")
                status = "downloaded" if downloaded else "cached"
                print(
                    f"  [{status}] {dest.relative_to(repo_root)} "
                    f"({used_res} {used_fmt}, {size / (1024 * 1024):.2f} MB)"
                )
            elif out_stem == "ao":
                arm_resolved = resolve_map_entry(files_meta, "arm", res, fmt)
                if arm_resolved is None:
                    print(f"ERROR: Neither AO nor ARM map for {slug}", file=sys.stderr)
                    return 1
                used_res, used_fmt, arm_entry = arm_resolved
                dest = set_dir / f"ao.{used_fmt}"
                if args.force or not dest.is_file() or dest.stat().st_size <= MIN_VALID_IMAGE_BYTES:
                    arm_bytes = download_bytes(arm_entry["url"])
                    size = extract_ao_from_arm(arm_bytes, dest)
                    status = "extracted-from-arm"
                else:
                    size = dest.stat().st_size
                    status = "cached"
                set_bytes += size
                set_files[out_stem] = str(dest.relative_to(repo_root)).replace("\\", "/")
                print(
                    f"  [{status}] {dest.relative_to(repo_root)} "
                    f"({used_res} {used_fmt}, {size / (1024 * 1024):.2f} MB)"
                )
            else:
                print(f"ERROR: Map '{ph_key}' not found for '{slug}'", file=sys.stderr)
                return 1

        total_bytes += set_bytes
        cat_entry = tex_catalog[slug]
        manifest["pbr_sets"].append(
            {
                "set_name": set_name,
                "slug": slug,
                "name": cat_entry.get("name", slug),
                "authors": cat_entry.get("authors", {}),
                "files": set_files,
                "size_bytes": set_bytes,
            }
        )

    print("\n--- Downloading CC0 3D Models (glTF) ---")
    for item in MODEL_TARGETS:
        slug = item["slug"]
        res = item["resolution"]
        model_dir = models_dir / slug
        files_meta = fetch_json(POLYHAVEN_FILES_URL.format(slug=slug))

        resolved = resolve_gltf_entry(files_meta, res)
        if resolved is None:
            print(f"ERROR: glTF entry not found for model '{slug}'", file=sys.stderr)
            return 1
        used_res, gltf_entry = resolved

        gltf_filename = Path(gltf_entry["url"]).name
        gltf_dest = model_dir / gltf_filename
        downloaded, size = download_file_verified(
            gltf_entry["url"],
            gltf_dest,
            gltf_entry.get("md5"),
            force=args.force,
            min_bytes=MIN_VALID_FILE_BYTES,
        )
        model_bytes = size
        model_files = [str(gltf_dest.relative_to(repo_root)).replace("\\", "/")]
        status = "downloaded" if downloaded else "cached"
        print(
            f"  [{status}] {gltf_dest.relative_to(repo_root)} "
            f"({used_res}, {size / 1024:.1f} KB)"
        )

        includes = gltf_entry.get("include", {})
        for rel_path, inc_entry in includes.items():
            inc_dest = model_dir / rel_path
            downloaded, size = download_file_verified(
                inc_entry["url"],
                inc_dest,
                inc_entry.get("md5"),
                force=args.force,
                min_bytes=MIN_VALID_FILE_BYTES,
            )
            model_bytes += size
            model_files.append(str(inc_dest.relative_to(repo_root)).replace("\\", "/"))
            status = "downloaded" if downloaded else "cached"
            print(
                f"  [{status}] {inc_dest.relative_to(repo_root)} "
                f"({size / 1024:.1f} KB)"
            )

        total_bytes += model_bytes
        cat_entry = model_catalog[slug]
        manifest["models"].append(
            {
                "slug": slug,
                "name": cat_entry.get("name", slug),
                "authors": cat_entry.get("authors", {}),
                "resolution": used_res,
                "gltf_path": str(gltf_dest.relative_to(repo_root)).replace("\\", "/"),
                "files": model_files,
                "size_bytes": model_bytes,
            }
        )

    print(f"\nTotal extra asset footprint: {total_bytes / (1024 * 1024):.2f} MB")
    print("Manifest JSON:")
    print(json.dumps(manifest, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
