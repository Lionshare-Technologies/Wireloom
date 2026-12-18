#!/usr/bin/env python3
"""
Wireloom demo feed server, for App Store screenshots.

Serves twelve invented news outlets as JSON Feed 1.1 feeds on
http://localhost:8765/, with an icon per outlet, a generated picture per
article, a readable page per article and an OPML file that carries each
outlet's lean label. Everything is made up; nothing here names a real
publication, person or place.

    python3 serve_demo.py              serve on port 8765
    python3 serve_demo.py --port 9000  serve on another port
    python3 serve_demo.py --check      build everything in memory, validate it
                                       and simulate how the app groups it

Article dates are fixed when the server starts (rounded down to the minute),
counted back from that moment, so the demo always looks current. Start the
server shortly before subscribing, and keep it running until the screenshots
are done: restarting it moves every date.

Python 3 standard library only.
"""

import argparse
import datetime
import hashlib
import html
import json
import math
import os
import re
import socket
import struct
import sys
import threading
import xml.etree.ElementTree as ElementTree
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import demo_data  # noqa: E402

DEFAULT_PORT = 8765
ICON_SIZE = 256
FAVICON_SIZE = 64
IMAGE_WIDTH = 1200
IMAGE_HEIGHT = 800
JSON_FEED_VERSION = "https://jsonfeed.org/version/1.1"
LEAN_AXIS_ID = "political-5"

OUTLETS_BY_SLUG = {outlet["slug"]: outlet for outlet in demo_data.OUTLETS}


# MARK: - PNG

def png_bytes(width, height, rows, has_alpha):
    """A PNG from raw rows (bytes or bytearray of RGB or RGBA pixels)."""
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    color_type = 6 if has_alpha else 2
    header = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    raw = b"".join(b"\x00" + bytes(row) for row in rows)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")


def png_size(data):
    """(width, height) of a PNG, or None when the data is not a PNG."""
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", data[16:24])


class Canvas:
    """Rows of RGB or RGBA pixels that shapes are painted into, scanline by
    scanline, with antialiased edges (four samples per row)."""

    SUBSAMPLES = (0.125, 0.375, 0.625, 0.875)

    def __init__(self, width, height, has_alpha, background=None):
        self.width = width
        self.height = height
        self.has_alpha = has_alpha
        self.channels = 4 if has_alpha else 3
        if background is None:
            pixel = bytes(self.channels)
        else:
            pixel = bytes(background) + (b"\xff" if has_alpha else b"")
        self.rows = [bytearray(pixel * width) for _ in range(height)]

    def fill_rows(self, colors):
        """One flat colour per row, for vertical gradients."""
        for y, color in enumerate(colors):
            pixel = bytes(color) + (b"\xff" if self.has_alpha else b"")
            self.rows[y] = bytearray(pixel * self.width)

    def paint(self, spans_at, color, opacity=1.0, top=0.0, bottom=None):
        """Paints a shape given as `spans_at(y) -> [(x0, x1), ...]`."""
        bottom = self.height if bottom is None else bottom
        first_row = max(0, int(math.floor(top)))
        last_row = min(self.height, int(math.ceil(bottom)))
        for y in range(first_row, last_row):
            samples = [spans_at(y + offset) for offset in self.SUBSAMPLES]
            self._paint_row(y, samples, color, opacity)

    def _paint_row(self, y, samples, color, opacity):
        # Pair up the n-th span of every sample; shapes here give the same
        # number of spans on nearby scanlines, or none.
        span_count = max(len(spans) for spans in samples)
        for index in range(span_count):
            lefts = []
            rights = []
            for spans in samples:
                if index < len(spans):
                    lefts.append(spans[index][0])
                    rights.append(spans[index][1])
            if not lefts:
                continue
            weight = len(lefts) / len(samples)
            start = max(0, int(math.floor(min(lefts))))
            end = min(self.width, int(math.ceil(max(rights))))
            if end <= start:
                continue
            full_start = int(math.ceil(max(lefts)))
            full_end = int(math.floor(min(rights)))
            if weight < 1.0:
                full_start, full_end = end, end
            full_start = max(start, min(full_start, end))
            full_end = max(full_start, min(full_end, end))
            for x in range(start, full_start):
                self._blend(y, x, self._coverage(x, lefts, rights) * opacity, color)
            if full_end > full_start:
                if opacity >= 1.0:
                    pixel = bytes(color) + (b"\xff" if self.has_alpha else b"")
                    self.rows[y][full_start * self.channels:full_end * self.channels] = pixel * (full_end - full_start)
                else:
                    for x in range(full_start, full_end):
                        self._blend(y, x, opacity, color)
            for x in range(max(full_end, full_start), end):
                self._blend(y, x, self._coverage(x, lefts, rights) * opacity, color)

    def _coverage(self, x, lefts, rights):
        total = 0.0
        for left, right in zip(lefts, rights):
            total += max(0.0, min(x + 1.0, right) - max(float(x), left))
        return total / len(self.SUBSAMPLES)

    def _blend(self, y, x, amount, color):
        if amount <= 0.0:
            return
        amount = min(1.0, amount)
        row = self.rows[y]
        offset = x * self.channels
        if self.has_alpha:
            old_alpha = row[offset + 3] / 255.0
            if old_alpha == 0.0:
                row[offset:offset + 3] = bytes(color)
                row[offset + 3] = int(round(amount * 255))
                return
            new_alpha = old_alpha + (1.0 - old_alpha) * amount
            for channel in range(3):
                mixed = (row[offset + channel] * old_alpha * (1.0 - amount) + color[channel] * amount) / new_alpha
                row[offset + channel] = int(round(mixed))
            row[offset + 3] = int(round(new_alpha * 255))
        else:
            for channel in range(3):
                row[offset + channel] = int(round(row[offset + channel] * (1.0 - amount) + color[channel] * amount))

    def png(self):
        return png_bytes(self.width, self.height, self.rows, self.has_alpha)


# MARK: - Shapes (each returns spans_at(y) and its vertical extent)

def circle(cx, cy, radius):
    def spans(y):
        dy = y - cy
        if abs(dy) >= radius:
            return []
        dx = math.sqrt(radius * radius - dy * dy)
        return [(cx - dx, cx + dx)]
    return spans, cy - radius, cy + radius


def ring(cx, cy, outer, inner):
    def spans(y):
        dy = y - cy
        if abs(dy) >= outer:
            return []
        dx = math.sqrt(outer * outer - dy * dy)
        if abs(dy) >= inner:
            return [(cx - dx, cx + dx)]
        di = math.sqrt(inner * inner - dy * dy)
        return [(cx - dx, cx - di), (cx + di, cx + dx)]
    return spans, cy - outer, cy + outer


