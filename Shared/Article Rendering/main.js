// Here we are making iframes responsive.  Particularly useful for inline Youtube videos.
function wrapFrames() {
	document.querySelectorAll("iframe").forEach(element => {
		if (getComputedStyle(element).display === "none") {
			return;
		}
		if (parseInt(element.height) > 0) {
			preserveAspectRatioOfFixedSizeFrame(element);
			return;
		}
		var wrapper = document.createElement("div");
		wrapper.classList.add("iframeWrap");
		element.parentNode.insertBefore(wrapper, element);
		wrapper.appendChild(element);
	});
}

// Optimole lazy-loading leaves src as about:blank, with the real URL in data-opt-src.
// <https://github.com/Ranchero-Software/NetNewsWire/issues/5545>
function loadLazyIframes() {
	document.querySelectorAll("iframe[data-opt-src]").forEach(element => {
		const src = element.getAttribute("src");
		const lazySrc = element.getAttribute("data-opt-src");
		if ((!src || src === "about:blank") && /^https?:\/\//i.test(lazySrc)) {
			element.src = lazySrc;
		}
	});
}

// The stylesheet clamps iframes to the article width with max-width: 100%,
// which leaves an attribute-sized iframe with its full height — distorted,
// and a huge blank box when the embed fails to load. Let the height follow
// the width instead.
function preserveAspectRatioOfFixedSizeFrame(element) {
	const numeric = /^[1-9]\d*$/;
	const width = element.getAttribute("width");
	const height = element.getAttribute("height");
	if (!numeric.test(width) || !numeric.test(height) || element.style.height) {
		return;
	}
	element.style.aspectRatio = width + " / " + height;
	element.style.height = "auto";
}

// Strip out color and font styling

function stripStylesFromElement(element, propertiesToStrip) {
	for (name of propertiesToStrip) {
		element.style.removeProperty(name);
	}
}

// Strip inline styles that could harm readability.
function stripStyles() {
	document.getElementsByTagName("body")[0].querySelectorAll("style, link[rel=stylesheet]").forEach(element => element.remove());
	// Removing "background" and "font" will also remove properties that would be reflected in them, e.g., "background-color" and "font-family"
	// The stylesheet forces images to height: auto, so an author aspect-ratio box can't be filled by its image — content after the box overlaps the overflowing image.
	// Iframes keep their aspect-ratio: without it an iframe with no pixel height collapses to the default 150px.
	document.getElementsByTagName("body")[0].querySelectorAll("[style]").forEach(element => {
		const isIframe = element.tagName === "IFRAME";
		stripStylesFromElement(element, isIframe ? ["color", "background", "font", "max-width", "max-height", "position"] : ["color", "background", "font", "max-width", "max-height", "position", "aspect-ratio"]);
	});
}

// Constrain the height of iframes whose heights are defined relative to the document body to be at most
// 50% of the viewport width.
function constrainBodyRelativeIframes() {
	let iframes = document.getElementsByTagName("iframe");

	for (iframe of iframes) {
		// The article body container is positioned, so it — not document.body —
		// is the offsetParent for iframes with no positioned ancestor in the content.
		const offsetParent = iframe.offsetParent;
		if (offsetParent === document.body || (offsetParent && (offsetParent.classList.contains("articleBody") || offsetParent.classList.contains("article-body")))) {
			let heightAttribute = iframe.style.height;

			if (/%|vw|vh$/i.test(heightAttribute)) {
				iframe.classList.add("nnw-constrained");
			}
		}
	}
}

// An image served from the timeline’s copy falls back to its original URL when the copy can’t be loaded.
// Registered at document start, and capturing, since error events don’t bubble.
document.addEventListener("error", event => {
	const element = event.target;
	if (element instanceof HTMLImageElement && element.hasAttribute("data-nnw-src")) {
		const originalSrc = element.getAttribute("data-nnw-src");
		element.removeAttribute("data-nnw-src");
		element.src = originalSrc;
	}
}, true);

// Wireloom: the Coverage section (ArticleCoverageSection). Both listeners are on the
// document, so they keep working when the app replaces the section in a loaded page.

