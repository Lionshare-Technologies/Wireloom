#!/usr/bin/env python3
"""Builds the twelve sample framed screenshots in samples/ from stand-in captures.

Screenshots 1, 4, 5 and 6 use a grey "Screenshot placeholder" panel. Screenshots 2 and 3 use the
rendered Coverage section from the preview folder (a browser render of the shipped markup, marked
as a sample), so the look can be judged. Real captures replace all of these: see frame.py.
"""
import os
import subprocess

from PIL import Image

import frame

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "work")
PREVIEW = os.path.join(os.path.dirname(HERE), "preview", "ios-default.html")
WEB = frame.WEB

CAPTIONS = [
	"One story, all its sources.",
	"See how coverage leans.",
	"Notice what you would miss.",
	"The short version, when you want it.",
	"You choose the outlets.",
	"Quick to set up.",
]
SUBJECTS = ["Stories list", "Coverage section", "Coverage Gaps story", "AI summary", "Feeds with lean labels", "Source picker"]

# device: raw pixel size, scale factor, and the scroll offsets (CSS px) of the two Coverage sections in the preview page
RAW = {
	"iphone": dict(size=(1206, 2622), scale=3, offsets={2: 150, 3: 1400}),
	"ipad": dict(size=(2064, 2752), scale=3, offsets={2: 92, 3: 1000}),
}


def shoot(html_text, out, size):
	src = out[:-4] + ".html"
	with open(src, "w") as f:
		f.write(html_text)
	subprocess.run(["firefox", "--headless", "--no-remote", "--profile", os.path.join(WORK, "ffprofile"), "--screenshot", out,
		f"--window-size={size[0]},{size[1]}", "file://" + src], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
	im = Image.open(out).convert("RGB")
	assert im.size == size, (im.size, size)
	im.save(out)


def placeholder(device, n):
	W, H = RAW[device]["size"]
	u = W / 100
	return f'''<!doctype html><meta charset="utf-8"><style>
@font-face {{ font-family: "IBM Plex Sans"; src: url("file://{WEB}/fonts/IBMPlexSans-var.woff2") format("woff2"); font-weight: 400 700; }}
html, body {{ margin: 0; width: {W}px; height: {H}px; overflow: hidden; background: #C9CCD1; }}
body {{ display: flex; flex-direction: column; align-items: center; justify-content: center; gap: {u * 2}px; font-family: "IBM Plex Sans", sans-serif; color: #4A5462; text-align: center;
	background: repeating-linear-gradient(135deg, #CDD0D5 0 {u * 4}px, #C4C7CD {u * 4}px {u * 8}px); }}
b {{ font-size: {u * 7.2}px; font-weight: 600; color: #2B3440; }}
span {{ font-size: {u * 4.2}px; }}
</style><b>Screenshot placeholder</b><span>{n}. {SUBJECTS[n - 1]}</span><span>Raw capture: {W} × {H} px</span>'''


def coverage(device, n):
	W, H = RAW[device]["size"]
	s = RAW[device]["scale"]
	off = RAW[device]["offsets"][n]
	cw, ch = W // s, H // s
	bar = round(ch * 0.05)
	return f'''<!doctype html><meta charset="utf-8"><style>
@font-face {{ font-family: "IBM Plex Sans"; src: url("file://{WEB}/fonts/IBMPlexSans-var.woff2") format("woff2"); font-weight: 400 700; }}
html, body {{ margin: 0; width: {W}px; height: {H}px; overflow: hidden; background: #fff; color-scheme: light; }}
.stage {{ width: {cw}px; height: {ch}px; transform: scale({s}); transform-origin: 0 0; position: relative; overflow: hidden; background: #fff; }}
iframe {{ position: absolute; left: 0; top: {bar - off}px; width: {cw}px; height: {off + ch}px; border: 0; color-scheme: light; }}
.bar {{ position: absolute; left: 0; top: 0; width: 100%; height: {bar}px; z-index: 2; display: flex; align-items: center; justify-content: center;
	background: #E6E0D3; color: #4A5462; font: 600 {max(11, bar * 0.3):.1f}px "IBM Plex Sans", sans-serif; letter-spacing: 0.04em; }}
</style><div class="stage"><div class="bar">Sample render, not a real capture</div><iframe src="file://{PREVIEW}" scrolling="no"></iframe></div>'''


def main():
	os.makedirs(os.path.join(HERE, "samples"), exist_ok=True)
	for device in ("iphone", "ipad"):
		for n in range(1, 7):
			raw = os.path.join(WORK, f"raw-{device}-{n}.png")
			shoot(coverage(device, n) if n in (2, 3) else placeholder(device, n), raw, RAW[device]["size"])
			caption = CAPTIONS[n - 1]
			if device == "iphone" and n == 1:
				caption = "One story,|all its sources."   # nicer break than the automatic one on the narrow canvas
			frame.frame(raw, caption, os.path.join(HERE, "samples", f"{device}-{n}.png"))


if __name__ == "__main__":
	main()
