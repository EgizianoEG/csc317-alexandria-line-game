#!/usr/bin/env python3
"""Fetch CC0 HDRIs and PBR texture sets from the Poly Haven API.

Downloads:
- 2 HDRIs (2K .exr) into assets/hdris/
- 6 PBR texture sets (2K .jpg: albedo, normal_gl, rough, ao) into assets/textures/pbr/<set_name>/

If a PBR asset lacks a standalone AO map but provides an ARM map, the red channel
is extracted into ao.jpg using Pillow when available.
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
MIN_VALID_BYTES = 10 * 1024

HDRI_TARGETS: list[dict[str, str]] = [
    {
        "filename": "alexandria_day.exr",
        "slug": "kloofendal_48d_partly_cloudy_puresky",
        "resolution": "2k",
        "format": "exr",
        "role": "Daylight clear/partly-cloudy sky",
    },
    {
        "filename": "alexandria_golden_hour.exr",
        "slug": "qwantani_sunset_puresky",
        "resolution": "2k",
        "format": "exr",
        "role": "Warm Mediterranean coastal sunset sky",
    },
]

PBR_TARGETS: list[dict[str, str]] = [
    {
        "set_name": "asphalt",
        "slug": "asphalt_04",
        "resolution": "2k",
        "format": "jpg",
        "role": "Weathered road asphalt",
    },
    {
        "set_name": "ballast",
        "slug": "gravel_floor",
        "resolution": "2k",
        "format": "jpg",
        "role": "Crushed stone/gravel track ballast",
    },
    {
        "set_name": "cobble",
        "slug": "cobblestone_floor_08",
        "resolution": "2k",
        "format": "jpg",
        "role": "Granite setts for Raml Station plaza",
    },
    {
        "set_name": "paving",
        "slug": "concrete_pavers",
        "resolution": "2k",
        "format": "jpg",
        "role": "Sidewalk and urban concrete pavers",
    },
    {
        "set_name": "limestone",
        "slug": "sandstone_blocks_05",
        "resolution": "2k",
        "format": "jpg",
        "role": "Corniche seawall parapet and promenade stone",
    },
    {
        "set_name": "plaster",
        "slug": "plastered_wall",
        "resolution": "2k",
        "format": "jpg",
        "role": "Weathered Alexandrian building facade stucco/plaster",
    },
]

# Output map filename (without extension) -> Poly Haven map key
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


def md5_matches(path: Path, expected_md5: str | None) -> bool:
    """Return True if file exists, exceeds minimum size, and matches expected MD5."""
    if not path.is_file() or path.stat().st_size <= MIN_VALID_BYTES:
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
) -> tuple[bool, int]:
    """Download a file to dest and verify MD5 + minimum size. Returns (downloaded, size)."""
    if not force and md5_matches(dest, expected_md5):
        return False, dest.stat().st_size

    dest.parent.mkdir(parents=True, exist_ok=True)
    data = download_bytes(url)
    if len(data) <= MIN_VALID_BYTES:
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
    try:
        from PIL import Image
    except ImportError as exc:
        raise RuntimeError(
            "AO map is missing and Pillow (PIL) is not installed to extract R from ARM."
        ) from exc

    with Image.open(io.BytesIO(arm_bytes)) as img:
        rgb = img.convert("RGB")
        ao_channel = rgb.getchannel("R")
        dest.parent.mkdir(parents=True, exist_ok=True)
        ao_channel.save(dest, quality=95)

    size = dest.stat().st_size
    if size <= MIN_VALID_BYTES:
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


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--force",
        action="store_true",
        help="Re-download files even if already present and verified.",
    )
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parents[2]
    hdris_dir = repo_root / "assets" / "hdris"
    pbr_dir = repo_root / "assets" / "textures" / "pbr"

    print("Querying Poly Haven asset catalogs...")
    try:
        hdri_catalog = fetch_json(POLYHAVEN_ASSETS_URL.format(asset_type="hdris"))
        tex_catalog = fetch_json(POLYHAVEN_ASSETS_URL.format(asset_type="textures"))
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        print(f"ERROR: Failed to reach Poly Haven API: {exc}", file=sys.stderr)
        return 1

    # Verify all target slugs exist before downloading
    for item in HDRI_TARGETS:
        if item["slug"] not in hdri_catalog:
            print(f"ERROR: HDRI slug not found in Poly Haven API: {item['slug']}", file=sys.stderr)
            return 1
    for item in PBR_TARGETS:
        if item["slug"] not in tex_catalog:
            print(f"ERROR: Texture slug not found in Poly Haven API: {item['slug']}", file=sys.stderr)
            return 1

    manifest: dict[str, Any] = {"hdris": [], "pbr_sets": []}
    total_bytes = 0

    print("\n--- Downloading HDRIs ---")
    for item in HDRI_TARGETS:
        slug = item["slug"]
        res = item["resolution"]
        fmt = item["format"]
        dest = hdris_dir / item["filename"]

        files_meta = fetch_json(POLYHAVEN_FILES_URL.format(slug=slug))
        entry = files_meta.get("hdri", {}).get(res, {}).get(fmt)
        if not isinstance(entry, dict) or "url" not in entry:
            print(f"ERROR: Missing {res} {fmt} HDRI entry for {slug}", file=sys.stderr)
            return 1

        downloaded, size = download_file_verified(
            entry["url"], dest, entry.get("md5"), force=args.force
        )
        total_bytes += size
        status = "downloaded" if downloaded else "cached"
        print(f"  [{status}] {dest.relative_to(repo_root)} ({size / (1024 * 1024):.2f} MB)")

        cat_entry = hdri_catalog[slug]
        manifest["hdris"].append(
            {
                "path": str(dest.relative_to(repo_root)).replace("\\", "/"),
                "slug": slug,
                "name": cat_entry.get("name", slug),
                "authors": cat_entry.get("authors", {}),
                "size_bytes": size,
            }
        )

    print("\n--- Downloading PBR Texture Sets ---")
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
                    entry["url"], dest, entry.get("md5"), force=args.force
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
                    print(
                        f"ERROR: Neither AO nor ARM map available for {slug}",
                        file=sys.stderr,
                    )
                    return 1
                used_res, used_fmt, arm_entry = arm_resolved
                dest = set_dir / f"ao.{used_fmt}"
                if args.force or not dest.is_file() or dest.stat().st_size <= MIN_VALID_BYTES:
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
                print(
                    f"ERROR: Map '{ph_key}' not found for texture '{slug}'",
                    file=sys.stderr,
                )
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

    print(f"\nTotal asset footprint: {total_bytes / (1024 * 1024):.2f} MB")
    print("Manifest JSON:")
    print(json.dumps(manifest, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
