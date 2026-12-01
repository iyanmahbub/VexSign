#!/usr/bin/env python3
"""Check VexSign's iOS app-icon catalog stays square, opaque and appearance-complete."""
from __future__ import annotations

import hashlib
import json
import plistlib
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
XCASSETS = ROOT / "VexSign/Resources/Assets.xcassets"
ICONSET = XCASSETS / "AppIcon.appiconset"
INFO_PLIST = ROOT / "Config/BuildSettings/iOS/Info.plist"
EXPECTED_APPEARANCES = {None, "dark", "tinted"}
EXPECTED_STUDIO_ALTERNATES = {
    "AppIcon-StoreBlue": "AppIconPreview-StoreBlue",
    "AppIcon-SkyMint": "AppIconPreview-SkyMint",
    "AppIcon-BerrySunset": "AppIconPreview-BerrySunset",
    "AppIcon-ObsidianFrost": "AppIconPreview-ObsidianFrost",
    "AppIcon-Clear": "AppIconPreview-Clear",
}


def png_info(path: Path) -> tuple[int, int, int]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"{path.relative_to(ROOT)} is not a valid PNG")
    width, height = struct.unpack(">II", data[16:24])
    color_type = data[25]
    return width, height, color_type


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_alternate_iconsets() -> None:
    plist = plistlib.loads(INFO_PLIST.read_bytes())
    alternates = plist.get("CFBundleIcons", {}).get("CFBundleAlternateIcons", {})

    for bundle_name, preview_name in EXPECTED_STUDIO_ALTERNATES.items():
        if bundle_name not in alternates:
            raise ValueError(f"{bundle_name} missing from Info.plist CFBundleAlternateIcons")
        icon_files = alternates[bundle_name].get("CFBundleIconFiles", [])
        if icon_files != [bundle_name]:
            raise ValueError(f"{bundle_name} CFBundleIconFiles expected {[bundle_name]}, got {icon_files}")

        alt_dir = XCASSETS / f"{bundle_name}.appiconset"
        if not alt_dir.is_dir():
            raise ValueError(f"missing alternate appiconset directory: {alt_dir.relative_to(ROOT)}")
        alt_catalog = json.loads((alt_dir / "Contents.json").read_text(encoding="utf-8"))
        alt_images = alt_catalog.get("images", [])
        if not alt_images:
            raise ValueError(f"{bundle_name}.appiconset declares no images")

        seen_primary = False
        for entry in alt_images:
            if entry.get("idiom") != "universal" or entry.get("platform") != "ios":
                raise ValueError(f"{bundle_name}.appiconset entries must be universal iOS assets")
            if entry.get("size") != "1024x1024":
                raise ValueError(f"{bundle_name}.appiconset entries must declare 1024x1024")
            filename = entry.get("filename")
            if not filename:
                raise ValueError(f"{bundle_name}.appiconset entry missing filename")
            img_path = alt_dir / filename
            if not img_path.is_file():
                raise ValueError(f"missing alternate app icon image: {img_path.relative_to(ROOT)}")
            width, height, color_type = png_info(img_path)
            if (width, height) != (1024, 1024):
                raise ValueError(f"{img_path.name} is {width}x{height}, expected 1024x1024")
            if color_type != 2:
                raise ValueError(f"{img_path.name} must be opaque RGB (no pre-rounded alpha mask)")
            if not entry.get("appearances"):
                seen_primary = True
        if not seen_primary:
            raise ValueError(f"{bundle_name}.appiconset must include a default 1024x1024 entry")

        preview_dir = XCASSETS / f"{preview_name}.imageset"
        if not preview_dir.is_dir():
            raise ValueError(f"missing preview imageset: {preview_dir.relative_to(ROOT)}")
        preview_catalog = json.loads((preview_dir / "Contents.json").read_text(encoding="utf-8"))
        referenced = [e["filename"] for e in preview_catalog.get("images", []) if "filename" in e]
        if not referenced:
            raise ValueError(f"{preview_name}.imageset declares no preview bitmaps")
        for fname in referenced:
            p_img = preview_dir / fname
            if not p_img.is_file():
                raise ValueError(f"missing preview image: {p_img.relative_to(ROOT)}")
            pw, ph, _ = png_info(p_img)
            if pw != ph or pw < 120:
                raise ValueError(f"{p_img.name} is {pw}x{ph}, expected square >=120px preview")


def main() -> int:
    catalog = json.loads((ICONSET / "Contents.json").read_text(encoding="utf-8"))
    images = catalog.get("images", [])
    appearances: dict[str | None, Path] = {}

    for entry in images:
        appearance = None
        for item in entry.get("appearances", []):
            if item.get("appearance") == "luminosity":
                appearance = item.get("value")
        if appearance in appearances:
            raise ValueError(f"duplicate iOS icon appearance: {appearance}")
        if entry.get("idiom") != "universal" or entry.get("platform") != "ios":
            raise ValueError("app icons must be universal iOS assets")
        if entry.get("size") != "1024x1024":
            raise ValueError("app icon catalog entries must declare 1024x1024")

        path = ICONSET / entry["filename"]
        if not path.is_file():
            raise ValueError(f"missing app icon image: {path.relative_to(ROOT)}")
        width, height, color_type = png_info(path)
        if (width, height) != (1024, 1024):
            raise ValueError(f"{path.name} is {width}x{height}, expected 1024x1024")
        if color_type != 2:
            raise ValueError(f"{path.name} must be opaque RGB (no pre-rounded alpha mask)")
        appearances[appearance] = path

    if set(appearances) != EXPECTED_APPEARANCES:
        raise ValueError(f"expected standard/dark/tinted icon variants, got {set(appearances)}")

    standard = digest(appearances[None])
    for relative in (
        "VexSign/Resources/icon.png",
        "VexSign/Resources/Assets.xcassets/AppLogo.imageset/AppLogo.png",
        "VexSign/Resources/Assets.xcassets/Glyph.imageset/vexsign.png",
    ):
        path = ROOT / relative
        if digest(path) != standard:
            raise ValueError(f"brand asset drift: {relative} differs from the standard iOS icon")

    if digest(appearances["dark"]) == standard or digest(appearances["tinted"]) == standard:
        raise ValueError("dark and tinted appearances must retain their own treatments")

    check_alternate_iconsets()

    print(
        "iOS icon catalog: 1024px opaque standard/dark/tinted assets, "
        f"{len(EXPECTED_STUDIO_ALTERNATES)} verified alternate iconsets, and synchronized VexSign marks"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
