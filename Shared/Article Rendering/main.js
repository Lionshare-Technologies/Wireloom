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
	} else if (element instanceof HTMLImageElement) {
		wlShowRepeatOfFailedImage(element);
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
// A later copy this many times as wide as the first is kept in the first one's place.
const wlMuchLargerRatio = 1.5;

// The hidden repeats of each kept picture: {block, img}, block being what was hidden.
const wlRepeats = new WeakMap();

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

// Null for an address that can't be compared: none at all, a data: or blob: URL, or one with no path.
function wlImageIdentity(urlString, baseURI, unwrappingDepth = wlMaximumUnwrappingDepth) {
	if (typeof urlString !== "string" || urlString.trim() === "") {
		return null;
	}
	let url;
	try {
		url = new URL(urlString.trim(), baseURI || undefined);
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

	// A component can hold a whole percent-encoded address (…/fetch/w_1456/https%3A%2F%2Fexample.com%2Fphoto.jpg).
	const pathComponents = url.pathname.split("/").flatMap(component => {
		try {
			return decodeURIComponent(component).split("/");
		} catch (error) {
			// A stray %: compare the component as it is.
			return [component];
		}
	}).filter(component => component !== "");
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

// What a lazy-loading image has in src until a script of the site's swaps in the real address.
const wlPlaceholderFileNamePattern = /placeholder|blank|spacer|lazy|loading|1x1|pixel|transparent|gr[ae]y\.gif/i;
const wlMaximumPlaceholderDataURLLength = 4096;

// True for no src, about:blank, a small data: URL, or a file named like a placeholder.
function wlIsPlaceholderSource(source) {
	if (typeof source !== "string" || source.trim() === "") {
		return true;
	}
	if (/^\s*data:/i.test(source)) {
		return source.length <= wlMaximumPlaceholderDataURLLength;
	}
	if (!wlIsLoadableImageURL(source)) {
		return true;
	}
	return wlPlaceholderFileNamePattern.test(source.split(/[?#]/)[0].split("/").pop());
}

// Lazy-loading images keep the real address in a data attribute, with a placeholder or nothing
// in src, for a script of the site's that never runs here. An image with a real src keeps it:
// some sites put a full-size copy for a lightbox in data-src.
function wlLoadLazyImages() {
	document.querySelectorAll("img, picture > source").forEach(element => {
		if (element.closest("#wireloomCoverage") || element.hasAttribute("data-nnw-src") || element.hasAttribute("data-canonical-src")) {
			return;
		}
		const isImage = element.tagName === "IMG";
		if (isImage ? !wlIsPlaceholderSource(element.getAttribute("src")) : wlFirstSrcsetCandidate(element.getAttribute("srcset")) !== null) {
			return;
		}
		for (const name of wlLazySrcsetAttributes) {
			const srcset = element.getAttribute(name);
			if (wlFirstSrcsetCandidate(srcset)) {
				element.setAttribute("srcset", srcset);
				break;
			}
		}
		if (!isImage) {
			return;
		}
		for (const name of wlLazySourceAttributes) {
			const source = element.getAttribute(name);
			if (wlIsLoadableImageURL(source)) {
				element.setAttribute("src", source);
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

// For the walk down the article's text, which has already checked each ancestor.
function wlIsRendered(element) {
	return getComputedStyle(element).display !== "none";
}

// False when the image or anything around it is hidden: display: none, a closed <details>, content-visibility: hidden.
function wlIsVisible(img) {
	return typeof img.checkVisibility === "function" ? img.checkVisibility() : img.getClientRects().length > 0;
}

// True for an image the browser has given up on. One with no address at all isn't one.
function wlHasFailedToLoad(img) {
	return img.complete && img.naturalWidth === 0 && wlImageSource(img) !== null;
}

// The width in pixels an image is known to have: its width attribute, else the size in its file name (photo-1024x683.jpg). Null when unknown.
function wlKnownWidth(img) {
	const width = wlPixelDimension(img, "width");
	if (width !== null) {
		return width;
	}
	const match = /-(\d+)x\d+(?:\.[A-Za-z0-9]+)+(?:[?#]|$)/.exec(wlImageSource(img) || "");
	return match ? parseFloat(match[1]) : null;
}

// True when both widths are known and `img` is at least wlMuchLargerRatio times as wide as `other`.
function wlIsMuchLarger(img, other) {
	const width = wlKnownWidth(img);
	const otherWidth = wlKnownWidth(other);
	return width !== null && otherWidth !== null && otherWidth > 0 && width >= otherWidth * wlMuchLargerRatio;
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
	// A gallery tile shows no caption: it is the picture's title, and its description when it has none.
	if (kept.closest(".wl-gallery-tile")) {
		const text = wlNormalizedText(caption);
		if (!kept.getAttribute("title")) {
			kept.setAttribute("title", text);
		}
		if (!kept.getAttribute("alt")) {
			kept.setAttribute("alt", text);
		}
		caption.remove();
		return true;
	}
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

// The first copy of a picture is kept and the later ones are hidden. Two exceptions: a copy that
// can't be seen or has failed to load is neither kept nor hidden, and a later copy known to be
// much larger than the kept one (wlMuchLargerRatio) is kept in its place, so a thumbnail doesn't
// stand in for the photo.
function wlHideRepeatedImages() {
	const keptImages = new Map();
	for (const img of document.body.querySelectorAll("img")) {
		if (img.closest("#wireloomCoverage, ." + wlRepeatClass)) {
			continue;
		}
		if (wlImageKind(img) === "decoration" || !wlIsVisible(img) || wlHasFailedToLoad(img)) {
			continue;
		}
		const source = wlImageSource(img);
		const identity = source === null ? null : wlImageIdentity(source, document.baseURI);
		if (!identity) {
			continue;
		}
		const kept = keptImages.get(identity);
		if (!kept) {
			keptImages.set(identity, img);
			continue;
		}
		const repeats = wlRepeats.get(kept) || [];
		if (wlIsMuchLarger(img, kept)) {
			wlRepeats.delete(kept);
			repeats.push({block: wlHideRepeat(kept, img), img: kept});
			wlRepeats.set(img, repeats);
			keptImages.set(identity, img);
		} else {
			repeats.push({block: wlHideRepeat(img, kept), img: img});
			wlRepeats.set(kept, repeats);
		}
	}
	wlUpdateAttachedGalleries();
}

// The renderer puts an article's attached pictures in a gallery (attachedGalleryHTML in
// ArticleRenderer+Gallery.swift), with the classes for their number. When some of them are hidden
// as repeats, the hidden tiles go to the end and the gallery gets the classes for the number left.
function wlUpdateAttachedGalleries() {
	for (const gallery of document.querySelectorAll(".nnw-enclosures > .wl-gallery")) {
		const tiles = Array.from(gallery.children);
		const hiddenTiles = tiles.filter(tile => tile.classList.contains(wlRepeatClass));
		const className = wlGalleryClassName(tiles.length - hiddenTiles.length);
		if (hiddenTiles.length > 0) {
			gallery.append(...hiddenTiles);
		}
		if (gallery.className !== className) {
			gallery.className = className;
		}
	}
}

function wlShowRepeat(repeat) {
	repeat.block.classList.remove(wlRepeatClass);
	repeat.img.removeAttribute("loading");
	wlUpdateAttachedGalleries();
}

// A kept picture that turns out to be decoration, such as a small ornament between sections, gets its repeats back.
function wlShowRepeatsOfDecoration(img) {
	const repeats = wlRepeats.get(img);
	if (!repeats || wlImageKind(img) !== "decoration") {
		return;
	}
	wlRepeats.delete(img);
	repeats.forEach(wlShowRepeat);
}

// When the kept picture can't be loaded, its first repeat is shown in its place.
function wlShowRepeatOfFailedImage(img) {
	const repeats = wlRepeats.get(img);
	if (!repeats || repeats.length === 0) {
		return;
	}
	wlRepeats.delete(img);
	wlShowRepeat(repeats[0]);
	wlRepeats.set(repeats[0].img, repeats.slice(1));
}

// Wireloom: photo galleries.
//
// Some articles are mostly pictures: a dozen large photos and a sentence or two. Stacked at
// full width they fill screen after screen. Pictures that come in a run, or that make up the
// article, are shown as a grid of tiles instead (ArticleRenderer+Gallery.swift has the CSS).
// Only the article's text is looked at: not the article image above it, the enclosures, or the
// Coverage section. An article with a picture every few paragraphs is left as it is.
// (The article's attached pictures, two or more, arrive in a gallery the renderer made, with the
// same markup: attachedGalleryHTML in ArticleRenderer+Gallery.swift. Nothing here rebuilds it.)
//
// A run: wlGalleryMinimumRunLength or more pictures in a row, with at most
// wlGalleryMaximumWordsBetweenImages words between one and the next, and no video, frame, audio
// player, table or code block between them. Each run becomes a gallery where its first picture was.
//
// A picture article: wlGalleryMinimumImagesInArticle or more pictures, and fewer than
// wlGalleryMaximumWordsPerImage words of text for each. All its pictures go into one gallery
// where the first picture was, and the text stays in its order around it.
//
// Captions aren't counted as text. Decoration (see wlMinimumContentImageSize) is never part of a
// gallery, and neither is anything in a table. An image with no size attributes that hasn't loaded
// counts only with other evidence that it is a picture (wlIsLikelyPicture); nothing waits for it to
// load, so nothing moves after the page is shown.
//
// Pictures whose captions carry the story stay as they are: no gallery when at least half of the
// group's pictures have a caption and those captions average more than
// wlGalleryMaximumAverageCaptionWords words, credits not counted.
const wlGalleryMinimumRunLength = 3;
const wlGalleryMaximumWordsBetweenImages = 25;
const wlGalleryMinimumImagesInArticle = 4;
const wlGalleryMaximumWordsPerImage = 12;
// A gallery of this many pictures or more, when the number is odd, shows its first one at twice
// the width and height. With an even number every tile is the same size, which leaves no
// half-filled row in two columns.
const wlGalleryMinimumImagesForLeadTile = 5;
const wlGalleryMaximumAverageCaptionWords = 8;
// File extensions photographs have. Badges, buttons and diagrams are mostly PNG, GIF or SVG.
const wlPhotoExtensions = new Set(["jpg", "jpeg", "jpe", "jfif", "webp", "avif", "heic", "heif"]);
const wlNotAPictureHintPattern = /badge|button|btn|logo|icon|sprite|banner|avatar|emoji|share|social|app-?store|google-?play|download|subscribe|donate|pixel|spacer/i;
// A credit at the end of a caption: "Photo: A. Alder", "Image courtesy of …", "© Agency", "(AP Photo/A. Alder)".
const wlCaptionCreditPattern = /(?:\b(?:photo(?:graph)?s?|images?|pictures?|credits?|illustrations?|graphics?)\s*(?:by\b|:|credit\b:?|courtesy\b|\/)|\bcourtesy of\b|©)[\s\S]{0,60}$|\([^()]{0,60}\)\s*$/i;

const wlGalleryBreakTags = new Set(["IFRAME", "VIDEO", "AUDIO", "TABLE", "PRE", "OBJECT", "EMBED"]);
const wlGallerySkippedTags = new Set(["SCRIPT", "STYLE", "TEMPLATE", "SOURCE", "SVG", "MATH"]);
// Removed, as a picture's wrappers are, when moving its pictures to a gallery leaves it empty.
const wlGalleryEmptiedTags = new Set(["BLOCKQUOTE", "UL", "OL", "LI", "SECTION", "ASIDE"]);
const wlCJKCharacterPattern = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/g;

// Words that have a letter or a digit. Chinese, Japanese and Korean text has no spaces: two characters count as a word.
function wlWordCount(text) {
	const cjkCharacters = text.match(wlCJKCharacterPattern);
	const words = text.replace(wlCJKCharacterPattern, " ").split(/\s+/).filter(word => /[\p{L}\p{N}]/u.test(word));
	return words.length + (cjkCharacters ? Math.ceil(cjkCharacters.length / 2) : 0);
}

// True when there's reason to take an image for a picture and not a badge or a button: a size of
// wlMinimumContentImageSize or more (attributes, or natural size once loaded); or, with no size
// known, a <figure> or a caption around it, or a photograph's file extension with nothing in its
// address, class or description that says otherwise.
function wlIsLikelyPicture(img, container) {
	const kind = wlImageKind(img);
	if (kind !== "unknown") {
		return kind === "content";
	}
	const figure = img.closest("figure");
	if ((figure && container.contains(figure)) || wlCaption(wlImageBlock(img, container))) {
		return true;
	}
	const source = wlImageSource(img) || "";
	const fileName = source.split(/[?#]/)[0].split("/").pop();
	const link = img.closest("a[href]");
	const hints = [source, img.getAttribute("class"), img.getAttribute("alt"), link ? link.getAttribute("class") : ""].join(" ");
	return wlPhotoExtensions.has(wlFileExtension(fileName)) && !wlNotAPictureHintPattern.test(hints);
}

// A caption's words, without its credit.
function wlCaptionWordCount(caption) {
	const copy = caption.cloneNode(true);
	copy.querySelectorAll("cite, small, [class*='credit'], [class*='byline']").forEach(element => element.remove());
	return wlWordCount(copy.textContent.replace(/\s+/g, " ").trim().replace(wlCaptionCreditPattern, ""));
}

// True when the pictures' captions say too much to be put out of sight.
function wlHasSubstantialCaptions(images, container) {
	const wordCounts = images.map(img => wlCaption(wlImageBlock(img, container))).map(caption => caption ? wlCaptionWordCount(caption) : 0).filter(count => count > 0);
	if (wordCounts.length * 2 < images.length) {
		return false;
	}
	return wordCounts.reduce((sum, count) => sum + count, 0) / wordCounts.length > wlGalleryMaximumAverageCaptionWords;
}

// The text under `root`, part of the article's text in `container`, in reading order: pictures
// ({img}), counts of words ({words}) and things a run can't continue across ({isBreak}).
function wlGalleryItems(root, container) {
	const items = [];
	const visit = parent => {
		for (const node of parent.childNodes) {
			if (node.nodeType === Node.TEXT_NODE) {
				const words = wlWordCount(node.textContent);
				if (words > 0) {
					items.push({words: words});
				}
				continue;
			}
			if (node.nodeType !== Node.ELEMENT_NODE) {
				continue;
			}
			const tagName = node.tagName.toUpperCase();
			if (wlGallerySkippedTags.has(tagName) || node.classList.contains(wlRepeatClass) || node.classList.contains("wl-gallery") || node.id === "wireloomCoverage" || node.classList.contains("nnw-enclosures")) {
				continue;
			}
			if (tagName === "NOSCRIPT" && node.children.length === 0) {
				continue;
			}
			if (!wlIsRendered(node) || (tagName === "DETAILS" && !node.open)) {
				continue;
			}
			if (tagName === "IMG") {
				if (wlImageSource(node) && !wlHasFailedToLoad(node) && wlIsLikelyPicture(node, container)) {
					items.push({img: node});
				}
			} else if (wlGalleryBreakTags.has(tagName)) {
				items.push({isBreak: true});
			} else if (!wlIsCaption(node)) {
				visit(node);
			}
		}
	};
	visit(root);
	return items;
}

// The groups of pictures to show as galleries: every picture for a picture article, else each run.
// None for pictures with substantial captions.
function wlGalleryGroups(items, container) {
	const images = items.filter(item => item.img).map(item => item.img);
	const words = items.reduce((sum, item) => sum + (item.words || 0), 0);
	if (images.length >= wlGalleryMinimumImagesInArticle && words < wlGalleryMaximumWordsPerImage * images.length && !wlHasSubstantialCaptions(images, container)) {
		return [images];
	}

	const groups = [];
	let run = [];
	let wordsSinceImage = 0;
	const endRun = () => {
		if (run.length >= wlGalleryMinimumRunLength && !wlHasSubstantialCaptions(run, container)) {
			groups.push(run);
		}
		run = [];
	};
	for (const item of items) {
		if (item.img) {
			if (wordsSinceImage > wlGalleryMaximumWordsBetweenImages) {
				endRun();
			}
			run.push(item.img);
			wordsSinceImage = 0;
		} else {
			wordsSinceImage += item.isBreak ? Infinity : item.words;
		}
	}
	endRun();
	return groups;
}

// Removes the wrappers a moved picture leaves empty, from the inside out.
function wlRemoveEmptyWrappers(element, container) {
	while (element && element !== container && container.contains(element) && (wlImageWrapperTags.has(element.tagName) || wlGalleryEmptiedTags.has(element.tagName))) {
		for (const node of element.childNodes) {
			if (!wlIsImageFurniture(node) || (node.nodeType === Node.ELEMENT_NODE && wlIsCaption(node))) {
				return;
			}
		}
		const parent = element.parentElement;
		element.remove();
		element = parent;
	}
}

// The gallery's classes for this many pictures. The renderer has the same rule
// (galleryClassName in ArticleRenderer+Gallery.swift): change both together.
function wlGalleryClassName(count) {
	let className = "wl-gallery";
	if (count === 1) {
		className += " wl-gallery-single";
	} else if (count === 2) {
		className += " wl-gallery-columns-2";
	} else if (count === 3) {
		className += " wl-gallery-columns-3";
	} else if (count === 4 || count === 5 || count === 8) {
		className += " wl-gallery-max-4";
	} else if (count === 7 || count === 10) {
		className += " wl-gallery-max-5";
	}
	if (count >= wlGalleryMinimumImagesForLeadTile && count % 2 === 1) {
		className += " wl-gallery-lead";
	}
	return className;
}

// What goes into a tile: the image, with its <picture>, and with the link it is alone in.
function wlTileContent(img, block) {
	let content = img;
	if (content.parentElement.tagName === "PICTURE") {
		content = content.parentElement;
	}
	const link = content.parentElement;
	if (link.tagName === "A" && link.hasAttribute("href") && block.contains(link)) {
		content = link;
	}
	return content;
}

// Moves the pictures into a grid where the first one was. A tile holds the <img>, with its
// <picture> and the link it is alone in, so a tap does what it does for any picture in an
// article. The wrapper each picture was alone in goes; its caption becomes the picture's title
// and, when it has none, its description for VoiceOver.
function wlBuildGallery(images, container) {
	const gallery = document.createElement("div");
	gallery.className = wlGalleryClassName(images.length);
	// The grid goes where the first picture's block was, or before the list (or quote, or section)
	// around it when that holds nothing but this gallery's pictures: a grid inside a list item would keep its bullet.
	let anchor = wlImageBlock(images[0], container);
	const firstContent = wlTileContent(images[0], anchor);
	if (firstContent.contains(anchor)) {
		anchor = firstContent;
	}
	while (anchor.parentElement !== container && container.contains(anchor.parentElement) && wlGalleryEmptiedTags.has(anchor.parentElement.tagName) && wlGalleryItems(anchor.parentElement, container).every(item => item.img && images.includes(item.img))) {
		anchor = anchor.parentElement;
	}
	anchor.parentNode.insertBefore(gallery, anchor);

	for (const img of images) {
		const block = wlImageBlock(img, container);
		const caption = wlCaption(block);
		const captionText = caption ? wlNormalizedText(caption) : "";
		const formerParent = block.parentElement;

		const content = wlTileContent(img, block);
		const formerContentParent = content.parentElement;

		const tile = document.createElement("span");
		tile.className = "wl-gallery-tile";
		tile.appendChild(content);
		gallery.appendChild(tile);

		if (captionText !== "") {
			if (!img.getAttribute("title")) {
				img.setAttribute("title", captionText);
			}
			if (!img.getAttribute("alt")) {
				img.setAttribute("alt", captionText);
			}
		}
		// `content` holds `block` when a <picture> has more in it than its sources and its image.
		if (block !== content && !content.contains(block) && !block.contains(gallery)) {
			block.remove();
		}
		wlRemoveEmptyWrappers(formerParent, container);
		wlRemoveEmptyWrappers(formerContentParent, container);
		wlMarkSmallGalleryImage(img);
	}
}

// A picture smaller than a tile isn't stretched to fill it.
function wlMarkSmallGalleryImage(img) {
	const tile = img.closest(".wl-gallery-tile");
	if (tile && img.complete && img.naturalWidth > 0 && img.naturalWidth < wlMinimumContentImageSize && img.naturalHeight < wlMinimumContentImageSize) {
		tile.classList.add("wl-gallery-small");
	}
}

// A tile whose picture hasn't arrived yet shows the activity indicator, and one whose picture failed, or
// hasn't arrived within wlGalleryLoadingTimeout of the tile first being on screen, shows the failure symbol
// (ArticleRenderer+Gallery.swift). Either way the tile can't be tapped to open its picture. A picture already
// on the device is complete by now and shows neither. A picture that arrives after the timeout is shown.
const wlGalleryLoadingClass = "wl-gallery-loading";
const wlGalleryFailedClass = "wl-gallery-failed";
const wlGalleryLoadingTimeout = 15000;
const wlGalleryTimedOutTiles = new WeakSet();
let wlGalleryTimeoutObserver = null;

function wlMarkLoadingGalleryTiles() {
	for (const img of document.querySelectorAll(".wl-gallery-tile img:not(.activityIndicator)")) {
		wlUpdateGalleryTileLoading(img);
	}
}

// A picture that fails and falls back to its original URL (the error listener at the top) is loading again,
// so it isn't complete, and its tile keeps the indicator.
function wlUpdateGalleryTileLoading(img) {
	const tile = img.closest(".wl-gallery-tile");
	if (!tile) {
		return;
	}
	if (img.complete) {
		tile.classList.remove(wlGalleryLoadingClass);
		tile.classList.toggle(wlGalleryFailedClass, wlHasFailedToLoad(img));
		wlGalleryTimeoutObserver?.unobserve(tile);
	} else if (!wlGalleryTimedOutTiles.has(tile)) {
		tile.classList.add(wlGalleryLoadingClass);
		tile.classList.remove(wlGalleryFailedClass);
		wlWatchGalleryTileTimeout(tile);
	}
}

// The timeout starts when the tile is first on screen, so a gallery further down isn't timed out before it's seen.
function wlWatchGalleryTileTimeout(tile) {
	if (typeof IntersectionObserver !== "function") {
		return;
	}
	if (!wlGalleryTimeoutObserver) {
		wlGalleryTimeoutObserver = new IntersectionObserver(entries => {
			for (const entry of entries) {
				if (!entry.isIntersecting) {
					continue;
				}
				const tile = entry.target;
				wlGalleryTimeoutObserver.unobserve(tile);
				setTimeout(() => {
					if (tile.classList.contains(wlGalleryLoadingClass)) {
						wlGalleryTimedOutTiles.add(tile);
						tile.classList.remove(wlGalleryLoadingClass);
						tile.classList.add(wlGalleryFailedClass);
					}
				}, wlGalleryLoadingTimeout);
			}
		});
	}
	wlGalleryTimeoutObserver.observe(tile);
}

function wlBuildGalleries() {
	const container = document.querySelector(wlArticleBodySelector);
	if (!container) {
		return;
	}
	for (const images of wlGalleryGroups(wlGalleryItems(container, container), container)) {
		wlBuildGallery(images, container);
	}
}

document.addEventListener("load", event => {
	if (event.target instanceof HTMLImageElement) {
		wlShowRepeatsOfDecoration(event.target);
		wlMarkSmallGalleryImage(event.target);
		wlUpdateGalleryTileLoading(event.target);
	}
}, true);

document.addEventListener("error", event => {
	if (event.target instanceof HTMLImageElement) {
		wlUpdateGalleryTileLoading(event.target);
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

// Wireloom: markup nobody foresaw must not stop the rest of the page's processing.
function wlRunSafely(step) {
	try {
		step();
	} catch (error) {
		console.error(error);
	}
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
	wlRunSafely(wlLoadLazyImages);
	convertImgSrc();
	flattenPreElements();
	styleLocalFootnotes();
	removeWpSmiley()
	removeInstapaperIgnoreElements();
	wlRunSafely(wlHideRepeatedImages);
	wlRunSafely(wlBuildGalleries);
	wlRunSafely(wlMarkLoadingGalleryTiles);
	postRenderProcessing();
}

document.addEventListener("DOMContentLoaded", function(event) {
	processPage();
})
