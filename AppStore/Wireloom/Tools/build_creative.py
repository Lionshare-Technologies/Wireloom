#!/usr/bin/env python3
"""Builds the three App Store "Header and Search Results" creative assets.

    python3 build_creative.py            # final PNGs: universal.png, header.png, search-results.png
    python3 build_creative.py --overlay  # also writes work/<name>-overlay.png with the safe area outlined

Each asset is an HTML page rendered by headless Firefox at CSS size = pixel size,
then flattened to opaque RGB with Pillow. Fonts and the icon come straight from the
approved website repo (read-only).
"""
import os
import subprocess
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "work")
WEB = "/home/dev/Documents/GitHub/wireloom-web/public"
PROFILE = os.path.join(WORK, "ffprofile")

# name: canvas W, H, safe x, y, w, h, then layout numbers (all px)
ASSETS = {
	"universal": dict(W=5244, H=2950, sx=1921, sy=660, sw=1402, sh=962,
		motto="Your news,<br>woven<br>together.", motto_px=118, brand_px=62, icon_px=94,
		plot_w=760, plot_em=39.5, gap=52, pitch=44, pad=(36, 14)),
	"header": dict(W=3840, H=1646, sx=1097, sy=493, sw=1646, sh=661,
		motto="Your news,<br>woven together.", motto_px=104, brand_px=58, icon_px=88,
		plot_w=730, plot_em=37.5, gap=84, pitch=36, pad=(22, 14)),
	"search-results": dict(W=3840, H=2560, sx=836, sy=765, sw=2168, sh=1030,
		motto="Your news,<br>woven together.", motto_px=140, brand_px=78, icon_px=120,
		plot_w=1000, plot_em=52, gap=110, pitch=48, pad=(40, 20)),
}

LEAN = ["#4F86E8", "#9DBDF0", "#B5B1A6", "#F2B77E", "#E0762A"]  # dark-appearance lean colours


def weave_svg(a):
	"""Plain-weave background: faint ink threads everywhere, one ribbon of five lean-coloured weft threads."""
	W, H, p = a["W"], a["H"], a["pitch"]
	t = p * 0.42                    # thread thickness
	d = p * 1.12 - t                # dash length (round caps add t)
	rt = p * 0.5                    # ribbon thread thickness
	rd = p * 4.12 - rt              # ribbon threads float over four warps, under one
	cx, cy = a["sx"] + a["sw"] / 2, a["sy"] + a["sh"] / 2
	# Grid origin: the ribbon's middle row sits on the safe area's vertical centre.
	j_mid = round(cy / p)
	oy = cy - j_mid * p
	ox = cx - round(cx / p) * p
	rows = range(-1, int(H / p) + 3)
	cols = range(-1, int(W / p) + 3)
	ribbon = {j_mid - 2 + k: LEAN[k] for k in range(5)}
	weft, colour, warp = [], [], []
	for j in rows:
		y = oy + j * p
		off = d / 2 - (0 if j % 2 == 0 else p)
		line = f'<line x1="0" y1="{y:.2f}" x2="{W}" y2="{y:.2f}" stroke-dashoffset="{off:.2f}"'
		if j in ribbon:
			k = j - (j_mid - 2)
			colour.append(f'<line x1="0" y1="{y:.2f}" x2="{W}" y2="{y:.2f}" stroke-dashoffset="{rd / 2 - ((k * 2) % 5) * p:.2f}" stroke="{ribbon[j]}"/>')
		else:
			weft.append(line + "/>")
	for i in cols:
		x = ox + i * p
		off = d / 2 - (p if i % 2 == 0 else 0)
		warp.append(f'<line x1="{x:.2f}" y1="0" x2="{x:.2f}" y2="{H}" stroke-dashoffset="{off:.2f}"/>')
	dash = f'stroke-width="{t:.2f}" stroke-linecap="round" stroke-dasharray="{d:.2f} {2 * p - d:.2f}" fill="none"'
	# The ribbon is fully visible at the canvas edges and gone before it reaches the safe area.
	m0 = max(0.0, (a["sx"] - 0.5 * a["sw"]) / W)
	m1 = (a["sx"] - 0.02 * a["sw"]) / W
	m2 = (a["sx"] + 0.93 * a["sw"]) / W
	m3 = min(1.0, (a["sx"] + 1.36 * a["sw"]) / W)
	return f'''<svg class="weave" xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs>
<radialGradient id="glow" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{max(W, H) * 0.62:.0f}">
<stop offset="0" stop-color="#1D2A3D"/><stop offset="0.45" stop-color="#141D29"/><stop offset="1" stop-color="#0B1119"/>
</radialGradient>
<linearGradient id="fadeX" x1="0" x2="1" y1="0" y2="0">
<stop offset="0" stop-color="#fff"/><stop offset="{m0:.4f}" stop-color="#fff"/><stop offset="{m1:.4f}" stop-color="#000"/>
<stop offset="{m2:.4f}" stop-color="#000"/><stop offset="{m3:.4f}" stop-color="#fff"/><stop offset="1" stop-color="#fff"/>
</linearGradient>
<radialGradient id="fadeR" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{a["sw"] * 1.15:.0f}" gradientTransform="translate(0 {cy * (1 - 0.8):.1f}) scale(1 0.8)">
<stop offset="0" stop-color="#3a3a3a"/><stop offset="0.55" stop-color="#555"/><stop offset="1" stop-color="#fff"/>
</radialGradient>
<mask id="mx" maskUnits="userSpaceOnUse" x="0" y="0" width="{W}" height="{H}"><rect width="{W}" height="{H}" fill="url(#fadeX)"/></mask>
<mask id="mr" maskUnits="userSpaceOnUse" x="0" y="0" width="{W}" height="{H}"><rect width="{W}" height="{H}" fill="url(#fadeR)"/></mask>
</defs>
<rect width="{W}" height="{H}" fill="url(#glow)"/>
<g mask="url(#mr)">
<g {dash} stroke="#F6F3EC" stroke-opacity="0.05">{"".join(weft)}</g>
<g {dash} stroke="#8FB2F0" stroke-opacity="0.055">{"".join(warp)}</g>
</g>
<g mask="url(#mx)"><g stroke-width="{rt:.2f}" stroke-linecap="round" stroke-dasharray="{rd:.2f} {5 * p - rd:.2f}" fill="none">{"".join(colour)}</g></g>
</svg>'''