def half_disc(cx, cy, radius):
    """The upper half of a circle."""
    def spans(y):
        dy = y - cy
        if dy >= 0 or abs(dy) >= radius:
            return []
        dx = math.sqrt(radius * radius - dy * dy)
        return [(cx - dx, cx + dx)]
    return spans, cy - radius, cy


def rounded_rect(x0, y0, x1, y1, radius):
    def spans(y):
        if y < y0 or y >= y1:
            return []
        inset = 0.0
        if y < y0 + radius:
            dy = y0 + radius - y
            inset = radius - math.sqrt(max(0.0, radius * radius - dy * dy))
        elif y > y1 - radius:
            dy = y - (y1 - radius)
            inset = radius - math.sqrt(max(0.0, radius * radius - dy * dy))
        return [(x0 + inset, x1 - inset)]
    return spans, y0, y1


def rect(x0, y0, x1, y1):
    return rounded_rect(x0, y0, x1, y1, 0.0)


def polygon(points):
    """A convex polygon."""
    top = min(point[1] for point in points)
    bottom = max(point[1] for point in points)

    def spans(y):
        if y < top or y >= bottom:
            return []
        crossings = []
        for index in range(len(points)):
            (ax, ay), (bx, by) = points[index], points[(index + 1) % len(points)]
            if ay == by:
                continue
            if min(ay, by) <= y < max(ay, by):
                crossings.append(ax + (y - ay) * (bx - ax) / (by - ay))
        if len(crossings) < 2:
            return []
        return [(min(crossings), max(crossings))]
    return spans, top, bottom


def paint_shape(canvas, shape, color, opacity=1.0):
    spans, top, bottom = shape
    canvas.paint(spans, color, opacity, top, bottom)


# MARK: - Outlet icons

def outlet_mark(mark, size):
    """The white mark on an outlet's icon, as shapes on a canvas of `size`."""
    s = size / 256.0
    c = 128 * s

    def scaled(points):
        return [(x * s, y * s) for x, y in points]

    if mark == "circle":
        return [circle(c, c, 58 * s)]
    if mark == "ring":
        return [ring(c, c, 66 * s, 38 * s)]
    if mark == "sun":
        shapes = [circle(c, c, 36 * s)]
        for step in range(8):
            angle = step * math.pi / 4
            ux, uy = math.cos(angle), math.sin(angle)
            px, py = -uy, ux
            inner, outer, half = 50 * s, 76 * s, 8 * s
            shapes.append(polygon([
                (c + ux * inner + px * half, c + uy * inner + py * half),
                (c + ux * outer + px * half, c + uy * outer + py * half),
                (c + ux * outer - px * half, c + uy * outer - py * half),
                (c + ux * inner - px * half, c + uy * inner - py * half),
            ]))
        return shapes
    if mark == "bars":
        return [rounded_rect(64 * s, 76 * s, 192 * s, 100 * s, 12 * s),
                rounded_rect(64 * s, 116 * s, 172 * s, 140 * s, 12 * s),
                rounded_rect(64 * s, 156 * s, 148 * s, 180 * s, 12 * s)]
    if mark == "diamond":
        return [polygon(scaled([(128, 56), (200, 128), (128, 200), (56, 128)]))]
    if mark == "stack":
        return [rounded_rect(70 * s, 64 * s, 186 * s, 94 * s, 8 * s),
                rounded_rect(70 * s, 113 * s, 186 * s, 143 * s, 8 * s),
                rounded_rect(70 * s, 162 * s, 186 * s, 192 * s, 8 * s)]
    if mark == "triangle":
        return [polygon(scaled([(128, 58), (200, 186), (56, 186)]))]
    if mark == "chevron":
        return [polygon(scaled([(128, 64), (200, 136), (200, 176), (128, 104)])),
                polygon(scaled([(128, 64), (128, 104), (56, 176), (56, 136)]))]
    if mark == "peaks":
        return [polygon(scaled([(100, 76), (160, 184), (40, 184)])),
                polygon(scaled([(160, 104), (216, 184), (104, 184)]))]
    if mark == "dots":
        return [circle(92 * s, 92 * s, 26 * s), circle(164 * s, 92 * s, 26 * s),
                circle(92 * s, 164 * s, 26 * s), circle(164 * s, 164 * s, 26 * s)]
    if mark == "half":
        return [half_disc(c, 150 * s, 70 * s), rounded_rect(58 * s, 166 * s, 198 * s, 184 * s, 9 * s)]
    if mark == "frame":
        return [rect(64 * s, 64 * s, 192 * s, 90 * s), rect(64 * s, 166 * s, 192 * s, 192 * s),
                rect(64 * s, 90 * s, 90 * s, 166 * s), rect(166 * s, 90 * s, 192 * s, 166 * s)]
    raise ValueError("unknown mark " + mark)


def outlet_icon_png(outlet, size):
    canvas = Canvas(size, size, has_alpha=True)
    paint_shape(canvas, rounded_rect(0, 0, size, size, size * 0.22), outlet["color"])
    for shape in outlet_mark(outlet["mark"], size):
        paint_shape(canvas, shape, (255, 255, 255))
    return canvas.png()


# MARK: - Article pictures

def mix(first, second, amount):
    return tuple(int(round(a + (b - a) * amount)) for a, b in zip(first, second))


def seeded_values(seed_text, count):
    """Deterministic numbers between 0 and 1 from a text seed."""
    values = []
    counter = 0
    while len(values) < count:
        digest = hashlib.sha256(("%s/%d" % (seed_text, counter)).encode("utf-8")).digest()
        for index in range(0, len(digest) - 1, 2):
            values.append(int.from_bytes(digest[index:index + 2], "big") / 65535.0)
        counter += 1
    return values[:count]


def article_image_png(palette, seed_text, width=IMAGE_WIDTH, height=IMAGE_HEIGHT):
    """An abstract picture: a gradient sky, two discs, a tilted ground band and
    three short lines, laid out from the seed so each article's picture
    differs. Shapes are opaque, so drawing stays fast."""
    deep, bright, light = palette
    v = seeded_values(seed_text, 16)
    canvas = Canvas(width, height, has_alpha=False)
    top_color = mix(bright, light, 0.65)
    bottom_color = mix(bright, light, 0.25)
    canvas.fill_rows([mix(top_color, bottom_color, y / float(height - 1)) for y in range(height)])

    big_radius = height * (0.34 + 0.18 * v[0])
    big_x = width * (0.18 + 0.64 * v[1])
    big_y = height * (0.30 + 0.35 * v[2])
    paint_shape(canvas, circle(big_x, big_y, big_radius), mix(bright, deep, 0.25))

    small_radius = height * (0.10 + 0.08 * v[3])
    small_x = (big_x + width * (0.30 + 0.25 * v[4])) % width
    small_y = height * (0.18 + 0.25 * v[5])
    paint_shape(canvas, circle(small_x, small_y, small_radius), mix(light, (255, 255, 255), 0.5))

    band_top = height * (0.62 + 0.12 * v[6])
    tilt = height * (0.10 * v[7] - 0.05)
    band = polygon([(0, band_top), (width, band_top + tilt), (width, height), (0, height)])
    paint_shape(canvas, band, mix(deep, bright, 0.15))

    line_y = band_top - height * 0.07
    for index in range(3):
        y = line_y + index * height * 0.022
        paint_shape(canvas, rect(width * 0.06, y, width * (0.30 + 0.25 * v[8 + index]), y + height * 0.008), mix(light, (255, 255, 255), 0.4))
    return canvas.png()


