#!/usr/bin/env python3
"""
Check every feed in Shared/Stories/SourceCatalog.json before a release.

For each feed it checks that:
  - the address answers HTTP 200 after redirects, and the final address is https;
  - the response parses as RSS, Atom or JSON Feed;
  - at least one item is dated within the last 14 days;
and it measures the average plain-text length of the items to report the
text level: "full" (1500 characters or more), "partial" (600 or more) or
"excerpt" (less than 600).

It prints one line per feed and a summary. The exit status is non-zero when any
feed fails, or when a feed's final address differs from the one in the catalog.
A text level that differs from the catalog's is reported but does not fail the
check: update the catalog by hand after looking at it.

Standard library only. Requests use a generic user agent, run one at a time
with a short pause between them, time out after 15 seconds, and are retried
at most once.

Usage:
  python3 scripts/check_source_catalog.py               # check the bundled catalog
  python3 scripts/check_source_catalog.py path.json     # check another file in the same format
  python3 scripts/check_source_catalog.py --json out.json   # also write the results as JSON

See Technotes/SourceCatalog.md.
"""

import argparse
import datetime
import email.utils
import gzip
import html
import html.entities
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
import zlib

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_CATALOG = os.path.join(REPO_ROOT, "Shared", "Stories", "SourceCatalog.json")

USER_AGENT = "Mozilla/5.0 (compatible; feed-check)"
TIMEOUT_SECONDS = 15
PAUSE_SECONDS = 0.4
RECENT_DAYS = 14
FULL_MINIMUM = 1500
PARTIAL_MINIMUM = 600
MAX_BYTES = 8 * 1024 * 1024


# MARK: - Fetching

def fetch(url):
	"""Returns (final_url, status, body bytes). Raises on network errors."""
	request = urllib.request.Request(url, headers={
		"User-Agent": USER_AGENT,
		"Accept": "application/rss+xml, application/atom+xml, application/feed+json, application/json, application/xml, text/xml, */*;q=0.5",
		"Accept-Encoding": "gzip, deflate",
	})
	with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
		body = response.read(MAX_BYTES)
		encoding = (response.headers.get("Content-Encoding") or "").lower()
		if encoding == "gzip":
			body = gzip.decompress(body)
		elif encoding == "deflate":
			try:
				body = zlib.decompress(body)
			except zlib.error:
				body = zlib.decompress(body, -zlib.MAX_WBITS)
		return response.geturl(), response.status, body


def fetch_with_retry(url):
	last_error = None
	for attempt in range(2):
		try:
			return fetch(url)
		except urllib.error.HTTPError as error:
			last_error = f"HTTP {error.code}"
			if error.code in (401, 403, 404, 410):
				break
		except Exception as error:  # noqa: BLE001 - any failure is reported, not raised
			last_error = type(error).__name__ + (f": {error.reason}" if hasattr(error, "reason") else "")
		if attempt == 0:
			time.sleep(2)
	raise RuntimeError(last_error or "failed")


# MARK: - Parsing

TAG_RE = re.compile(r"<[^>]+>")
SCRIPT_RE = re.compile(r"<(script|style)[^>]*>.*?</\1>", re.IGNORECASE | re.DOTALL)
SPACE_RE = re.compile(r"\s+")
XML_ENTITIES = {"amp", "lt", "gt", "quot", "apos"}


def plain_text(markup):
	if not markup:
		return ""
	text = SCRIPT_RE.sub(" ", markup)
	text = TAG_RE.sub(" ", text)
	text = html.unescape(text)
	return SPACE_RE.sub(" ", text).strip()


def local_name(tag):
	return tag.rsplit("}", 1)[-1].lower() if isinstance(tag, str) else ""


def parse_date(text):
	if not text:
		return None
	text = text.strip()
	try:
		parsed = email.utils.parsedate_to_datetime(text)
		if parsed is not None:
			if parsed.tzinfo is None:
				parsed = parsed.replace(tzinfo=datetime.timezone.utc)
			return parsed
	except (TypeError, ValueError, IndexError):
		pass
	iso = text.replace("Z", "+00:00")
	try:
		parsed = datetime.datetime.fromisoformat(iso)
		if parsed.tzinfo is None:
			parsed = parsed.replace(tzinfo=datetime.timezone.utc)
		return parsed
	except ValueError:
		return None


def replace_html_entities(text):
	"""XML parsers reject HTML entities such as &nbsp; that lenient feed parsers accept."""
	def replace(match):
		name = match.group(1)
		if name in XML_ENTITIES:
			return match.group(0)
		codepoint = html.entities.name2codepoint.get(name)
		return f"&#{codepoint};" if codepoint else ""
	return re.sub(r"&([A-Za-z][A-Za-z0-9]*);", replace, text)


