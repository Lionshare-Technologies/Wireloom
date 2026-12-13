// ReaderViewExtraction.js
// Wireloom
//
// Runs Mozilla Readability (Readability.js) over an article page's HTML, on the device.
// ReadabilityRunner.swift installs this script and Readability.js in Wireloom's own
// content world of a hidden web view, never in a web page's world.
//
// The page's HTML is never loaded as a page. DOMParser turns it into an inert document
// that has no browsing context: its scripts do not run, and its images, stylesheets,
// fonts, frames and other resources are not requested.

"use strict";

// Elements left out of the reader view's HTML. Readability already removes scripts,
// styles and most embeds; this also covers anything it keeps.
const wireloomRemovedElements = "script, noscript, template, style, link, meta, base, object, embed, applet, frame, frameset";

// Attributes that hold a URL, which must not be a script URL.
const wireloomURLAttributes = new Set(["href", "src", "action", "formaction", "poster", "xlink:href", "data"]);

// Returns the article as a JSON string, or the string "null" when Readability finds none.
function wireloomReaderViewExtract(html, pageURL) {
	const doc = new DOMParser().parseFromString(html, "text/html");
	wireloomSetBaseURL(doc, pageURL);

	const reader = new Readability(doc, { serializer: wireloomSanitizedHTML });
	const article = reader.parse();
	if (!article) {
		return "null";
	}

	return JSON.stringify({
		title: article.title,
		byline: article.byline,
		dir: article.dir,
		lang: article.lang,
		content: article.content,
		textContent: article.textContent,
		excerpt: article.excerpt,
		siteName: article.siteName,
		publishedTime: article.publishedTime
	});
}

// Readability makes relative links and image addresses absolute against the document's
// base URL. A parsed document has none of its own, so give it the page's address, or the
// page's own <base>, resolved against that address.
function wireloomSetBaseURL(doc, pageURL) {
	let baseURL = pageURL;
	const pageBase = doc.querySelector("base[href]");
	if (pageBase) {
		try {
			const resolved = new URL(pageBase.getAttribute("href"), pageURL);
			if (resolved.protocol === "http:" || resolved.protocol === "https:") {
				baseURL = resolved.href;
			}
		} catch (error) {
			// An unusable <base> is ignored, as a browser would.
		}
	}

	for (const base of doc.querySelectorAll("base")) {
		base.remove();
	}
	const base = doc.createElement("base");
	base.setAttribute("href", baseURL);
	const head = doc.head || doc.documentElement;
	head.insertBefore(base, head.firstChild);
}

// Readability's serializer: removes anything that could run script, then returns the HTML.
function wireloomSanitizedHTML(element) {
	for (const node of element.querySelectorAll(wireloomRemovedElements)) {
		node.remove();
	}

	for (const node of element.querySelectorAll("*")) {
		for (const attribute of Array.from(node.attributes)) {
			const name = attribute.name.toLowerCase();
			if (name.startsWith("on") || name === "srcdoc") {
				node.removeAttribute(attribute.name);
			} else if (wireloomURLAttributes.has(name) && wireloomIsScriptURL(attribute.value)) {
				node.removeAttribute(attribute.name);
			}
		}
	}

	return element.innerHTML;
}

function wireloomIsScriptURL(value) {
	// Browsers ignore tabs, newlines and leading spaces in a URL, so "\tjavascript:" counts too.
	const compact = value.replace(/[\u0000- ]/g, "").toLowerCase();
	return compact.startsWith("javascript:") || compact.startsWith("vbscript:") || compact.startsWith("data:text/html");
}