// A source's icon covers its letter only once the icon has loaded, so a source with
// no icon keeps its letter. Capturing, since load events don't bubble.
document.addEventListener("load", event => {
	const element = event.target;
	if (element instanceof HTMLImageElement && element.classList.contains("wl-icon") && element.parentElement) {
		element.parentElement.classList.add("wl-has-icon");
	}
}, true);

// Shows the sources of one side, or of every side for "all". The style sheet does the
// showing, from the section's data-wl-filter. A side the section has no button for is ignored.
function wlSetCoverageFilter(section, filter) {
	const buttons = Array.from(section.querySelectorAll("button[data-wl-filter]"));
	if (!buttons.some(button => button.getAttribute("data-wl-filter") === filter)) {
		return;
	}
	section.setAttribute("data-wl-filter", filter);
	for (const button of buttons) {
		button.setAttribute("aria-pressed", button.getAttribute("data-wl-filter") === filter ? "true" : "false");
	}
}

document.addEventListener("click", event => {
	if (!(event.target instanceof Element)) {
		return;
	}
	const button = event.target.closest("#wireloomCoverage button[data-wl-filter]");
	if (!button) {
		return;
	}
	const section = button.closest("#wireloomCoverage");
	if (section) {
		wlSetCoverageFilter(section, button.getAttribute("data-wl-filter"));
	}
});

// Wireloom: a picture is shown once.
//
// Feeds repeat pictures: the article image again at the top of the text, a lazy-loading image and
// its <noscript> copy, the same photo at two sizes. The first one in the page is kept (the article
// image, then the text, then the enclosures) and the later ones are hidden.
//
// wlImageIdentity says when two addresses are the same picture. It is the rule of
// ArticleRenderer.imageIdentity, which leaves a repeated article image or enclosure out of the page
// in the first place:
//
// 1. A resizing service that takes the picture's address as a query parameter (url, src, u, image,
//    img or source, as in /_next/image?url=…photo.jpg&w=800) stands for the address it wraps.
// 2. The scheme, host, port and fragment are ignored: copies are often served by a CDN or a
//    resizing proxy that puts the original address in its path (i0.wp.com/example.com/uploads/photo.jpg).
// 3. The identity is the last two path components (the folder and the file name), lowercased.
//    Different file names in one folder are always different pictures.
// 4. These are taken off the end of the file name, before its extension: a second extension an
//    image optimizer adds (photo.jpg.webp), a WordPress size (photo-1024x683.jpg) or -scaled, a
//    WordPress edit stamp (photo-e1699999999999.jpg), a high-resolution mark (photo_2x.png,
//    photo@2x.png), and _thumb or _preview.
// 5. When the file name has an image extension, the query is ignored (?w=1024,
//    ?quality=75&strip=all&w=744, ?resize=…, ?fit=…). When it has none (/image.php?id=12,
//    /photo/12345?w=800), the query is part of the identity, without the parameters in
//    wlSizeQueryParameters, since there the query may be what says which picture it is.
//
// An <img> has one address: data-nnw-src (the original of an image served from the timeline's
// copy), else src, which wlLoadLazyImages has filled from data-lazy-src, data-src or data-original,
// else the first candidate of its srcset or of its <picture>'s first <source>. The other srcset
// candidates and <source>s are sizes of that picture and are not compared.

const wlImageExtensions = new Set(["jpg", "jpeg", "jpe", "jfif", "png", "gif", "webp", "avif", "heic", "heif", "bmp", "tif", "tiff", "svg", "ico"]);
const wlAddedImageExtensions = new Set(["webp", "avif"]);
const wlWrappedURLQueryParameters = new Set(["url", "src", "u", "image", "img", "source"]);
const wlSizeQueryParameters = new Set(["w", "h", "width", "height", "q", "quality", "fit", "crop", "resize", "zoom", "dpr", "auto", "fm", "format", "strip", "ssl", "name", "size"]);
const wlMaximumUnwrappingDepth = 2;
const wlLazySourceAttributes = ["data-lazy-src", "data-src", "data-original"];
const wlLazySrcsetAttributes = ["data-lazy-srcset", "data-srcset"];

// A picture narrower or shorter than this is decoration (an icon, an avatar, an emoji, a rule):
// it may repeat, and it never joins a gallery.
const wlMinimumContentImageSize = 120;
const wlDecorationClassPattern = /(?:^|[\s_-])(?:emoji|twemoji|smiley|avatar|gravatar|icon|nozoom|activityIndicator)(?:$|[\s_-])/i;