def tile(letter, ring=False):
	return f'<span class="tile{" ring" if ring else ""}"><b>{letter}</b></span>'


def plot_html():
	"""The shipped Coverage spectrum plot (gap variant), same structure and proportions as
	Shared/Stories/ArticleCoverageSection: stacked source tiles, five-segment lean track,
	Left / Center / Right totals, hollow rings and an outlined 0 for the gap."""
	cols = [
		[("L", 0), ("F", 0)],
		[("E", 0), ("P", 0), ("O", 1)],
		[("M", 0), ("H", 0), ("K", 1)],
		[("C", 1), ("R", 1), ("W", 1)],
		[("S", 1), ("A", 1)],
	]
	col_html = "".join(
		f'<span class="col" style="grid-column:{i + 1}">' + "".join(tile(l, r) for l, r in c) + "</span>"
		for i, c in enumerate(cols))
	segs = "".join(f'<i style="background:{c}"{" class=off" if k > 2 else ""}></i>' for k, c in enumerate(LEAN))
	return f'''<div class="plot">
<span class="cols"><span class="zone"></span>{col_html}</span>
<span class="track">{segs}</span>
<span class="labels"><span>Left</span><span>Lean Left</span><span>Center</span><span>Lean Right</span><span>Right</span></span>
<span class="sides">
<span class="side"><span class="num">4<small> of 5</small></span><span class="name">Left</span></span>
<span class="side"><span class="num">2<small> of 3</small></span><span class="name">Center</span></span>
<span class="side gap"><span class="num"><span class="zero">0</span><small> of 5</small></span><span class="name">Right</span></span>
</span>
</div>'''


