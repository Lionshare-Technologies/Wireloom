# Themes

## `.nnwtheme` Structure

An `.nnwtheme` comprises of these files:
- `Info.plist`
- `template.html`
- `template7.3.html` (optional)
- `stylesheet.css`

### Info.plist
The `Info.plist` requires the following keys/types:

|Key|Type|Notes|
|---|---|---|
|`ThemeIdentifier`|`String`|Unique identifier for the theme, e.g. using reverse domain name.|
|`Name`|`String`|Theme name|
|`CreatorHomePage`|`String`||
|`CreatorName`|`String`||
|`Version`|`Integer`||

This key is optional:

|Key|Type|Notes|
|---|---|---|
|`grayscaleIcon`|`Boolean`|When `true`, the feed icon or author avatar in the article view is grayscale.|

These keys are optional too. They fill in the theme's Get Info window in the Finder, and NetNewsWire ignores them:

|Key|Type|Notes|
|---|---|---|
|`CFBundleShortVersionString`|`String`|The version, e.g. `1.2`.|
|`NSHumanReadableCopyright`|`String`|The copyright, e.g. `Copyright © 2026 Your Name`.|

### template.html
This provides a starting point for editing the structure of the page. Theme variables are documented in the header.

The page loads with the article's link as its base URL, else the feed's home page, else the feed's URL. Relative URLs resolve against that site, so a theme can't load its own `.js`, image, or font files. Put scripts inline in the template; they run only when the Article JavaScript setting is on, which is the default. Articles synced through the Google Reader API have no link of their own, so a script shouldn't assume `document.baseURI` is the article's URL.

### template7.3.html
NetNewsWire 7.3 and later use this file instead of `template.html` when a theme includes it, and older versions ignore it. Put `[[primary_media]]` and `[[enclosures]]` here, since older versions would show them as literal text. [Verdana Revival](../Themes/Verdana%20Revival.nnwtheme/template7.3.html) is an example.

### stylesheet.css
This provides a starting point for editing the style of the page.

## Article Media

NetNewsWire 7.3 shows audio, video, and images from an article's enclosures, Media RSS, and similar elements with two tags:

|Tag|Contents|
|---|---|
|`[[primary_media]]`|The article's main media, usually placed above the body: a video, else audio with the article's image, else the article's image. Empty when there's nothing to show.|
|`[[enclosures]]`|The article's other audio, video, and images.|

The rules:
- The article's image is its own image, else its first image enclosure, else its thumbnail.
- Media already in the body is left out of both tags, including a resized copy of an image.
- A post with no title and a body under 2,048 characters, such as a Mastodon post, keeps its images in `[[enclosures]]`.
- A template with `[[enclosures]]` but no `[[primary_media]]` gets the article's own image in the enclosures. The thumbnail isn't shown.
- A template with no `[[enclosures]]` gets the enclosures after the body, and the body is wrapped in a `<div>`, which can break selectors such as `.articleBody > p`.
- NetNewsWire looks for each tag's literal text anywhere in the template, so don't write a tag in a comment.

The markup has no inline styles. `core.css` sets default margins, and themes can style these classes:

```html
<div class="nnw-primary-media">
  <div class="nnw-primary-image">
    <img src="…" alt="…" width="…" height="…">
    <div class="nnw-primary-image-caption">…</div>
  </div>
  <div class="nnw-enclosure nnw-enclosure-audio">…</div>
</div>

<div class="nnw-enclosures">
  <div class="nnw-enclosure nnw-enclosure-image"><img src="…" alt=""></div>
  <div class="nnw-enclosure nnw-enclosure-audio">
    <audio controls preload="none" src="…"></audio>
    <div class="nnw-enclosure-caption">…</div>
  </div>
  <div class="nnw-enclosure nnw-enclosure-video"><video controls src="…"></video></div>
</div>
```

A video in `[[primary_media]]` uses the same `nnw-enclosure-video` block, and a YouTube video is an `<iframe>` in that block. An image has `width` and `height` only when the feed gives both. A caption appears only when there's text for it, and `nnw-primary-image-caption` only when the image's title differs from the article's. Wireloom: an `nnw-enclosure-image` block is what a single attached picture gets. Two or more are one photo gallery inside `nnw-enclosures` (see below).

## Repeated Pictures and Photo Galleries (Wireloom)

Two things happen to an article's pictures on every theme, on iPhone, iPad and the Mac. In the page they are done by `main.js` in `processPage()`, which runs at `DOMContentLoaded`, before the pictures have loaded; the gallery of an article's attached pictures is made by the renderer, so it is in the page from the start. A theme needs to do nothing for either.