def parse_xml_feed(body):
	try:
		root = ET.fromstring(body)
	except ET.ParseError:
		text = body.decode("utf-8", errors="replace")
		text = re.sub(r"<!DOCTYPE[^>]*>", "", text, flags=re.IGNORECASE)
		text = re.sub(r"^\s*<\?xml[^>]*\?>", "", text)
		root = ET.fromstring(replace_html_entities(text).strip())

	kind = local_name(root.tag)
	items = []
	if kind in ("rss", "rdf"):
		feed_kind = "RSS"
		elements = [element for element in root.iter() if local_name(element.tag) == "item"]
	elif kind == "feed":
		feed_kind = "Atom"
		elements = [element for element in root if local_name(element.tag) == "entry"]
	else:
		raise ValueError(f"not a feed (root element <{kind}>)")

	for element in elements:
		texts = []
		date = None
		for child in element:
			name = local_name(child.tag)
			if name in ("description", "encoded", "content", "summary"):
				texts.append("".join(child.itertext()) if len(child) else (child.text or ""))
			elif name in ("pubdate", "date", "published", "updated", "issued", "modified") and date is None:
				date = parse_date(child.text)
		items.append((max((plain_text(text) for text in texts), key=len, default=""), date))
	return feed_kind, items


def parse_json_feed(body):
	document = json.loads(body)
	if not isinstance(document, dict) or "items" not in document:
		raise ValueError("JSON without items")
	items = []
	for item in document.get("items") or []:
		texts = [item.get("content_html") or "", item.get("content_text") or "", item.get("summary") or ""]
		date = parse_date(item.get("date_published") or item.get("date_modified"))
		items.append((max((plain_text(text) for text in texts), key=len), date))
	return "JSON Feed", items


def parse_feed(body):
	stripped = body.lstrip()
	if stripped[:1] == b"{":
		return parse_json_feed(body)
	if stripped[:3] == b"\xef\xbb\xbf":
		body = stripped[3:]
	if re.match(rb"\s*(<!--.*?-->\s*)*<(!doctype html|html)", body[:2000], re.IGNORECASE | re.DOTALL):
		raise ValueError("an HTML page, not a feed")
	return parse_xml_feed(body)


def text_level(average):
	if average >= FULL_MINIMUM:
		return "full"
	if average >= PARTIAL_MINIMUM:
		return "partial"
	return "excerpt"


# MARK: - Checking

def check_feed(url, now=None):
	"""Returns a dict describing the feed. `ok` is False with a `reason` on failure."""
	now = now or datetime.datetime.now(datetime.timezone.utc)
	result = {"url": url, "ok": False, "reason": "", "finalURL": url, "kind": "", "itemCount": 0, "newest": None, "averageText": 0, "textLevel": ""}
	try:
		final_url, status, body = fetch_with_retry(url)
	except RuntimeError as error:
		result["reason"] = str(error)
		return result
	result["finalURL"] = final_url
	if status != 200:
		result["reason"] = f"HTTP {status}"
		return result
	if not final_url.startswith("https://"):
		result["reason"] = "not https after redirects"
		return result
	try:
		kind, items = parse_feed(body)
	except Exception as error:  # noqa: BLE001
		result["reason"] = f"does not parse: {str(error)[:60]}"
		return result
	result["kind"] = kind
	result["itemCount"] = len(items)
	if not items:
		result["reason"] = "no items"
		return result
	dates = [date for _, date in items if date is not None]
	newest = max(dates) if dates else None
	result["newest"] = newest.date().isoformat() if newest else None
	lengths = [len(text) for text, _ in items]
	average = sum(lengths) // len(lengths)
	result["averageText"] = average
	result["textLevel"] = text_level(average)
	if newest is None:
		result["reason"] = "items have no dates"
		return result
	if (now - newest).days > RECENT_DAYS:
		result["reason"] = f"newest item {result['newest']}"
		return result
	result["ok"] = True
	return result


def main():
	parser = argparse.ArgumentParser(description="Check the feeds in the source catalog.")
	parser.add_argument("catalog", nargs="?", default=DEFAULT_CATALOG)
	parser.add_argument("--json", dest="json_out", help="also write the results to this file")
	arguments = parser.parse_args()

	with open(arguments.catalog, encoding="utf-8") as file:
		catalog = json.load(file)

	results = []
	failures = 0
	moved = 0
	level_changes = 0
	print(f"{'SOURCE':<30} {'FEED':<22} {'RESULT':<6} {'ITEMS':>5} {'NEWEST':<10} {'TEXT':>6} {'LEVEL':<8} NOTE")
	for source in catalog.get("sources", []):
		for feed in source.get("feeds", []):
			result = check_feed(feed["url"])
			result["sourceID"] = source.get("id")
			result["title"] = feed.get("title")
			notes = []
			if result["ok"] and result["finalURL"] != feed["url"]:
				notes.append(f"moved to {result['finalURL']}")
				moved += 1
			if result["ok"] and feed.get("textLevel") and feed["textLevel"] != result["textLevel"]:
				notes.append(f"catalog says {feed['textLevel']}")
				level_changes += 1
			if not result["ok"]:
				failures += 1
				notes.append(result["reason"])
			results.append(result)
			print(f"{source.get('name', '')[:30]:<30} {str(feed.get('title'))[:22]:<22} {'ok' if result['ok'] else 'FAIL':<6} {result['itemCount']:>5} {str(result['newest'] or '-'):<10} {result['averageText']:>6} {result['textLevel'] or '-':<8} {'; '.join(notes)}")
			sys.stdout.flush()
			time.sleep(PAUSE_SECONDS)

	print()
	print(f"{len(results)} feeds: {len(results) - failures} ok, {failures} failed, {moved} moved, {level_changes} with a different text level.")

	if arguments.json_out:
		with open(arguments.json_out, "w", encoding="utf-8") as file:
			json.dump(results, file, indent=1)

	return 1 if failures or moved else 0


if __name__ == "__main__":
	sys.exit(main())
