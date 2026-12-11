#!/usr/bin/env python3
"""Export the Wireloom app icon PNGs from the SVG masters into the asset catalogs.

Reads each AppIcon.appiconset/Contents.json and writes a PNG for every entry, at the
pixel size that entry asks for, so file names and sizes always match the catalog.

Requirements: ImageMagick 7 (`magick`) built with librsvg, and Pillow.
Usage, from the repository root: python3 Design/AppIcon/export.py
"""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
MASTERS = Path(__file__).resolve().parent / "masters"

# Below or at this pixel size the flat cut is used instead of the full illustration.
FLAT_MAX_PIXELS = 32

# macOS icon grid on a 1024 canvas: an 824 rounded square with a soft shadow.
MAC_CANVAS = 1024
MAC_SHAPE = 824
MAC_RADIUS = 185
MAC_SHADOW_OFFSET = 10
MAC_SHADOW_BLUR = 12
MAC_SHADOW_ALPHA = 0.3

_render_cache = {}


def render(master: str) -> Image.Image:
	"""Render a master SVG to a 1024 px RGBA image."""
	if master not in _render_cache:
		with tempfile.TemporaryDirectory() as directory:
			out = Path(directory) / "render.png"
			subprocess.run(
				["magick", "-background", "none", str(MASTERS / f"{master}.svg"), "-resize", "1024x1024", str(out)],
				check=True)
			_render_cache[master] = Image.open(out).convert("RGBA")
	return _render_cache[master]


def square(master: str, pixels: int) -> Image.Image:
	"""Full-bleed opaque square, for iOS and the widget. The system applies the mask."""
	image = render(master).resize((pixels, pixels), Image.LANCZOS)
	return image.convert("RGB")


def mac(master: str, pixels: int) -> Image.Image:
	"""macOS icon: artwork masked to a rounded square with margin and shadow."""
	scale = 4
	mask = Image.new("L", (MAC_SHAPE * scale, MAC_SHAPE * scale), 0)
	ImageDraw.Draw(mask).rounded_rectangle(
		(0, 0, MAC_SHAPE * scale - 1, MAC_SHAPE * scale - 1), radius=MAC_RADIUS * scale, fill=255)
	mask = mask.resize((MAC_SHAPE, MAC_SHAPE), Image.LANCZOS)

	art = render(master).resize((MAC_SHAPE, MAC_SHAPE), Image.LANCZOS)
	art.putalpha(ImageChops.multiply(art.getchannel("A"), mask))

	inset = (MAC_CANVAS - MAC_SHAPE) // 2
	canvas = Image.new("RGBA", (MAC_CANVAS, MAC_CANVAS), (0, 0, 0, 0))

	shadow_alpha = Image.new("L", (MAC_CANVAS, MAC_CANVAS), 0)
	shadow_alpha.paste(mask.point(lambda value: int(value * MAC_SHADOW_ALPHA)), (inset, inset + MAC_SHADOW_OFFSET))
	shadow_alpha = shadow_alpha.filter(ImageFilter.GaussianBlur(MAC_SHADOW_BLUR))
	shadow = Image.new("RGBA", (MAC_CANVAS, MAC_CANVAS), (0, 0, 0, 255))
	shadow.putalpha(shadow_alpha)

	canvas.alpha_composite(shadow)
	canvas.alpha_composite(art, (inset, inset))
	return canvas.resize((pixels, pixels), Image.LANCZOS)


def pixels_for(entry: dict) -> int:
	size = float(entry["size"].split("x")[0])
	scale = float(entry.get("scale", "1x").rstrip("x"))
	return round(size * scale)


def master_for(entry: dict, pixels: int) -> str:
	for appearance in entry.get("appearances", []):
		if appearance.get("value") == "dark":
			return "icon-full-dark"
		if appearance.get("value") == "tinted":
			return "icon-full-tinted"
	return "icon-flat" if pixels <= FLAT_MAX_PIXELS else "icon-full"


def export(catalog: str) -> int:
	iconset = ROOT / catalog / "AppIcon.appiconset"
	contents = json.loads((iconset / "Contents.json").read_text())
	written = set()
	for entry in contents["images"]:
		filename = entry.get("filename")
		if not filename or filename in written:
			continue
		pixels = pixels_for(entry)
		master = master_for(entry, pixels)
		image = mac(master, pixels) if entry.get("idiom") == "mac" else square(master, pixels)
		image.save(iconset / filename, optimize=True)
		written.add(filename)
		print(f"{catalog}: {filename} {pixels}px from {master}")
	return len(written)


def main() -> int:
	total = 0
	for catalog in ("Mac/Resources/Assets.xcassets", "iOS/Resources/Assets.xcassets", "Widget/Assets.xcassets"):
		total += export(catalog)
	print(f"Wrote {total} files.")
	return 0


if __name__ == "__main__":
	sys.exit(main())
