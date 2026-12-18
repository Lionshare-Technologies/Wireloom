function scrollDetection() {
	window.onscroll = function(event) {
		window.webkit.messageHandlers.windowDidScroll.postMessage(window.scrollY);
	}
}

function linkHover() {
	window.onmouseover = function(event) {
		var closestAnchor = event.target.closest('a')
		if (closestAnchor) {
			window.webkit.messageHandlers.mouseDidEnter.postMessage(closestAnchor.href);
		}
	}
	window.onmouseout = function(event) {
		var closestAnchor = event.target.closest('a')
		if (closestAnchor) {
			window.webkit.messageHandlers.mouseDidExit.postMessage(closestAnchor.href);
		}
	}
}

// The selection as an HTML fragment — links, bold, and so on included.
function selectedHTML() {
	var selection = window.getSelection();
	var container = document.createElement("div");
	for (var i = 0; i < selection.rangeCount; i++) {
		container.appendChild(selection.getRangeAt(i).cloneContents());
	}
	// Relative URLs would break outside this page.
	container.querySelectorAll("a[href]").forEach(function(anchor) {
		anchor.setAttribute("href", anchor.href);
	});
	// Images served from the timeline’s copy would break outside this page.
	container.querySelectorAll("img[data-nnw-src]").forEach(function(image) {
		image.setAttribute("src", image.getAttribute("data-nnw-src"));
		image.removeAttribute("data-nnw-src");
	});
	// A single-paragraph selection doesn't need its <p> wrapper.
	if (container.childNodes.length === 1 && container.firstChild.nodeName === "P") {
		return container.firstChild.innerHTML;
	}
	return container.innerHTML;
}

// Wireloom: a click on a gallery tile (wlBuildGalleries in main.js) shows that picture whole, across
// the gallery's width; a click on it again, or on another tile, puts it back. The style sheet does the
// showing. A picture inside a link opens the link, as any linked picture does.
function galleryClicks() {
	document.addEventListener("click", event => {
		if (!(event.target instanceof Element) || !event.target.matches(".wl-gallery-tile img") || event.target.closest("a[href]")) {
			return;
		}
		const tile = event.target.closest(".wl-gallery-tile");
		const wasOpen = tile.classList.contains("wl-gallery-open");
		tile.parentElement.querySelectorAll(".wl-gallery-open").forEach(openTile => openTile.classList.remove("wl-gallery-open"));
		if (!wasOpen) {
			tile.classList.add("wl-gallery-open");
			tile.scrollIntoView({block: "nearest"});
		}
	});
}

function postRenderProcessing() {
	scrollDetection();
	linkHover();
	galleryClicks();
}