# MARK: - The demo world

class Article:
    def __init__(self, outlet, key, hours, title, paragraphs, palette, story_key):
        self.outlet = outlet
        self.key = key
        self.hours = hours
        self.title = title
        self.paragraphs = paragraphs
        self.palette = palette
        self.story_key = story_key

    @property
    def unique_id(self):
        return "wireloom-demo:%s:%s" % (self.outlet["slug"], self.key)

    def date(self, base):
        return base - datetime.timedelta(seconds=int(round(self.hours * 3600)))


def background_palette(outlet):
    color = outlet["color"]
    return [mix(color, (0, 0, 0), 0.45), mix(color, (255, 255, 255), 0.25), mix(color, (255, 255, 255), 0.85)]


def build_articles():
    """Every article, by outlet slug, newest first."""
    articles = {outlet["slug"]: [] for outlet in demo_data.OUTLETS}
    slug_order = [outlet["slug"] for outlet in demo_data.OUTLETS]
    for story in demo_data.STORIES:
        body = story["body"]
        for slug, hours, title, lead in story["articles"]:
            # Each outlet tells the shared background in its own order.
            rotation = slug_order.index(slug) % len(body)
            paragraphs = [lead] + body[rotation:] + body[:rotation]
            articles[slug].append(Article(OUTLETS_BY_SLUG[slug], story["key"], hours, title, paragraphs, story["palette"], story["key"]))
    counts = {}
    for slug, hours, title, paragraphs in demo_data.BACKGROUND:
        counts[slug] = counts.get(slug, 0) + 1
        outlet = OUTLETS_BY_SLUG[slug]
        articles[slug].append(Article(outlet, "note-%d" % counts[slug], hours, title, list(paragraphs), background_palette(outlet), None))
    for slug in articles:
        articles[slug].sort(key=lambda article: article.hours)
    return articles