def page(name, overlay=False):
	a = ASSETS[name]
	icon = open(os.path.join(WEB, "img", "icon.svg")).read().split("?>", 1)[1]
	icon = icon.replace("<svg ", '<svg class="icon" ', 1)
	ov = ""
	if overlay:
		ov = f'<div class="safe"></div>'
	return f'''<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: "Pridi"; src: url("file://{WEB}/fonts/Pridi-400.woff2") format("woff2"); font-weight: 400; }}
@font-face {{ font-family: "IBM Plex Sans"; src: url("file://{WEB}/fonts/IBMPlexSans-var.woff2") format("woff2"); font-weight: 400 700; }}
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
html, body {{ width: {a["W"]}px; height: {a["H"]}px; overflow: hidden; background: #0B1119; }}
body {{ position: relative; color: #F6F3EC; font-family: "IBM Plex Sans", sans-serif; -moz-osx-font-smoothing: grayscale; }}
.weave {{ position: absolute; left: 0; top: 0; display: block; }}
.art {{ position: absolute; left: {a["sx"]}px; top: {a["sy"]}px; width: {a["sw"]}px; height: {a["sh"]}px;
	padding: {a["pad"][0]}px {a["pad"][1]}px; display: flex; align-items: center; justify-content: center; gap: {a["gap"]}px; }}
.safe {{ position: absolute; left: {a["sx"]}px; top: {a["sy"]}px; width: {a["sw"]}px; height: {a["sh"]}px;
	outline: {max(4, a["W"] // 640)}px dashed #FF3D7F; outline-offset: 0; }}
.words {{ flex: none; display: flex; flex-direction: column; align-items: flex-start; }}
.brand {{ display: flex; align-items: center; gap: {a["icon_px"] * 0.26:.1f}px; font-family: "Pridi", serif; font-weight: 400;
	font-size: {a["brand_px"]}px; line-height: 1; letter-spacing: -0.005em; margin-bottom: {a["motto_px"] * 0.42:.1f}px; }}
.icon {{ display: block; width: {a["icon_px"]}px; height: {a["icon_px"]}px; border-radius: 22.5%;
	box-shadow: 0 {a["icon_px"] * 0.12:.1f}px {a["icon_px"] * 0.3:.1f}px rgba(0,0,0,0.5), 0 0 0 {max(1.5, a["icon_px"] / 60):.1f}px rgba(246,243,236,0.14); }}
.motto {{ font-family: "Pridi", serif; font-weight: 400; font-size: {a["motto_px"]}px; line-height: 1.07; letter-spacing: -0.015em; white-space: nowrap; }}

/* Spectrum plot. Proportions follow the shipped CSS (em-based), drawn in the dark appearance. */
.plot {{ flex: none; width: {a["plot_w"]}px; font-size: {a["plot_em"]}px; line-height: 1.3; color: #F6F3EC;
	background: #1C2735; border-radius: 1.3em; padding: 1.0em 0.95em 0.95em;
	box-shadow: 0 1.4em 3.2em -1em rgba(0,0,0,0.75), 0 0.1em 0.3em rgba(0,0,0,0.3), inset 0 0 0 0.05em #2E3B4E; }}
.plot span, .plot i {{ display: block; }}
.cols {{ display: grid !important; grid-template-columns: repeat(5, minmax(0, 1fr)); align-items: end; }}
.col {{ grid-row: 1; display: flex !important; flex-direction: column-reverse; align-items: center; gap: 0.3em; padding: 0.5em 0; }}
.zone {{ grid-row: 1; grid-column: 4 / 6; align-self: stretch; margin: 0 0.2em; border: 0.09em dashed rgba(246,243,236,0.4); border-bottom: none; border-radius: 0.8em 0.8em 0 0; }}
.tile {{ display: flex !important; align-items: center; justify-content: center; width: 1.9em; height: 1.9em; border-radius: 26%; background: rgba(246,243,236,0.13); }}
.tile b {{ font-size: 0.88em; line-height: 1; font-weight: 700; color: rgba(246,243,236,0.66); }}
.tile.ring {{ background: transparent; border-radius: 50%; box-shadow: inset 0 0 0 0.09em rgba(246,243,236,0.4); }}
.tile.ring b {{ color: rgba(246,243,236,0.42); }}
.track {{ display: grid !important; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 0.2em; }}
.track i {{ height: 0.5em; border-radius: 0.25em; }}
.track i.off {{ opacity: 0.28; }}
.labels {{ display: grid !important; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 0.2em; margin-top: 0.4em; font-size: 0.7em; line-height: 1.25; text-align: center; white-space: nowrap; color: rgba(246,243,236,0.7); }}
.sides {{ display: grid !important; grid-template-columns: 2fr 1fr 2fr; gap: 0.2em; margin-top: 0.75em; }}
.side {{ margin: 0 0.25em; padding-top: 0.4em; border-top: 0.09em solid rgba(246,243,236,0.36); text-align: center; }}
.num {{ font-size: 2.3em; line-height: 1.06; font-weight: 700; letter-spacing: -0.01em; white-space: nowrap; }}
.num small {{ display: inline; font-size: 0.43em; font-weight: 600; letter-spacing: 0; color: rgba(246,243,236,0.66); }}
.num .zero {{ display: inline; color: transparent; -webkit-text-stroke: 0.055em #F6F3EC; }}
.name {{ font-size: 0.9em; line-height: 1.35; font-weight: 600; color: rgba(246,243,236,0.7); }}
.side.gap {{ border-top-style: dashed; border-top-color: #F6F3EC; }}
.side.gap .name {{ color: #F6F3EC; }}
</style></head><body>
{weave_svg(a)}
<div class="art">
<div class="words"><div class="brand">{icon}<span>Wireloom</span></div><h1 class="motto">{a["motto"]}</h1></div>
{plot_html()}
</div>
{ov}
</body></html>'''


def render(name, overlay=False):
	a = ASSETS[name]
	os.makedirs(PROFILE, exist_ok=True)
	stem = name + ("-overlay" if overlay else "")
	html = os.path.join(WORK, stem + ".html")
	raw = os.path.join(WORK, stem + "-raw.png")
	with open(html, "w") as f:
		f.write(page(name, overlay))
	if os.path.exists(raw):
		os.remove(raw)
	subprocess.run(["firefox", "--headless", "--no-remote", "--profile", PROFILE, "--screenshot", raw,
		f"--window-size={a['W']},{a['H']}", "file://" + html], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
	im = Image.open(raw)
	if im.size != (a["W"], a["H"]):
		raise SystemExit(f"{name}: rendered {im.size}, expected {(a['W'], a['H'])}")
	out = os.path.join(WORK if overlay else HERE, stem + ".png")
	flat = Image.new("RGB", im.size, "#0B1119")
	flat.paste(im.convert("RGBA"), (0, 0), im.convert("RGBA"))
	flat.save(out, optimize=True)
	os.remove(raw)
	print(out, flat.size, flat.mode, os.path.getsize(out))


if __name__ == "__main__":
	overlay = "--overlay" in sys.argv
	names = [n for n in sys.argv[1:] if n in ASSETS] or list(ASSETS)
	for n in names:
		render(n)
		if overlay:
			render(n, overlay=True)
