#!/usr/bin/env python3
"""Frames a raw simulator capture as an App Store screenshot.

    python3 frame.py CAPTURE.png "Caption text." OUT.png

The device is chosen from the capture's size:
    1206 x 2622  iPhone 17 Pro simulator  ->  1206 x 2622 output
    2064 x 2752  iPad 13-inch simulator   ->  2064 x 2752 output
    2690 x 1800  Mac window, 1345 x 900 points on a Retina display  ->  2880 x 1800 output
Pass --device iphone|ipad|mac to force it (a capture of another size is then fitted to
the slot, cropped from the top). Put "|" in the caption to choose the line break
yourself; otherwise two-line captions are balanced automatically.

Output is an opaque RGB PNG at exactly the store size. Needs Firefox and Pillow.
Fonts come from the website repo; set WIRELOOM_WEB if it lives somewhere else.
"""
import argparse
import html
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

WEB = os.environ.get("WIRELOOM_WEB", "/home/dev/Documents/GitHub/wireloom-web/public")
LEAN = ["#4F86E8", "#9DBDF0", "#B5B1A6", "#F2B77E", "#E0762A"]

# All numbers are output pixels. The capture slot keeps the raw capture's aspect ratio.
DEVICES = {
	"iphone": dict(W=1206, H=2622, raw=(1206, 2622), cap_top=96, cap_h=372, font=104, shot_w=936, bottom=96,
		radius=92, pitch=22, ribbon_y=0.705),
	"ipad": dict(W=2064, H=2752, raw=(2064, 2752), cap_top=96, cap_h=330, font=124, shot_w=1662, bottom=110,
		radius=44, pitch=26, ribbon_y=0.705),
	"mac": dict(W=2880, H=1800, raw=(2690, 1800), cap_top=64, cap_h=250, font=124, shot_w=2032, bottom=96,
		radius=26, pitch=26, ribbon_y=0.62),
}


def background(d):
	"""Ink background with the faint plain weave and the five-thread lean ribbon (same motif as the header art)."""
	W, H, p = d["W"], d["H"], d["pitch"]
	t = p * 0.42
	dl = p * 1.12 - t
	rt = p * 0.5
	rd = p * 4.12 - rt
	j_mid = round(H * d["ribbon_y"] / p)
	ribbon = {j_mid - 2 + k: LEAN[k] for k in range(5)}
	weft, colour, warp = [], [], []
	for j in range(-1, int(H / p) + 3):
		y = j * p
		if j in ribbon:
			k = j - (j_mid - 2)
			colour.append(f'<line x1="0" y1="{y}" x2="{W}" y2="{y}" stroke-dashoffset="{rd / 2 - ((k * 2) % 5) * p:.2f}" stroke="{ribbon[j]}"/>')
		else:
			weft.append(f'<line x1="0" y1="{y}" x2="{W}" y2="{y}" stroke-dashoffset="{dl / 2 - (0 if j % 2 == 0 else p):.2f}"/>')
	for i in range(-1, int(W / p) + 3):
		x = i * p
		warp.append(f'<line x1="{x}" y1="0" x2="{x}" y2="{H}" stroke-dashoffset="{dl / 2 - (p if i % 2 == 0 else 0):.2f}"/>')
	dash = f'stroke-width="{t:.2f}" stroke-linecap="round" stroke-dasharray="{dl:.2f} {2 * p - dl:.2f}" fill="none"'
	return f'''<svg class="bg" xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs><radialGradient id="glow" gradientUnits="userSpaceOnUse" cx="{W / 2}" cy="{H * 0.3:.0f}" r="{H * 0.8:.0f}">
<stop offset="0" stop-color="#22314A"/><stop offset="0.5" stop-color="#151E2B"/><stop offset="1" stop-color="#0B1119"/></radialGradient></defs>
<rect width="{W}" height="{H}" fill="url(#glow)"/>
<g {dash} stroke="#F6F3EC" stroke-opacity="0.05">{"".join(weft)}</g>
<g {dash} stroke="#8FB2F0" stroke-opacity="0.055">{"".join(warp)}</g>
<g stroke-width="{rt:.2f}" stroke-linecap="round" stroke-dasharray="{rd:.2f} {5 * p - rd:.2f}" fill="none">{"".join(colour)}</g>
</svg>'''