class DemoSite:
    """Everything the server serves, built from the data and a time base."""

    def __init__(self, base_url, base_time):
        self.base_url = base_url.rstrip("/")
        self.base_time = base_time
        self.articles = build_articles()
        self._png_cache = {}
        self._png_lock = threading.Lock()

    # URLs

    def outlet_url(self, slug):
        return "%s/outlets/%s/" % (self.base_url, slug)

    def feed_url(self, slug):
        return "%s/outlets/%s/feed.json" % (self.base_url, slug)

    def icon_url(self, slug):
        return "%s/outlets/%s/icon.png" % (self.base_url, slug)

    def favicon_url(self, slug):
        return "%s/outlets/%s/favicon.png" % (self.base_url, slug)

    def article_url(self, article):
        return "%s/outlets/%s/articles/%s.html" % (self.base_url, article.outlet["slug"], article.key)

    def image_url(self, article):
        return "%s/images/%s/%s.png" % (self.base_url, article.outlet["slug"], article.key)

    def opml_url(self):
        return self.base_url + "/demo.opml"

    # Content

    def content_html(self, article):
        parts = ['<figure><img src="%s" alt="" width="%d" height="%d"></figure>' % (self.image_url(article), IMAGE_WIDTH, IMAGE_HEIGHT)]
        for paragraph in article.paragraphs:
            parts.append("<p>%s</p>" % html.escape(paragraph, quote=False))
        return "\n".join(parts)

    def feed(self, slug):
        outlet = OUTLETS_BY_SLUG[slug]
        items = []
        for article in self.articles[slug]:
            items.append({
                "id": article.unique_id,
                "url": self.article_url(article),
                "title": article.title,
                "content_html": self.content_html(article),
                "summary": article.paragraphs[0],
                "image": self.image_url(article),
                "date_published": iso_date(article.date(self.base_time)),
                "authors": [{"name": outlet["name"]}],
            })
        return {
            "version": JSON_FEED_VERSION,
            "title": outlet["name"],
            "home_page_url": self.outlet_url(slug),
            "feed_url": self.feed_url(slug),
            "description": outlet["tagline"],
            "icon": self.icon_url(slug),
            "favicon": self.favicon_url(slug),
            "language": "en",
            "authors": [{"name": outlet["name"]}],
            "items": items,
        }

    def opml(self):
        lines = ['<?xml version="1.0" encoding="UTF-8"?>', '<opml version="2.0">', "  <head>",
                 "    <title>Wireloom demo outlets</title>", "  </head>", "  <body>"]
        for outlet in demo_data.OUTLETS:
            slug = outlet["slug"]
            name = html.escape(outlet["name"])
            lines.append(
                '    <outline text="%s" title="%s" type="rss" version="RSS" htmlUrl="%s" xmlUrl="%s" '
                'wireloom_leanAxis="%s" wireloom_leanPosition="%s" wireloom_leanSource="user"/>'
                % (name, name, html.escape(self.outlet_url(slug)), html.escape(self.feed_url(slug)), LEAN_AXIS_ID, outlet["lean"]))
        lines += ["  </body>", "</opml>", ""]
        return "\n".join(lines)

    def page(self, title, body, icon_slug=None):
        icon_links = ""
        if icon_slug:
            icon_links = ('<link rel="icon" type="image/png" href="%s">\n<link rel="apple-touch-icon" href="%s">\n'
                          % (self.favicon_url(icon_slug), self.icon_url(icon_slug)))
        return ("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n"
                "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
                "<title>%s</title>\n%s<style>%s</style>\n</head>\n<body>\n%s\n</body>\n</html>\n"
                % (html.escape(title), icon_links, PAGE_STYLE, body))

    def index_page(self):
        rows = []
        for outlet in demo_data.OUTLETS:
            slug = outlet["slug"]
            rows.append('<li><img src="%s" alt="" width="32" height="32"> <a href="%s">%s</a> &middot; %s &middot; <code>%s</code></li>'
                        % (self.icon_url(slug), self.outlet_url(slug), html.escape(outlet["name"]),
                           demo_data.LEAN_NAMES[outlet["lean"]], html.escape(self.feed_url(slug))))
        body = ("<main><h1>Wireloom demo outlets</h1><p>Invented outlets for screenshots. "
                '<a href="%s">Download the OPML file</a> to subscribe to all of them with their lean labels.</p><ul class="outlets">%s</ul></main>'
                % (self.opml_url(), "".join(rows)))
        return self.page("Wireloom demo outlets", body)

    def outlet_page(self, slug):
        outlet = OUTLETS_BY_SLUG[slug]
        rows = []
        for article in self.articles[slug]:
            rows.append('<li><a href="%s">%s</a> <span class="date">%s</span></li>'
                        % (self.article_url(article), html.escape(article.title), html.escape(display_date(article.date(self.base_time)))))
        body = ('<header class="masthead"><img src="%s" alt="" width="56" height="56"><div><h1>%s</h1><p>%s</p></div></header>'
                '<main><ul class="articles">%s</ul></main>'
                % (self.icon_url(slug), html.escape(outlet["name"]), html.escape(outlet["tagline"]), "".join(rows)))
        return self.page(outlet["name"], body, icon_slug=slug)

    def article_page(self, article):
        outlet = article.outlet
        paragraphs = "\n".join("<p>%s</p>" % html.escape(paragraph, quote=False) for paragraph in article.paragraphs)
        body = ('<header class="masthead small"><img src="%s" alt="" width="32" height="32"><a href="%s">%s</a></header>'
                '<main><article><h1>%s</h1><p class="byline">%s &middot; <time datetime="%s">%s</time></p>'
                '<figure><img src="%s" alt="" width="%d" height="%d"></figure>\n%s</article></main>'
                % (self.icon_url(outlet["slug"]), self.outlet_url(outlet["slug"]), html.escape(outlet["name"]),
                   html.escape(article.title), html.escape(outlet["name"]), iso_date(article.date(self.base_time)),
                   html.escape(display_date(article.date(self.base_time))), self.image_url(article), IMAGE_WIDTH, IMAGE_HEIGHT, paragraphs))
        return self.page("%s - %s" % (article.title, outlet["name"]), body, icon_slug=outlet["slug"])

    def find_article(self, slug, key):
        for article in self.articles.get(slug, []):
            if article.key == key:
                return article
        return None

    def cached_png(self, cache_key, make):
        with self._png_lock:
            data = self._png_cache.get(cache_key)
        if data is None:
            data = make()
            with self._png_lock:
                self._png_cache[cache_key] = data
        return data

    def warm_up(self):
        """Draws every picture ahead of the first refresh."""
        for slug, articles in self.articles.items():
            outlet = OUTLETS_BY_SLUG[slug]
            self.cached_png(("icon", slug), lambda outlet=outlet: outlet_icon_png(outlet, ICON_SIZE))
            self.cached_png(("favicon", slug), lambda outlet=outlet: outlet_icon_png(outlet, FAVICON_SIZE))
            for article in articles:
                self.cached_png(("image", slug, article.key), lambda article=article: article_image_png(article.palette, article.unique_id))

    # Routing

    def resolve(self, path):
        """(status, content type, body bytes, extra headers) for a request path."""
        path = urlsplit(path).path
        if path in ("/", "/index.html"):
            return 200, "text/html; charset=utf-8", self.index_page().encode("utf-8"), {}
        if path == "/demo.opml":
            headers = {"Content-Disposition": 'attachment; filename="wireloom-demo.opml"'}
            return 200, "text/x-opml; charset=utf-8", self.opml().encode("utf-8"), headers
        match = re.match(r"^/outlets/([a-z0-9-]+)/(.*)$", path)
        if match and match.group(1) in OUTLETS_BY_SLUG:
            slug, rest = match.group(1), match.group(2)
            outlet = OUTLETS_BY_SLUG[slug]
            if rest in ("", "index.html"):
                return 200, "text/html; charset=utf-8", self.outlet_page(slug).encode("utf-8"), {}
            if rest == "feed.json":
                body = json.dumps(self.feed(slug), indent=1, ensure_ascii=False).encode("utf-8")
                return 200, "application/feed+json; charset=utf-8", body, {}
            if rest == "icon.png":
                return 200, "image/png", self.cached_png(("icon", slug), lambda: outlet_icon_png(outlet, ICON_SIZE)), {}
            if rest == "favicon.png":
                return 200, "image/png", self.cached_png(("favicon", slug), lambda: outlet_icon_png(outlet, FAVICON_SIZE)), {}
            article_match = re.match(r"^articles/([a-z0-9-]+)\.html$", rest)
            if article_match:
                article = self.find_article(slug, article_match.group(1))
                if article:
                    return 200, "text/html; charset=utf-8", self.article_page(article).encode("utf-8"), {}
        match = re.match(r"^/images/([a-z0-9-]+)/([a-z0-9-]+)\.png$", path)
        if match:
            article = self.find_article(match.group(1), match.group(2))
            if article:
                data = self.cached_png(("image", match.group(1), article.key), lambda: article_image_png(article.palette, article.unique_id))
                return 200, "image/png", data, {}
        return 404, "text/plain; charset=utf-8", b"Not found\n", {}


PAGE_STYLE = """
:root { color-scheme: light dark; --text: #1c1c1e; --muted: #6b6b70; --bg: #fbfaf7; --rule: #e3e1dc; }
@media (prefers-color-scheme: dark) { :root { --text: #f2f2f4; --muted: #a1a1a8; --bg: #161618; --rule: #2c2c30; } }
body { margin: 0; background: var(--bg); color: var(--text); font: 18px/1.6 Georgia, "Times New Roman", serif; }
main { max-width: 680px; margin: 0 auto; padding: 24px 16px 64px; }
.masthead { display: flex; gap: 14px; align-items: center; max-width: 680px; margin: 0 auto; padding: 20px 16px; border-bottom: 1px solid var(--rule); font-family: -apple-system, system-ui, sans-serif; }
.masthead h1 { margin: 0; font-size: 26px; } .masthead p { margin: 2px 0 0; color: var(--muted); }
.masthead.small a { color: var(--text); font-weight: 600; text-decoration: none; }
.masthead img, .outlets img { border-radius: 22%; vertical-align: middle; }
article h1 { font-size: 32px; line-height: 1.2; margin: 8px 0; }
.byline, .date { color: var(--muted); font-family: -apple-system, system-ui, sans-serif; font-size: 14px; }
figure { margin: 20px 0; } figure img { width: 100%; height: auto; border-radius: 6px; }
ul { padding: 0; list-style: none; } li { padding: 10px 0; border-bottom: 1px solid var(--rule); }
a { color: inherit; } code { font-size: 13px; color: var(--muted); }
"""


def iso_date(moment):
    return moment.strftime("%Y-%m-%dT%H:%M:%SZ")


def display_date(moment):
    return moment.strftime("%d %b %Y, %H:%M UTC")


def start_time():
    now = datetime.datetime.now(datetime.timezone.utc).replace(second=0, microsecond=0)
    return now.replace(tzinfo=None)