const wlCaptionSelector = "figcaption, .wp-caption-text, .wp-element-caption, .nnw-primary-image-caption, .nnw-enclosure-caption, [class*='caption-text'], [class*='image-caption'], [class*='img-caption'], [class*='photo-caption']";
const wlArticleBodySelector = "#bodyContainer, #body-container, .articleBody, .article-body";
// What may be wrapped around a picture with nothing else in it.
const wlImageWrapperTags = new Set(["A", "P", "DIV", "FIGURE", "PICTURE", "SPAN", "CENTER", "NOSCRIPT", "B", "STRONG", "EM", "I", "FONT"]);
const wlRepeatClass = "wl-repeat";

// The hidden repeats of each kept picture whose size isn't known yet.
const wlUnconfirmedRepeats = new WeakMap();

function wlFileExtension(fileName) {
	const dotIndex = fileName.lastIndexOf(".");
	return dotIndex > 0 ? fileName.substring(dotIndex + 1).toLowerCase() : null;
}

function wlHasImageExtension(fileName) {
	return wlImageExtensions.has(wlFileExtension(fileName));
}

// The address a resizing service was asked for, when a query parameter holds one.
// An address with no scheme gets a stand-in host, which the identity ignores.
function wlWrappedImageURLString(url) {
	for (const [name, value] of url.searchParams) {
		if (!value || !wlWrappedURLQueryParameters.has(name.toLowerCase())) {
			continue;
		}
		const fileName = value.split(/[?#]/)[0].split("/").pop();
		if (!wlHasImageExtension(fileName)) {
			continue;
		}
		return value.includes("://") ? value : "https://wrapped.invalid/" + value.replace(/^\/+/, "");
	}
	return null;
}

// Null for an address that can't be compared: a data: or blob: URL, or one with no path.
function wlImageIdentity(urlString, baseURI, unwrappingDepth = wlMaximumUnwrappingDepth) {
	let url;
	try {
		url = new URL(String(urlString).trim(), baseURI || undefined);
	} catch (error) {
		return null;
	}
	if (/^(?:data|blob|about|javascript):$/i.test(url.protocol)) {
		return null;
	}
	const wrappedURLString = unwrappingDepth > 0 ? wlWrappedImageURLString(url) : null;
	if (wrappedURLString) {
		return wlImageIdentity(wrappedURLString, null, unwrappingDepth - 1);
	}

	let path = url.pathname;
	try {
		path = decodeURIComponent(path);
	} catch (error) {
		// A stray % in the path: compare it as it is.
	}
	const pathComponents = path.split("/").filter(component => component !== "");
	if (pathComponents.length === 0) {
		return null;
	}
	let fileName = pathComponents[pathComponents.length - 1];
	if (wlAddedImageExtensions.has(wlFileExtension(fileName))) {
		const shortenedFileName = fileName.substring(0, fileName.lastIndexOf("."));
		if (wlHasImageExtension(shortenedFileName)) {
			fileName = shortenedFileName;
		}
	}
	fileName = fileName.replace(/-(?:\d+x\d+|scaled)(?=\.[A-Za-z0-9]+$)/, "").replace(/-e\d{10,13}(?=\.[A-Za-z0-9]+$)/, "").replace(/[_@][23]x(?=\.[A-Za-z0-9]+$)/, "").replace(/_(?:thumb|preview)(?=\.[A-Za-z0-9]+$)/, "");
	const identity = pathComponents.slice(-2, -1).concat(fileName).join("/").toLowerCase();
	if (wlHasImageExtension(fileName)) {
		return identity;
	}
	const query = Array.from(url.searchParams).filter(([name]) => !wlSizeQueryParameters.has(name.toLowerCase())).map(([name, value]) => name + "=" + value).sort().join("&");
	return query === "" ? identity : identity + "?" + query;
}

function wlIsLoadableImageURL(urlString) {
	return typeof urlString === "string" && urlString.trim() !== "" && !/^\s*(?:data|blob|about|javascript):/i.test(urlString) && !/[{}]/.test(urlString);
}

function wlFirstSrcsetCandidate(srcset) {
	const candidate = (srcset || "").trim().split(/\s+/)[0].replace(/,+$/, "");
	return wlIsLoadableImageURL(candidate) ? candidate : null;
}

// Lazy-loading images keep the real address in a data attribute, with a placeholder or nothing
// in src, for a script of the site's that never runs here.
function wlLoadLazyImages() {
	document.querySelectorAll("img, picture > source").forEach(element => {
		if (element.closest("#wireloomCoverage") || element.hasAttribute("data-nnw-src") || element.hasAttribute("data-canonical-src")) {
			return;
		}
		for (const name of wlLazySrcsetAttributes) {
			const srcset = element.getAttribute(name);
			if (wlFirstSrcsetCandidate(srcset)) {
				element.setAttribute("srcset", srcset);
				break;
			}
		}
		if (element.tagName !== "IMG") {
			return;
		}
		for (const name of wlLazySourceAttributes) {
			const source = element.getAttribute(name);
			if (wlIsLoadableImageURL(source)) {
				if (element.getAttribute("src") !== source) {
					element.setAttribute("src", source);
				}
				break;
			}
		}
	});
}

function wlImageSource(img) {
	const originalSource = img.getAttribute("data-nnw-src");
	if (wlIsLoadableImageURL(originalSource)) {
		return originalSource;
	}
	const source = img.getAttribute("src");
	if (wlIsLoadableImageURL(source)) {
		return source;
	}
	const candidate = wlFirstSrcsetCandidate(img.getAttribute("srcset"));
	if (candidate) {
		return candidate;
	}
	const pictureSource = img.parentElement && img.parentElement.tagName === "PICTURE" ? img.parentElement.querySelector("source[srcset]") : null;
	return pictureSource ? wlFirstSrcsetCandidate(pictureSource.getAttribute("srcset")) : null;
}

// A width or height in pixels from the attribute, else from the inline style. Null for none, a percentage or another unit.
function wlPixelDimension(img, name) {
	for (const value of [img.getAttribute(name), img.style[name]]) {
		const match = /^\s*(\d+(?:\.\d+)?)(?:px)?\s*$/i.exec(value || "");
		if (match) {
			return parseFloat(match[1]);
		}
	}
	return null;
}

// "content", "decoration", or "unknown" for a picture with no size attributes that hasn't loaded.
function wlImageKind(img) {
	if (wlDecorationClassPattern.test(img.getAttribute("class") || "") || img.id === "nnwImageIcon") {
		return "decoration";
	}
	const width = wlPixelDimension(img, "width");
	const height = wlPixelDimension(img, "height");
	if ((width !== null && width < wlMinimumContentImageSize) || (height !== null && height < wlMinimumContentImageSize)) {
		return "decoration";
	}
	if (width !== null || height !== null) {
		return "content";
	}
	if (img.complete && img.naturalWidth > 0) {
		return img.naturalWidth < wlMinimumContentImageSize && img.naturalHeight < wlMinimumContentImageSize ? "decoration" : "content";
	}
	return "unknown";
}

function wlIsRendered(element) {
	return getComputedStyle(element).display !== "none";
}

function wlIsCaption(element) {
	return element.matches(wlCaptionSelector) && !element.querySelector("img, iframe, video, picture, table");
}

// True for what a wrapper may have beside its picture: white space, line breaks, the picture's
// caption, <source>s, a <noscript> the browser didn't parse, and hidden repeats.
function wlIsImageFurniture(node) {
	if (node.nodeType === Node.TEXT_NODE) {
		return node.textContent.trim() === "";
	}
	if (node.nodeType !== Node.ELEMENT_NODE) {
		return true;
	}
	if (node.tagName === "BR" || node.tagName === "SOURCE" || node.classList.contains(wlRepeatClass)) {
		return true;
	}
	if (node.tagName === "NOSCRIPT" && node.children.length === 0) {
		return true;
	}
	return wlIsCaption(node);
}

// The outermost element that holds this picture and nothing else but its caption: the <figure>,
// <p>, <a> or <div> around it. The picture itself when it has text or other pictures beside it.
// Never `limit` or anything outside it.
function wlImageBlock(img, limit) {
	let block = img;
	while (true) {
		const parent = block.parentElement;
		if (!parent || parent === limit || parent === document.body || !wlImageWrapperTags.has(parent.tagName) || parent.matches(wlArticleBodySelector) || parent.classList.contains("wl-gallery")) {
			return block;
		}
		for (const sibling of parent.childNodes) {
			if (sibling !== block && !wlIsImageFurniture(sibling)) {
				return block;
			}
		}
		block = parent;
	}
}

function wlCaption(block) {
	if (block.tagName === "IMG") {
		return null;
	}
	for (const element of block.querySelectorAll(wlCaptionSelector)) {
		if (wlIsCaption(element) && !element.closest("." + wlRepeatClass) && element.textContent.trim() !== "") {
			return element;
		}
	}
	return null;
}

function wlNormalizedText(element) {
	return element.textContent.replace(/\s+/g, " ").trim();
}

// Puts a hidden repeat's caption with the kept picture, which has none. False when there's no good place for it.
function wlMoveCaption(caption, kept, keptBlock) {
	const container = kept.closest(".nnw-primary-image, .nnw-enclosure");
	if (container) {
		const div = document.createElement("div");
		div.className = container.classList.contains("nnw-primary-image") ? "nnw-primary-image-caption" : "nnw-enclosure-caption";
		div.textContent = wlNormalizedText(caption);
		container.appendChild(div);
		caption.remove();
		return true;
	}
	let figure = kept.closest("figure");
	if (!figure || !keptBlock.contains(figure)) {
		if (keptBlock === kept && kept.parentElement.closest("p, h1, h2, h3, h4, h5, h6, li, td, a")) {
			return false;
		}
		figure = document.createElement("figure");
		keptBlock.parentNode.insertBefore(figure, keptBlock);
		figure.appendChild(keptBlock);
	}
	let figcaption = caption;
	if (caption.tagName !== "FIGCAPTION") {
		figcaption = document.createElement("figcaption");
		while (caption.firstChild) {
			figcaption.appendChild(caption.firstChild);
		}
		caption.remove();
	}
	figure.appendChild(figcaption);
	return true;
}

// Hides a picture that repeats `kept`, with the wrapper it was alone in. Its caption goes too
// when it says what the kept picture's caption says; it moves to the kept picture when that has
// none; otherwise it stays where it is, without its picture.
function wlHideRepeat(img, kept) {
	let block = wlImageBlock(img, null);
	const caption = wlCaption(block);
	if (caption) {
		const keptBlock = wlImageBlock(kept, null);
		const keptCaption = wlCaption(keptBlock);
		const isSameCaption = keptCaption && wlNormalizedText(keptCaption).toLowerCase() === wlNormalizedText(caption).toLowerCase();
		if (!isSameCaption && (keptCaption || !wlMoveCaption(caption, kept, keptBlock))) {
			block = wlImageBlock(img, caption.parentElement);
		}
	}
	block.classList.add(wlRepeatClass);
	// A lazy image that isn't rendered is never downloaded.
	img.setAttribute("loading", "lazy");
	return block;
}

function wlHideRepeatedImages() {
	const keptImages = new Map();
	for (const img of document.body.querySelectorAll("img")) {
		if (img.closest("#wireloomCoverage, ." + wlRepeatClass)) {
			continue;
		}
		if (wlImageKind(img) === "decoration" || !wlIsRendered(img)) {
			continue;
		}
		const identity = wlImageIdentity(wlImageSource(img), document.baseURI);
		if (!identity) {
			continue;
		}
		const kept = keptImages.get(identity);
		if (!kept) {
			keptImages.set(identity, img);
			continue;
		}
		const block = wlHideRepeat(img, kept);
		if (wlImageKind(kept) === "unknown") {
			const repeats = wlUnconfirmedRepeats.get(kept) || [];
			repeats.push(block);
			wlUnconfirmedRepeats.set(kept, repeats);
		}
	}
}

// A kept picture that turns out to be decoration, such as a small ornament between sections, gets its repeats back.
function wlShowRepeatsOfDecoration(img) {
	const repeats = wlUnconfirmedRepeats.get(img);
	if (!repeats) {
		return;
	}
	wlUnconfirmedRepeats.delete(img);
	if (wlImageKind(img) !== "decoration") {
		return;
	}
	for (const block of repeats) {
		block.classList.remove(wlRepeatClass);
		const images = block.tagName === "IMG" ? [block] : block.querySelectorAll("img");
		images.forEach(repeat => repeat.removeAttribute("loading"));
	}
}

document.addEventListener("load", event => {
	if (event.target instanceof HTMLImageElement) {
		wlShowRepeatsOfDecoration(event.target);
	}
}, true);

// Convert all Feedbin proxy images to be used as src, otherwise change image locations to be absolute if not already
function convertImgSrc() {
	document.querySelectorAll("img").forEach(element => {
		if (element.hasAttribute("data-canonical-src")) {
			element.src = element.getAttribute("data-canonical-src")
		} else if (element.hasAttribute("src") && !element.hasAttribute("data-nnw-src") && !/^[a-z]+\:\/\//i.test(element.src)) {
			element.src = new URL(element.src, document.baseURI).href;
		}
	});
}

// Wrap tables in an overflow-x: auto; div
function wrapTables() {
	var tables = document.querySelectorAll("div.articleBody table");

	for (table of tables) {
		var wrapper = document.createElement("div");
		wrapper.className = "nnw-overflow";
		table.parentNode.insertBefore(wrapper, table);
		wrapper.appendChild(table);

		// A negative side margin — usually from the site's own page layout —
		// would put part of the table where the wrapper can't scroll to it.
		if (parseFloat(getComputedStyle(table).marginLeft) < 0) {
			table.style.marginLeft = "0";
		}
		if (parseFloat(getComputedStyle(table).marginRight) < 0) {
			table.style.marginRight = "0";
		}
	}
}

// Add the playsinline attribute to any HTML5 videos that don"t have it.
// Without this attribute videos may autoplay and take over the whole screen
// on an iphone when viewing an article.
function inlineVideos() {
	document.querySelectorAll("video").forEach(element => {
		element.setAttribute("playsinline", true);
		if (!element.classList.contains("nnwAnimatedGIF")) {
			element.setAttribute("controls", true);
			element.removeAttribute("autoplay");
		}
	});
}

// Remove some children (currently just spans) from pre elements to work around a strange clipping issue
var ElementUnwrapper = {
	unwrapSelector: "span",
	unwrapElement: function (element) {
		var parent = element.parentNode;
		var children = Array.from(element.childNodes);

		for (child of children) {
			parent.insertBefore(child, element);
		}

		parent.removeChild(element);
	},
	// `elements` can be a selector string, an element, or a list of elements
	unwrapAppropriateChildren: function (elements) {
		if (typeof elements[Symbol.iterator] !== 'function')
			elements = [elements];
		else if (typeof elements === "string")
			elements = document.querySelectorAll(elements);

		for (element of elements) {
			for (unwrap of element.querySelectorAll(this.unwrapSelector)) {
				this.unwrapElement(unwrap);
			}

			element.normalize()
		}
	}
};

function flattenPreElements() {
	ElementUnwrapper.unwrapAppropriateChildren("div.articleBody td > pre");
}

function reloadArticleImage(imageSrc) {
	var image = document.getElementById("nnwImageIcon");
	image.src = imageSrc + "?" + new Date().getTime();
}

function stopMediaPlayback() {
	document.querySelectorAll("iframe").forEach(element => {
		var iframeSrc = element.src;
		element.src = iframeSrc;
	});

	// We pause all videos that have controls.  Video without controls shouldn't
	// have sound and are actually converted gifs.  Basically if the user can't
	// start the video again, don't stop it.
	document.querySelectorAll("video, audio").forEach(element => {
		if (element.hasAttribute("controls")) {
			element.pause();
		}
	});
}

// The element at the top of the viewport, how far through it the viewport top is,
// and any remaining distance. A scroll offset alone means nothing once the article
// reflows at a different width.
let scrollAnchorElement = null;
let scrollAnchorFraction = 0;
let scrollAnchorOffset = 0;

const scrollAnchorSampleSpacing = 16;

// False for a container hit in the gap between blocks: it has element children
// and only whitespace text of its own.
function isScrollAnchorCandidate(element) {
	if (element.children.length === 0) {
		return true;
	}
	for (const node of element.childNodes) {
		if (node.nodeType === Node.TEXT_NODE && node.textContent.trim() !== "") {
			return true;
		}
	}
	return false;
}

function findScrollAnchorElement() {
	const x = window.innerWidth / 2;
	const maximumSampleDepth = window.innerHeight / 4;
	let firstHit = null;
	for (let y = 1; y <= maximumSampleDepth; y += scrollAnchorSampleSpacing) {
		const element = document.elementFromPoint(x, y);
		if (!element) {
			continue;
		}
		if (isScrollAnchorCandidate(element)) {
			return element;
		}
		if (!firstHit) {
			firstHit = element;
		}
	}
	return firstHit;
}

function recordScrollAnchor() {
	scrollAnchorElement = findScrollAnchorElement();
	if (!scrollAnchorElement) {
		return;
	}
	const rect = scrollAnchorElement.getBoundingClientRect();
	scrollAnchorFraction = rect.height > 0 ? Math.min(Math.max(-rect.top / rect.height, 0), 1) : 0;
	scrollAnchorOffset = -(rect.top + scrollAnchorFraction * rect.height);
}

// Scrolls back to the same place in the recorded element after a reflow.
function restoreScrollAnchor() {
	if (!scrollAnchorElement || !scrollAnchorElement.isConnected) {
		return;
	}
	const rect = scrollAnchorElement.getBoundingClientRect();
	window.scrollTo(0, window.scrollY + rect.top + scrollAnchorFraction * rect.height + scrollAnchorOffset);
}

function error() {
	document.body.innerHTML = "error";
}

// Takes into account absoluting of URLs.
function isLocalFootnote(target) {
	return (target.hash.startsWith("#fn") || target.hash.startsWith("#footnote")) && target.href.indexOf(document.baseURI) === 0;
}

function styleLocalFootnotes() {
	// Multimarkdown-style: <sup><a href="#fn…">. Substack-style: a bare
	// <a id="footnote-anchor-N" href="#footnote-N"> with no <sup> wrapper.
	for (elem of document.querySelectorAll("sup > a[href*='#fn'], sup > div > a[href*='#fn'], a[id^='footnote-anchor-']")) {
		if (isLocalFootnote(elem)) {
			elem.classList.add("footnote");
		}
	}
}

// convert <img alt="📰" src="[...]" class="wp-smiley"> to a text node containing 📰
// Tailwind size classes like w-[22px] and h-[22px] encode an SVG icon's intended size.
// The site stylesheet that implements them is stripped, so apply the sizes directly —
// otherwise an SVG with no width and height renders at full column width.
function sizeTailwindSVGs() {
	document.querySelectorAll("div.articleBody svg").forEach(svg => {
		const classAttribute = svg.getAttribute("class") || "";
		const width = classAttribute.match(/(?:^|\s)w-\[([\d.]+(?:px|em|rem))\]/);
		if (width) {
			svg.style.width = width[1];
		}
		const height = classAttribute.match(/(?:^|\s)h-\[([\d.]+(?:px|em|rem))\]/);
		if (height) {
			svg.style.height = height[1];
		}
	});
}

function removeWpSmiley() {
	for (const img of document.querySelectorAll("img.wp-smiley[alt]")) {
		 img.parentNode.replaceChild(document.createTextNode(img.alt), img);
	}
}

// <https://github.com/Ranchero-Software/NetNewsWire/issues/3501>
function removeInstapaperIgnoreElements() {
	document.querySelectorAll(".instapaper_ignore").forEach(element => element.remove());
}

function processPage() {
	// stripStyles must run first — wrapFrames sets aspect-ratio on fixed-size iframes, which stripStyles would remove.
	stripStyles();
	loadLazyIframes();
	wrapFrames();
	wrapTables();
	inlineVideos();
	sizeTailwindSVGs();
	constrainBodyRelativeIframes();
	wlLoadLazyImages();
	convertImgSrc();
	flattenPreElements();
	styleLocalFootnotes();
	removeWpSmiley()
	removeInstapaperIgnoreElements();
	wlHideRepeatedImages();
	postRenderProcessing();
}

document.addEventListener("DOMContentLoaded", function(event) {
	processPage();
})