def page(d, capture_path, caption):
	W, H = d["W"], d["H"]
	shot_w = d["shot_w"]
	shot_h = round(shot_w * d["raw"][1] / d["raw"][0])
	shot_top = H - d["bottom"] - shot_h
	if shot_top < d["cap_top"] + d["cap_h"]:
		raise SystemExit("layout error: capture slot overlaps the caption area")
	lines = "<br>".join(html.escape(part.strip()) for part in caption.split("|"))
	return f'''<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: "Pridi"; src: url("file://{WEB}/fonts/Pridi-400.woff2") format("woff2"); font-weight: 400; }}
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
html, body {{ width: {W}px; height: {H}px; overflow: hidden; background: #0B1119; }}
body {{ position: relative; }}
.bg {{ position: absolute; left: 0; top: 0; display: block; }}
.caption {{ position: absolute; left: 0; top: {d["cap_top"]}px; width: {W}px; height: {d["cap_h"]}px; padding: 0 {round(W * 0.06)}px;
	display: flex; align-items: center; justify-content: center; text-align: center; }}
.caption h1 {{ font-family: "Pridi", serif; font-weight: 400; font-size: {d["font"]}px; line-height: 1.12; letter-spacing: -0.015em;
	color: #F6F3EC; text-wrap: balance; }}
.shot {{ position: absolute; left: {(W - shot_w) // 2}px; top: {shot_top}px; width: {shot_w}px; height: {shot_h}px;
	border-radius: {d["radius"]}px; overflow: hidden; background: #1C2735;
	box-shadow: 0 {round(W * 0.03)}px {round(W * 0.075)}px -{round(W * 0.012)}px rgba(0,0,0,0.72), 0 {round(W * 0.004)}px {round(W * 0.012)}px rgba(0,0,0,0.4); }}
.shot img {{ display: block; width: 100%; height: 100%; object-fit: cover; object-position: top center; }}
.shot::after {{ content: ""; position: absolute; inset: 0; border-radius: inherit; box-shadow: inset 0 0 0 {max(2, round(W / 500))}px rgba(246,243,236,0.16); }}
</style></head><body>
{background(d)}
<div class="caption"><h1>{lines}</h1></div>
<div class="shot"><img src="file://{html.escape(os.path.abspath(capture_path))}" alt=""></div>
</body></html>'''


def frame(capture, caption, out, device=None, keep_html=None):
	with Image.open(capture) as im:
		size = im.size
	if device is None:
		matches = [k for k, d in DEVICES.items() if d["raw"] == size]
		if not matches:
			raise SystemExit(f"{capture} is {size[0]} x {size[1]}; expected 1206 x 2622 (iPhone), 2064 x 2752 (iPad) or 2690 x 1800 (Mac). "
				"Pass --device to fit it anyway.")
		device = matches[0]
	d = DEVICES[device]
	if size != d["raw"]:
		print(f"note: {capture} is {size[0]} x {size[1]}, not {d['raw'][0]} x {d['raw'][1]}; fitted and cropped from the top", file=sys.stderr)
	tmp = tempfile.mkdtemp(prefix="wl-frame-")
	try:
		src = os.path.join(tmp, "page.html")
		raw = os.path.join(tmp, "raw.png")
		os.mkdir(os.path.join(tmp, "profile"))      # throwaway profile, so a running Firefox is left alone
		with open(src, "w") as f:
			f.write(page(d, capture, caption))
		if keep_html:
			shutil.copy(src, keep_html)
		subprocess.run(["firefox", "--headless", "--no-remote", "--profile", os.path.join(tmp, "profile"),
			"--screenshot", raw, f"--window-size={d['W']},{d['H']}", "file://" + src],
			check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
		im = Image.open(raw).convert("RGBA")
		if im.size != (d["W"], d["H"]):
			raise SystemExit(f"rendered {im.size}, expected {(d['W'], d['H'])}")
		flat = Image.new("RGB", im.size, "#0B1119")   # no alpha channel in the result
		flat.paste(im, (0, 0), im)
		flat.save(out, optimize=True)
	finally:
		shutil.rmtree(tmp, ignore_errors=True)
	print(f"{out}  {flat.size[0]} x {flat.size[1]}  {flat.mode}")


if __name__ == "__main__":
	ap = argparse.ArgumentParser(description="Frame a raw simulator capture as an App Store screenshot.")
	ap.add_argument("capture", help="raw capture (PNG or JPEG)")
	ap.add_argument("caption", help='caption text; use "|" to force a line break')
	ap.add_argument("out", help="output PNG")
	ap.add_argument("--device", choices=sorted(DEVICES), help="force the output size instead of detecting it")
	ap.add_argument("--keep-html", help="also save the intermediate HTML page here")
	a = ap.parse_args()
	frame(a.capture, a.caption, a.out, a.device, a.keep_html)