def plain_text(content_html):
    text = re.sub(r"<[^>]+>", " ", content_html)
    text = html.unescape(text)
    return re.sub(r"\s+", " ", text).strip()


# MARK: - A model of the app's story grouping and coverage gap rule
#
# These mirror, in Python, the parts of the app the demo depends on, so the
# self-test can say what the app should show:
# - Modules/StoryKit/Sources/StoryKit/TextTokenizer.swift (words, terms, stopwords, stemming)
# - EntityExtractor.swift (HeuristicEntityExtractor)
# - TFIDFEmbedder.swift (title terms counted twice, 1 + log tf, idf = log((1+N)/(1+df)) + 1)
# - StoryClusterer.swift and ClusteringConfiguration.swift (join 0.25 single
#   linkage, merge 0.20 average linkage, 0.9 cosine + 0.1 entity overlap, 72 h window)
# - Shared/Stories/StoryMemberFactory.swift (lead text: the first 400 characters of the article's text)
# - CoverageGap.swift and Hypergeometric.swift (the coverage gap rule)

STOPWORDS = set("""
a an the and or but if of to in on at by for with from as into onto over under after before about against between through during
without within is are was were be been being has have had do does did will would shall should can could may might must not no nor so than
too very this that these those it its he she they them his her their our we you your i me my us who whom which what when where why how
all any both each few more most other some such only own same just also up down out off again further then once here there s t
said says say according told new one two three four five six seven eight nine ten first second last week year years day days
monday tuesday wednesday thursday friday saturday sunday morning evening night today yesterday tomorrow
le la les de des du un une et en au aux par pour sur dans est sont avec son sa ses ce cette qui que tout
el los las del al por para con una uno su sus se lo como mas tras según segun ha han ya
""".split())

JOIN_THRESHOLD = 0.25
MERGE_THRESHOLD = 0.20
EMBEDDING_WEIGHT = 0.9
WINDOW_SECONDS = 72 * 3600
LEAD_TEXT_LENGTH = 400


def tokenize_words(text):
    words = []
    current = []
    starts_sentence = True
    for index, character in enumerate(text):
        if character.isalpha() or character.isnumeric():
            current.append(character)
            continue
        if character in ".," and current and current[-1].isnumeric() and index + 1 < len(text) and text[index + 1].isnumeric():
            current.append(character)
            continue
        if current:
            words.append(("".join(current), starts_sentence))
            current = []
            starts_sentence = False
        if character in ".!?:":
            starts_sentence = True
    if current:
        words.append(("".join(current), starts_sentence))
    return words


def normalize(word):
    return word.lower().replace(",", "")


def stem(word):
    if len(word) > 3 and word[-1] == "s" and word[-2] != "s" and not word[-2].isnumeric():
        return word[:-1]
    return word


def terms(text):
    result = []
    for word, _ in tokenize_words(text):
        normalized = normalize(word)
        if len(normalized) >= 2 and normalized not in STOPWORDS:
            result.append(stem(normalized))
    return result


def entities_in(text):
    words = tokenize_words(text)
    found = set()
    for index, (word, starts_sentence) in enumerate(words):
        normalized = normalize(word)
        if len(normalized) < 2 or normalized in STOPWORDS or not word[0].isalpha():
            continue
        letters = [c for c in word if c.isalpha()]
        if len(letters) >= 2 and all(c.isupper() for c in letters):
            found.add(normalized)
            continue
        if not word[0].isupper():
            continue
        if starts_sentence:
            if index + 1 < len(words):
                next_word, next_starts = words[index + 1]
                if next_word[0].isupper() and not next_starts:
                    found.add(stem(normalized))
            continue
        found.add(stem(normalized))
    return found


class Member:
    def __init__(self, key, feed, title, lead, date, story_key):
        self.key = key
        self.feed = feed
        self.title = title
        self.lead = lead
        self.date = date
        self.story_key = story_key
        counts = {}
        for term in terms(title) * 2 + terms(lead):
            counts[term] = counts.get(term, 0) + 1
        self.counts = counts
        self.entities = sorted(entities_in(title) | entities_in(lead))


class ClustererModel:
    """StoryClusterer with the exhaustive candidate search, which the app's
    indexed search is documented to match."""

    def __init__(self):
        self.stories = []          # [{"id": key, "members": [Member]}]
        self.members = {}
        self.document_frequency = {}
        self.entity_frequency = {}
        self.to_check = set()
        self._memo = {}

    def _register(self, member):
        self.members[member.key] = member
        for term in member.counts:
            self.document_frequency[term] = self.document_frequency.get(term, 0) + 1
        for entity in member.entities:
            self.entity_frequency[entity] = self.entity_frequency.get(entity, 0) + 1

    def _vectors(self):
        count = float(len(self.members))
        vectors = {}
        for key, member in self.members.items():
            weights = {}
            for term, tf in member.counts.items():
                idf = math.log((1 + count) / (1 + self.document_frequency.get(term, 0))) + 1
                weights[term] = (1 + math.log(tf)) * idf
            norm = math.sqrt(sum(value * value for value in weights.values()))
            vectors[key] = {term: value / norm for term, value in weights.items()} if norm > 0 else weights
        return vectors

    def _entity_weight(self, entity):
        count = float(len(self.members))
        return math.log((1 + count) / (1 + self.entity_frequency.get(entity, 0))) + 1

    def _entity_overlap(self, lhs, rhs):
        if not lhs or not rhs:
            return 0.0
        left, right = set(lhs), set(rhs)
        union = sum(self._entity_weight(entity) for entity in left | right)
        intersection = sum(self._entity_weight(entity) for entity in left & right)
        return intersection / union if union > 0 else 0.0

    @staticmethod
    def comparable(lhs, rhs):
        return lhs.feed != rhs.feed and abs((lhs.date - rhs.date).total_seconds()) <= WINDOW_SECONDS

    def similarity(self, lhs, rhs, vectors):
        memo_key = (id(vectors), lhs.key, rhs.key)
        if memo_key in self._memo:
            return self._memo[memo_key]
        score = self._similarity(lhs, rhs, vectors)
        self._memo[memo_key] = score
        return score

    def _similarity(self, lhs, rhs, vectors):
        left, right = vectors[lhs.key], vectors[rhs.key]
        if len(left) > len(right):
            left, right = right, left
        cosine = sum(value * right.get(term, 0.0) for term, value in left.items())
        return EMBEDDING_WEIGHT * cosine + (1 - EMBEDDING_WEIGHT) * self._entity_overlap(lhs.entities, rhs.entities)

    def add(self, batch):
        new = [member for member in batch if member.key not in self.members]
        new.sort(key=lambda member: (member.date, member.key))
        for member in new:
            self._register(member)
        vectors = self._vectors()
        self._memo = {}
        for member in new:
            best_index, best_score = None, -1.0
            for index, story in enumerate(self.stories):
                scores = [self.similarity(member, other, vectors) for other in story["members"] if self.comparable(member, other)]
                if scores and max(scores) > best_score:
                    best_index, best_score = index, max(scores)
            if best_index is not None and best_score >= JOIN_THRESHOLD:
                story = self.stories[best_index]
                story["members"].append(member)
            else:
                story = {"id": member.key, "members": [member]}
                self.stories.append(story)
            self.to_check.add(story["id"])
        self._merge(vectors)

    def _average(self, lhs, rhs, vectors):
        scores = [self.similarity(a, b, vectors) for a in lhs["members"] for b in rhs["members"] if self.comparable(a, b)]
        return sum(scores) / len(scores) if scores else None

    def _merge(self, vectors):
        while True:
            best, best_score = None, -1.0
            for i in range(len(self.stories)):
                for j in range(i + 1, len(self.stories)):
                    if self.stories[i]["id"] not in self.to_check and self.stories[j]["id"] not in self.to_check:
                        continue
                    score = self._average(self.stories[i], self.stories[j], vectors)
                    if score is not None and score > best_score:
                        best, best_score = (i, j), score
            if best is None or best_score < MERGE_THRESHOLD:
                break
            i, j = best
            absorbed = self.stories.pop(j)
            self.stories[i]["members"].extend(absorbed["members"])
            self.to_check.discard(absorbed["id"])
            self.to_check.add(self.stories[i]["id"])
        self.to_check.clear()