**A picture is shown once.** `ArticleRenderer.imageIdentity` (and its twin in `main.js`, `wlImageIdentity`) says when two addresses are the same picture: the folder and file name match, ignoring the host, the query (`?w=1024`), WordPress size and edit suffixes (`-1024x683`, `-scaled`, `-e1699999999999`), an optimizer's second extension (`.jpg.webp`), and a resizing service that wraps the address (`/_next/image?url=…`). Different file names in one folder are always different pictures. The renderer leaves out an article image or enclosure that repeats a picture in the body or an earlier attachment. In the page, the first visible copy is kept (article image, then body, then enclosures; a later copy known to be at least 1.5 times as wide takes its place) and the other copies get the class `wl-repeat`, which `core.css` hides, along with the `<figure>`, `<p>`, `<a>` or `<div>` each was alone in. A repeat's caption goes with it when it matches the kept picture's caption, moves to the kept picture when that has none, and otherwise stays. Lazy-loading images whose `src` is missing or a placeholder are filled from `data-lazy-src`, `data-src` or `data-original` first. Small images (under 120 px by their attributes, or once loaded), emoji, icons and avatars may repeat, and nothing in the Coverage section is looked at.

**Picture-heavy articles get a gallery.** In the body, three or more pictures in a row with at most 25 words between neighbours (captions not counted, and no video, frame, audio, table or code block between them) become one grid. An article with four or more pictures and fewer than 12 words of text per picture gets all its pictures in one grid where the first one was, with the text in order around it. An image of unknown size counts only with other evidence that it is a picture (a `<figure>`, a caption, or a photo file extension with no badge, button or logo hint), and a group whose captions carry the story (at least half captioned, averaging more than 8 words without credits) is left as it is. The thresholds are the `wlGallery…` constants in `main.js`. The markup:

```html
<div class="wl-gallery wl-gallery-lead">
  <span class="wl-gallery-tile"><img src="…" alt="…" title="…"></span>
  <span class="wl-gallery-tile"><a href="…"><img src="…"></a></span>
</div>
```

The CSS is in `ArticleRenderer+Gallery.swift` and is added after the theme's style sheet. Every rule outranks theme rules and is `!important` where it matters, so a theme can't restyle the grid. Tiles are 4:3 with the picture cropped to fill; a caption becomes the picture's `title` (shown by the image viewer on iOS) and its `alt` when it has none. `wl-gallery-lead` (an odd number of pictures, five or more) makes the first tile twice the size. A tap on a tile does what a tap on any article picture does on iOS: the image viewer, or the link for a linked picture. On the Mac a click shows that picture whole across the grid (`wl-gallery-open`), and a second click puts it back.

**Attached pictures get a gallery too.** Some feeds (the New York Post's, for one) put no picture in the text: the text is a sentence, and the pictures are an image enclosure and several `media:content` images. In a template with `[[primary_media]]` (the default theme) the first is the article image there; in the other bundled themes it is the first tile, as before. When two or more pictures are left for `[[enclosures]]`, after the article image, pictures already in the body and repeats are taken out, `ArticleRenderer.enclosuresHTML` writes them as one gallery where the first of them was, with the markup above and the same CSS and taps:

```html
<div class="nnw-enclosures">
  <div class="wl-gallery wl-gallery-max-4">
    <span class="wl-gallery-tile"><img src="…" alt="…" title="…"></span>
    <span class="wl-gallery-tile"><img src="…" alt=""></span>
    …
  </div>
  <div class="nnw-enclosure nnw-enclosure-audio">…</div>
</div>
```

Audio and video players keep their blocks and their places around the gallery, and one picture alone keeps its `nnw-enclosure-image` block. A picture's title from the feed is not shown in the grid: it is the tile's `title` and `alt`. Long titles don't stop this gallery, as long captions stop one in the body. The gallery is not inside an `nnw-enclosure`, so the iPad's 40% height cap on enclosure pictures doesn't reach its tiles, and `main.js` doesn't rebuild it: it only hides a tile that repeats a picture it finds earlier in the page, and gives the gallery the classes for the number left.

The classes for a number of pictures are one rule, written in `ArticleRenderer.galleryClassName(pictureCount:)` and in `wlGalleryClassName` in `main.js`, which must stay the same: `wl-gallery-columns-2` and `wl-gallery-columns-3` for two and three (one full row), `wl-gallery-max-4` for 4, 5 and 8, `wl-gallery-max-5` for 7 and 10, `wl-gallery-lead` for an odd number of five or more, and `wl-gallery-single` for a gallery left with one picture.

## Add Themes Directly to NetNewsWire with URL Scheme
On iOS and macOS, themes can be opened directly in NetNewsWire using the below URL scheme:

`netnewswire://theme/add?url={url}`

When using this URL scheme the theme being shared must be zipped.

Parameters:
- `url`: (mandatory, URL-encoded): The theme's location.
