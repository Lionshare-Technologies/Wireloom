# App Store assets for Wireloom

- `CreativeAssets/header.png` (3840 × 1646) and `CreativeAssets/search-results.png` (3840 × 2560): upload in App Store Connect under Product Page Information > Header and Search Results. `universal.png` (5244 × 2950) is the single-image alternative and is not used.
- `Tools/frame.py`: puts a caption above a raw simulator capture and writes a screenshot at the store size (iPhone 1206 × 2622, iPad 13-inch 2064 × 2752, Mac 2880 × 1800). It needs Firefox, Pillow and the website's fonts (set `WIRELOOM_WEB` to the website checkout). `build_creative.py` regenerates the creative assets.

Screenshot captions, in order (`Screenshots/iPhone`, `iPad` and `Mac`, five each):

1. One story, all its sources.
2. Notice what you would miss.
3. Follow any source that has a feed.
4. The short version, when you want it.
5. Easy reading, day or night.