def hypergeometric_lower_tail(population, successes, draws, observed):
    if observed >= min(successes, draws):
        return 1.0
    failures = population - successes
    lowest = max(0, draws - failures)
    highest = min(observed, successes, draws)
    if highest < lowest:
        return 0.0
    total = sum(math.comb(successes, k) * math.comb(failures, draws - k) for k in range(lowest, highest + 1))
    return min(1.0, total / float(math.comb(population, draws)))


GROUP_OF_POSITION = {
    demo_data.LEFT: "Left", demo_data.LEAN_LEFT: "Left", demo_data.CENTER: "Center",
    demo_data.LEAN_RIGHT: "Right", demo_data.RIGHT: "Right",
}
LEAN_GROUPS = ("Left", "Center", "Right")
STRENGTHS = (("Strong", 0.05), ("Clear", 0.15), ("Slight", 0.30))
HOLD_SECONDS = 12 * 3600
ACTIVITY_LEAD_SECONDS = 24 * 3600
MINIMUM_LABELLED_COVERAGE = 3
MINIMUM_SOURCES_ON_SIDE = 2
MAXIMUM_RATE_RATIO = 0.5
LISTED_STRENGTHS = ("Strong", "Clear")  # Standard sensitivity


def group_tests(active, covering):
    total_active = sum(active.values())
    total_covering = sum(covering.values())
    tests = []
    for group in LEAN_GROUPS:
        n, k = active[group], covering[group]
        rest_n, rest_k = total_active - n, total_covering - k
        testable = n >= MINIMUM_SOURCES_ON_SIDE and rest_n >= MINIMUM_SOURCES_ON_SIDE
        p_value = hypergeometric_lower_tail(total_active, n, total_covering, k) if testable else None
        passes_guard = n > 0 and rest_n > 0 and k * rest_n <= MAXIMUM_RATE_RATIO * rest_k * n
        strength = None
        if testable and passes_guard:
            for name, limit in STRENGTHS:
                if p_value <= limit + 1e-12:
                    strength = name
                    break
        expected = total_covering * n / float(total_active) if total_active else 0.0
        tests.append(dict(group=group, n=n, k=k, p=p_value, strength=strength, expected=expected, testable=testable))
    return tests


def judgement(tests):
    if sum(test["k"] for test in tests) < MINIMUM_LABELLED_COVERAGE:
        return "too few labelled sources", None
    if not any(test["testable"] for test in tests):
        return "no testable lean", None
    listed = [test for test in tests if test["strength"] in LISTED_STRENGTHS]
    if not listed:
        return "no gap", None
    listed.sort(key=lambda test: (test["p"], LEAN_GROUPS.index(test["group"])))
    return "gap", listed[0]


def assess(story_members, all_members, labels, now):
    """The coverage gap rule for one story at `now` (closed gaps included)."""
    start = min(member.date for member in story_members)
    window_end = start + datetime.timedelta(seconds=WINDOW_SECONDS)
    observation_end = max(start, min(now, window_end))
    lead_start = start - datetime.timedelta(seconds=ACTIVITY_LEAD_SECONDS)
    covered_from = {}
    for member in story_members:
        if member.date <= window_end and (member.feed not in covered_from or member.date < covered_from[member.feed]):
            covered_from[member.feed] = member.date
    timelines = []
    for feed, position in labels.items():
        dates = sorted(member.date for member in all_members if member.feed == feed and lead_start <= member.date <= window_end)
        active_from = dates[0] if dates else None
        if feed in covered_from:
            active_from = min(active_from, covered_from[feed]) if active_from else covered_from[feed]
        timelines.append((GROUP_OF_POSITION[position], active_from, covered_from.get(feed)))

    def tests_at(moment):
        active = {group: 0 for group in LEAN_GROUPS}
        covering = {group: 0 for group in LEAN_GROUPS}
        for group, active_from, covered in timelines:
            if active_from is not None and active_from <= moment:
                active[group] += 1
            if covered is not None and covered <= moment:
                covering[group] += 1
        return group_tests(active, covering)

    tests = tests_at(observation_end)
    hold_end = start + datetime.timedelta(seconds=HOLD_SECONDS)
    if now < hold_end:
        return "too early (judged from %s)" % hold_end.strftime("%H:%M UTC"), tests, None
    verdict, primary = judgement(tests)
    if verdict == "gap":
        return "gap", tests, primary
    if verdict == "no gap" and observation_end > hold_end:
        events = {hold_end}
        for _, active_from, covered in timelines:
            for moment in (active_from, covered):
                if moment is not None and hold_end < moment <= observation_end:
                    events.add(moment)
        checkpoints = sorted(events)
        retention_start = now - datetime.timedelta(hours=24)
        for index in range(len(checkpoints) - 2, -1, -1):
            if checkpoints[index + 1] <= retention_start:
                break
            earlier_verdict, earlier_primary = judgement(tests_at(checkpoints[index]))
            if earlier_verdict == "gap":
                current = [test for test in tests if test["group"] == earlier_primary["group"]][0]
                if current["k"] > earlier_primary["k"]:
                    return "closed gap", tests, earlier_primary
                break
    return verdict, tests, None


# MARK: - Self-test

def members_for(site):
    members = []
    for slug, articles in site.articles.items():
        for article in articles:
            lead = plain_text(site.content_html(article))[:LEAD_TEXT_LENGTH].strip()
            members.append(Member(article.unique_id, site.feed_url(slug), article.title, lead, article.date(site.base_time), article.story_key))
    return members


def expected_groups(members):
    groups = {}
    for member in members:
        group = member.story_key or member.key
        groups.setdefault(group, set()).add(member.key)
    return set(frozenset(group) for group in groups.values())


def cluster(members, batches):
    model = ClustererModel()
    for batch in batches:
        model.add(batch)
    return model, set(frozenset(member.key for member in story["members"]) for story in model.stories)


def run_check(port):
    problems = []
    base_time = start_time()
    site = DemoSite("http://localhost:%d" % port, base_time)

    def fail(message):
        problems.append(message)

    def fetch(url):
        parts = urlsplit(url)
        if parts.netloc != "localhost:%d" % port:
            fail("URL not on the demo server: " + url)
            return None
        status, content_type, body, _ = site.resolve(parts.path)
        if status != 200:
            fail("%d for %s" % (status, url))
            return None
        return content_type, body

    print("Building and validating every feed (time base %s)..." % iso_date(base_time))
    ids = set()
    item_count = 0
    text_lengths = {}
    image_count = 0
    for outlet in demo_data.OUTLETS:
        slug = outlet["slug"]
        fetched = fetch(site.feed_url(slug))
        if not fetched:
            continue
        feed = json.loads(fetched[1].decode("utf-8"))
        if feed.get("version") != JSON_FEED_VERSION:
            fail(slug + ": wrong version")
        for key in ("title", "home_page_url", "feed_url", "icon", "favicon", "items"):
            if not feed.get(key):
                fail("%s: missing %s" % (slug, key))
        if feed.get("feed_url") != site.feed_url(slug):
            fail(slug + ": feed_url does not match its address")
        for key, expected_size in (("icon", ICON_SIZE), ("favicon", FAVICON_SIZE)):
            icon = fetch(feed[key])
            if icon and png_size(icon[1]) != (expected_size, expected_size):
                fail("%s: %s is not a %d px PNG" % (slug, key, expected_size))
        if not fetch(feed["home_page_url"]):
            fail(slug + ": home page missing")
        items = feed["items"]
        if not 8 <= len(items) <= 15:
            fail("%s: %d articles, want 8 to 15" % (slug, len(items)))
        lengths = []
        for item in items:
            item_count += 1
            for key in ("id", "url", "title", "content_html", "date_published", "image"):
                if not item.get(key):
                    fail("%s: item missing %s" % (slug, key))
            if item["id"] in ids:
                fail("duplicate id " + item["id"])
            ids.add(item["id"])
            try:
                published = datetime.datetime.strptime(item["date_published"], "%Y-%m-%dT%H:%M:%SZ")
                if published > base_time:
                    fail(item["id"] + ": date in the future")
            except ValueError:
                fail(item["id"] + ": bad date")
            if "$" in item["title"]:
                fail(item["id"] + ": price sign in a headline")
            if not fetch(item["url"]):
                fail(item["id"] + ": article page missing")
            image = fetch(item["image"])
            if image:
                image_count += 1
                if png_size(image[1]) != (IMAGE_WIDTH, IMAGE_HEIGHT):
                    fail(item["id"] + ": picture is not %dx%d" % (IMAGE_WIDTH, IMAGE_HEIGHT))
            for src in re.findall(r'src="([^"]+)"', item["content_html"]):
                fetch(src)
            text = plain_text(item["content_html"])
            lengths.append(len(text))
            if len(text) < 600:
                fail("%s: only %d characters of text (the app warns below 600)" % (item["id"], len(text)))
            # Wireloom's wording says "lean"; the demo text keeps to that.
            for word in re.findall(r"[A-Za-z]+", item["title"] + " " + text):
                if re.fullmatch(r"sides?", word.lower()):
                    fail("%s: uses the word %r" % (item["id"], word))
        text_lengths[slug] = lengths

    opml = fetch(site.opml_url())
    if opml:
        root = ElementTree.fromstring(opml[1])
        outlines = root.findall("./body/outline")
        if len(outlines) != len(demo_data.OUTLETS):
            fail("OPML lists %d outlines" % len(outlines))
        for outline in outlines:
            fetch(outline.get("xmlUrl"))
            if outline.get("wireloom_leanAxis") != LEAN_AXIS_ID or outline.get("wireloom_leanPosition") not in demo_data.LEAN_NAMES:
                fail("OPML lean label missing for " + outline.get("text", "?"))
    for path in ("/", "/nothing-here"):
        status = site.resolve(path)[0]
        if (path == "/" and status != 200) or (path != "/" and status != 404):
            fail("unexpected status %d for %s" % (status, path))
    print("  %d feeds, %d articles, %d pictures, %d unique ids" % (len(demo_data.OUTLETS), item_count, image_count, len(ids)))

    print("\nOutlets (lean labels come in with the OPML file):")
    print("  %-20s %-11s %-6s %9s  %s" % ("Outlet", "Lean", "Items", "Avg text", "Feed text tier"))
    for outlet in demo_data.OUTLETS:
        lengths = text_lengths.get(outlet["slug"], [0])
        average = sum(lengths) / float(len(lengths))
        tier = "Full text" if average >= 1500 else ("Partial" if average >= 600 else "Short excerpts")
        if average < 1500:
            fail("%s: average text %d characters, below the app's full-text tier (1500)" % (outlet["slug"], average))
        print("  %-20s %-11s %-6d %9d  %s" % (outlet["name"], demo_data.LEAN_NAMES[outlet["lean"]], len(lengths), average, tier))

    print("\nSimulating the app's story grouping (TF-IDF, join 0.25, merge 0.20)...")
    members = members_for(site)
    by_feed = {}
    for member in members:
        by_feed.setdefault(member.feed, []).append(member)
    feed_order = [site.feed_url(outlet["slug"]) for outlet in demo_data.OUTLETS]
    scenarios = [("all feeds in one batch", [members])]
    scenarios.append(("one feed per batch, OPML order", [by_feed[feed] for feed in feed_order]))
    scenarios.append(("one feed per batch, reverse order", [by_feed[feed] for feed in reversed(feed_order)]))
    for shift in (3, 7):
        order = feed_order[shift:] + feed_order[:shift]
        scenarios.append(("one feed per batch, starting at feed %d" % (shift + 1), [by_feed[feed] for feed in order]))
    scenarios.append(("two batches of six feeds", [sum((by_feed[feed] for feed in feed_order[:6]), []), sum((by_feed[feed] for feed in feed_order[6:]), [])]))
    wanted = expected_groups(members)
    final_model = None
    for name, batches in scenarios:
        model, groups = cluster(members, batches)
        if final_model is None:
            final_model = model
        status = "as designed" if groups == wanted else "DIFFERENT"
        print("  %-38s %3d stories  %s" % (name, len(groups), status))
        if groups != wanted:
            fail("grouping differs from the design when " + name)
            for group in sorted(groups, key=sorted):
                if group not in wanted:
                    print("      unexpected group: " + ", ".join(sorted(group)))

    vectors = final_model._vectors()
    by_key = {member.key: member for member in members}
    weakest_join = 1.0
    strongest_cross = 0.0
    strongest_cross_pair = None
    for member in members:
        if member.story_key:
            mates = [other for other in members if other.story_key == member.story_key and other.key != member.key]
            best = max(final_model.similarity(member, other, vectors) for other in mates)
            weakest_join = min(weakest_join, best)
    for index, member in enumerate(members):
        for other in members[index + 1:]:
            if not final_model.comparable(member, other):
                continue
            if member.story_key and member.story_key == other.story_key:
                continue
            score = final_model.similarity(member, other, vectors)
            if score > strongest_cross:
                strongest_cross, strongest_cross_pair = score, (member.key, other.key)
    print("  Weakest best link inside a story: %.3f (joins at 0.25)" % weakest_join)
    print("  Strongest link between different stories: %.3f (%s / %s)" % (strongest_cross, strongest_cross_pair[0], strongest_cross_pair[1]))
    if weakest_join < 0.33:
        fail("a story article is close to the join threshold (%.3f)" % weakest_join)
    if strongest_cross >= MERGE_THRESHOLD:
        fail("two different stories are close to joining (%.3f)" % strongest_cross)

    labels = {site.feed_url(outlet["slug"]): outlet["lean"] for outlet in demo_data.OUTLETS}
    name_by_feed = {site.feed_url(outlet["slug"]): outlet["name"] for outlet in demo_data.OUTLETS}
    print("\nStories and what the app should show (Standard sensitivity, 3-day window):")
    for offset_hours in (0.25, 3.0, 8.0):
        now = base_time + datetime.timedelta(hours=offset_hours)
        print("\n  Assessed %s after the server starts:" % (("%d min" % (offset_hours * 60)) if offset_hours < 1 else ("%g h" % offset_hours)))
        for story in demo_data.STORIES:
            story_members = [by_key["wireloom-demo:%s:%s" % (slug, story["key"])] for slug, _, _, _ in story["articles"]]
            verdict, tests, primary = assess(story_members, members, labels, now)
            counts = " ".join("%s %d/%d" % (test["group"][0], test["k"], test["n"]) for test in tests)
            if primary:
                detail = "%s gap on the %s, p = %.4f, expected about %d, saw %d" % (primary["strength"], primary["group"], primary["p"], int(round(primary["expected"])), primary["k"])
                if verdict == "closed gap":
                    detail = "closed " + detail
            else:
                detail = verdict
            print("    %-40s %d sources  [%s]  %s" % (story["name"], len(story_members), counts, detail))
            if offset_hours == 0.25:
                story["_verdict"] = (verdict, primary)
    print("\n  Sources per story (lean in brackets):")
    for story in demo_data.STORIES:
        names = ["%s (%s)" % (OUTLETS_BY_SLUG[slug]["name"], demo_data.LEAN_NAMES[OUTLETS_BY_SLUG[slug]["lean"]]) for slug, _, _, _ in story["articles"]]
        print("    %s: %s" % (story["name"], ", ".join(names)))

    designed = {"nightbus": ("Right", "Strong"), "trees": ("Right", "Strong"), "rates": ("Left", "Strong")}
    for story in demo_data.STORIES:
        verdict, primary = story["_verdict"]
        want = designed.get(story["key"])
        if want:
            if verdict != "gap" or (primary["group"], primary["strength"]) != want:
                fail("%s: expected a %s gap on the %s, got %s" % (story["name"], want[1], want[0], verdict))
        elif verdict in ("gap", "closed gap"):
            fail("%s: unexpected coverage gap" % story["name"])

    print("\nDrawing every icon and picture from scratch to time it...")
    started = datetime.datetime.now()
    DemoSite(site.base_url, base_time).warm_up()
    print("  done in %.1f s" % (datetime.datetime.now() - started).total_seconds())

    print()
    if problems:
        print("FAILED with %d problem(s):" % len(problems))
        for problem in problems:
            print("  - " + problem)
        return 1
    print("All checks passed.")
    return 0


# MARK: - Server

class DemoHandler(BaseHTTPRequestHandler):
    site = None
    server_version = "WireloomDemo/1.0"

    def _respond(self, include_body):
        status, content_type, body, headers = self.site.resolve(self.path)
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-cache")
        for name, value in headers.items():
            self.send_header(name, value)
        self.end_headers()
        if include_body:
            self.wfile.write(body)

    def do_GET(self):
        self._respond(True)

    def do_HEAD(self):
        self._respond(False)

    def log_message(self, format, *args):
        sys.stdout.write("%s  %s\n" % (datetime.datetime.now().strftime("%H:%M:%S"), format % args))
        sys.stdout.flush()


class IPv6Server(ThreadingHTTPServer):
    address_family = socket.AF_INET6


def serve(port):
    base_time = start_time()
    site = DemoSite("http://localhost:%d" % port, base_time)
    DemoHandler.site = site
    servers = [ThreadingHTTPServer(("127.0.0.1", port), DemoHandler)]
    try:
        # "localhost" can resolve to ::1 first; answering there too avoids a fallback delay.
        servers.append(IPv6Server(("::1", port), DemoHandler))
    except OSError:
        pass
    threading.Thread(target=site.warm_up, daemon=True).start()
    for extra in servers[1:]:
        threading.Thread(target=extra.serve_forever, daemon=True).start()

    print("Wireloom demo feed server")
    print("Article dates count back from %s (now). Keep this running until the screenshots are done." % display_date(base_time))
    print()
    print("OPML (all outlets, with lean labels): %s" % site.opml_url())
    print()
    for outlet in demo_data.OUTLETS:
        print("  %-20s %-11s %s" % (outlet["name"], demo_data.LEAN_NAMES[outlet["lean"]], site.feed_url(outlet["slug"])))
    print()
    print("Press Control-C to stop.")
    try:
        servers[0].serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        for server in servers:
            server.server_close()


def main():
    parser = argparse.ArgumentParser(description="Serve invented news outlets for Wireloom App Store screenshots.")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="port to listen on (default %d)" % DEFAULT_PORT)
    parser.add_argument("--check", action="store_true", help="validate the feeds and simulate the app's grouping, then exit")
    args = parser.parse_args()
    if args.check:
        sys.exit(run_check(args.port))
    serve(args.port)


if __name__ == "__main__":
    main()
