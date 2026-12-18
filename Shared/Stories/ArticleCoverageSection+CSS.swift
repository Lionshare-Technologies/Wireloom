//
//  ArticleCoverageSection+CSS.swift
//  Wireloom
//
//  The Coverage section's CSS. It is added after the article theme's style
//  sheet, and it is written so no theme can break it:
//
//  - Every rule starts with the section's ID, which outranks a theme's
//    element and class rules, and the section resets what themes commonly
//    set on the elements it uses.
//  - Colours are written out here. The lean colours are `LeanScalePosition`'s
//    light and dark values as plain rules, not variables a theme could drop.
//    Greys are mixed from the theme's own text colour, so they suit any
//    background. The tinted button takes the theme's link colour.
//  - Nothing that needs a fixed height is a `div` or an `img` left to the
//    theme: the bundled themes force `height: auto !important` on those,
//    which is what hid the old coverage bar.
//
//  A line across the article's column sits above the section's title, so the
//  section reads as the app's, not part of the article.
//
//  Sizes are in `em`, so the section follows the article text size, with
//  pixel floors and ceilings where a part must stay readable or must fit.
//  The wide layout (name chips in the plot, rows in three columns) starts
//  when the section itself is 33em wide. On the Mac and on iPhone the article
//  column is at most the theme's line length (36em in the default theme); on
//  iPad the article fills the window (ArticleRenderer+FullWidth.swift), so
//  the section is in its wide layout at up to about 1340 px: the plot and the
//  three columns of rows span the width, and the filter keeps its 26em.
//

import Foundation

extension ArticleCoverageSection {

	/// The section's CSS, including the lean colours for light and dark mode.
	static let css: String = {
		var lightRules = [String]()
		var darkRules = [String]()
		var columnRules = [String]()
		for position in LeanScalePosition.allCases {
			lightRules.append("#\(elementID) .wl-pos-\(position.cssName) { color: \(position.lightHex); }")
			darkRules.append("#\(elementID) .wl-pos-\(position.cssName) { color: \(position.darkHex); }")
			columnRules.append("#\(elementID) .wl-col-\(position.cssName) { grid-column: \(position.index + 1); }")
		}

		var filterRules = [String]()
		for side in CoverageSide.allCases {
			filterRules.append("#\(elementID)[\(filterAttribute)=\"\(side.rawValue)\"] .wl-group:not(.wl-group-\(side.rawValue)) { display: none; }")
		}

		var rules = [String]()
		rules.append(expanding(baseCSS))
		rules.append(expanding(plotCSS))
		rules.append(contentsOf: columnRules)
		rules.append(contentsOf: lightRules)
		rules.append("@media (prefers-color-scheme: dark) { \(darkRules.joined(separator: " ")) }")
		rules.append(expanding(listCSS))
		rules.append(contentsOf: filterRules)
		rules.append(expanding(wideCSS))
		return "\n" + rules.joined(separator: "\n") + "\n"
	}()

	/// The theme's text colour at a strength, over whatever is behind it.
	private static func textColor(_ percent: Int) -> String {
		"color-mix(in srgb, currentColor \(percent)%, transparent)"
	}

	/// Replaces the placeholders the CSS below is written with: `#coverage` for the section's
	/// ID, and `$secondary`, `$tertiary`, `$separator`, `$fill` and `$raised` for the greys.
	private static func expanding(_ css: String) -> String {
		var expanded = css.replacingOccurrences(of: "#coverage", with: "#\(elementID)")
		let colors = ["$secondary": textColor(62), "$tertiary": textColor(34), "$separator": textColor(16), "$fill": textColor(6), "$raised": textColor(12)]
		for (placeholder, color) in colors {
			expanded = expanded.replacingOccurrences(of: placeholder, with: color)
		}
		return expanded
	}

	// MARK: - Base, title, gap header, buttons

	private static let baseCSS = """
	#coverage { clear: both; container-type: inline-size; container-name: wl-coverage; margin: 2.5em 0 1em 0; padding: 1.5em 0 0 0; border-top: 1px solid $tertiary; font-family: -apple-system, system-ui, "Helvetica Neue", sans-serif; font-size: var(--article-text-size, 1em); font-style: normal; font-weight: 400; line-height: 1.3; letter-spacing: normal; text-align: start; text-transform: none; word-break: normal; overflow-wrap: break-word; -webkit-hyphens: manual; hyphens: manual; }
	#coverage div, #coverage p, #coverage ul, #coverage li, #coverage h2, #coverage h3, #coverage h4, #coverage span, #coverage i, #coverage small, #coverage a, #coverage button, #coverage details, #coverage summary { box-sizing: border-box; margin: 0; padding: 0; border: 0; max-width: none; float: none; font: inherit; letter-spacing: inherit; text-transform: inherit; text-indent: 0; text-decoration: none; text-shadow: none; background: none; list-style: none; }
	#coverage div, #coverage p, #coverage ul, #coverage li, #coverage h2, #coverage h3, #coverage h4, #coverage span, #coverage i, #coverage small, #coverage button, #coverage details, #coverage summary, #coverage svg, #coverage svg * { color: inherit; }
	#coverage a:hover { text-decoration: none; }
	#coverage .wl-top { display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 0 0.6em; margin-bottom: 0.7em; }
	#coverage .wl-title { font-size: 1.4em; line-height: 1.17; font-weight: 700; letter-spacing: -0.015em; }
	#coverage .wl-count { flex: none; font-size: max(12px, 0.88em); color: $secondary; font-variant-numeric: tabular-nums; }
	#coverage .wl-gapline { margin-bottom: 0.85em; }
	#coverage .wl-gap-head { display: flex; align-items: center; flex-wrap: wrap; gap: 0.3em 0.5em; margin-bottom: 0.25em; }
	#coverage .wl-gap-title { font-size: 1em; line-height: 1.3; font-weight: 600; }
	#coverage .wl-gap-capsule { font-size: max(11px, 0.7em); line-height: 1.5; font-weight: 600; padding: 0 0.75em; border-radius: 999px; box-shadow: inset 0 0 0 1px; color: $secondary; white-space: nowrap; }
	#coverage .wl-gap-sentence { font-size: max(12px, 0.88em); line-height: 1.33; color: $secondary; }
	#coverage .wl-buttons { display: flex; flex-wrap: wrap; gap: 0.5em; }
	#coverage a.wl-button { position: relative; display: inline-flex; align-items: center; gap: 0.35em; min-height: max(36px, 2.5em); padding: 0.3em 0.9em; border-radius: 1.3em; background-color: color-mix(in srgb, currentColor 14%, transparent); font-size: max(12px, 0.85em); line-height: 1.2; font-weight: 600; white-space: nowrap; -webkit-tap-highlight-color: transparent; }
	#coverage a.wl-button::after { content: ""; position: absolute; inset: -5px 0; }
	#coverage a.wl-button-plain, #coverage a.wl-button-plain * { color: inherit; }
	#coverage a.wl-button-plain { background-color: $raised; }
	#coverage a.wl-button:active { opacity: 0.6; }
	#coverage .wl-glyph { flex: none; width: 1.25em; height: 1.25em; }
	"""

	// MARK: - Plot

	private static let plotCSS = """
	#coverage .wl-plot { border-radius: 1.3em; background-color: $fill; padding: 0.95em 0.8em 0.8em 0.8em; margin-bottom: 0.85em; }
	#coverage .wl-cols { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); align-items: end; min-height: 4.4em; }
	#coverage .wl-col { grid-row: 1; display: flex; flex-direction: column-reverse; align-items: center; gap: 5px; min-width: 0; padding: 8px 0; }
	#coverage .wl-zone { grid-row: 1; align-self: stretch; display: block; margin: 0 3px; border: 1.5px dashed $tertiary; border-bottom: none; border-radius: 0.8em 0.8em 0 0; }
	#coverage .wl-zone-left { grid-column: 1 / 3; }
	#coverage .wl-zone-center { grid-column: 3 / 4; }
	#coverage .wl-zone-right { grid-column: 4 / 6; }
	#coverage .wl-tile { display: block; flex: none; }
	#coverage .wl-tile-name { display: none; }
	#coverage .wl-ic { position: relative; display: flex; flex: none; align-items: center; justify-content: center; width: 1em; height: 1em; border-radius: 26%; background-color: $raised; overflow: hidden; line-height: 1; }
	#coverage .wl-col .wl-ic, #coverage .wl-tile-more { font-size: min(1.75em, 44px); }
	#coverage .wl-letter { font-size: 0.46em; line-height: 1; font-weight: 700; color: $secondary; }
	#coverage img.wl-icon { position: absolute; inset: 0; display: block; width: 100%; height: 100% !important; max-width: none; margin: 0; padding: 0; border: 0; border-radius: 0; box-shadow: none; background: none; filter: none; object-fit: cover; opacity: 0; }
	#coverage .wl-has-icon { background-color: transparent; }
	#coverage .wl-has-icon .wl-letter { visibility: hidden; }
	#coverage .wl-has-icon img.wl-icon { opacity: 1; }
	#coverage .wl-ring .wl-ic { background-color: transparent; border-radius: 50%; box-shadow: inset 0 0 0 1.5px $tertiary; }
	#coverage .wl-ring .wl-letter { color: $tertiary; }
	#coverage .wl-tile-more { display: flex; align-items: center; justify-content: center; width: 1em; height: 1em; line-height: 1; }
	#coverage .wl-more-text { font-size: 0.4em; font-weight: 600; color: $secondary; font-variant-numeric: tabular-nums; white-space: nowrap; }
	#coverage .wl-track { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 3px; }
	#coverage .wl-seg { display: block; height: 8px; border-radius: 4px; background-color: currentColor; }
	#coverage .wl-off { opacity: 0.28; }
	#coverage .wl-labels { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 3px; margin-top: 6px; font-size: clamp(11px, 0.65em, 15px); line-height: 1.25; text-align: center; }
	#coverage .wl-labels span { display: block; color: $secondary; overflow-wrap: normal; }
	#coverage .wl-sides { display: grid; grid-template-columns: 2fr 1fr 2fr; gap: 3px; margin-top: 0.7em; }
	#coverage .wl-side { display: block; min-width: 0; margin: 0 4px; padding-top: 0.45em; border-top: 1.5px solid $tertiary; text-align: center; }
	#coverage .wl-num { display: block; font-family: ui-rounded, "SF Pro Rounded", -apple-system, system-ui, sans-serif; font-size: clamp(26px, 2em, 44px); line-height: 1.06; font-weight: 700; letter-spacing: -0.01em; font-variant-numeric: tabular-nums; }
	#coverage .wl-sides-of .wl-num { font-size: clamp(24px, 1.75em, 40px); }
	#coverage .wl-num small { font-family: -apple-system, system-ui, "Helvetica Neue", sans-serif; font-size: max(11px, 0.43em); font-weight: 600; letter-spacing: 0; color: $secondary; white-space: nowrap; }
	#coverage .wl-side-name { display: block; overflow-wrap: normal; font-size: clamp(11px, 0.76em, 16px); line-height: 1.4; font-weight: 600; color: $secondary; }
	#coverage .wl-side.wl-gap { border-top-style: dashed; border-top-color: currentColor; }
	#coverage .wl-side.wl-gap .wl-side-name { color: inherit; }
	#coverage .wl-side.wl-gap .wl-num-n { -webkit-text-fill-color: transparent; -webkit-text-stroke: 0.05em currentColor; }
	#coverage .wl-key { display: flex; align-items: center; gap: 0.5em; margin-top: 0.75em; }
	#coverage .wl-key .wl-ic { font-size: 1em; }
	#coverage .wl-key-text { font-size: max(11px, 0.72em); line-height: 1.33; color: $secondary; }
	@media (prefers-contrast: more) { #coverage .wl-ring .wl-ic { box-shadow: inset 0 0 0 2px currentColor; } #coverage .wl-zone { border-color: currentColor; } }
	"""

	// MARK: - Filter, groups, rows

	private static let listCSS = """
	#coverage .wl-pos-none { color: inherit; opacity: 0.5; }
	#coverage .wl-filter { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); padding: 3px; border-radius: min(1.4em, 24px); background-color: $raised; margin: 0.95em 0 0.25em 0; }
	#coverage button.wl-filter-button { position: relative; -webkit-appearance: none; appearance: none; display: block; min-width: 0; min-height: max(32px, 2.3em); padding: 0.2em 0.25em; border-radius: min(1.2em, 21px); font-size: clamp(12px, 0.82em, 16px); line-height: 1.2; font-weight: 500; text-align: center; white-space: nowrap; cursor: pointer; -webkit-tap-highlight-color: transparent; }
	#coverage button.wl-filter-button::after { content: ""; position: absolute; inset: -7px 0; }
	#coverage button.wl-filter-button[aria-pressed="true"] { background-color: color-mix(in srgb, currentColor 16%, transparent); box-shadow: inset 0 0 0 0.5px $separator, 0 1px 3px rgba(0, 0, 0, 0.14); font-weight: 600; }
	#coverage button.wl-filter-button:focus-visible { outline: 2px solid currentColor; outline-offset: 1px; }
	#coverage .wl-filter-count { color: $secondary; font-variant-numeric: tabular-nums; }
	#coverage .wl-groups { display: flex; flex-direction: column; }
	#coverage .wl-group { min-width: 0; }
	#coverage .wl-gap-group { order: -1; }
	#coverage .wl-group-title { display: flex; align-items: center; gap: 0.55em; margin: 1.2em 0 0.1em 0; font-size: max(11px, 0.76em); line-height: 1.4; font-weight: 600; letter-spacing: 0.04em; text-transform: uppercase; color: $secondary; font-variant-numeric: tabular-nums; }
	#coverage .wl-swatch { display: inline-flex; flex: none; gap: 1.5px; }
	#coverage .wl-swatch i { display: block; width: 7px; height: 12px; background-color: currentColor; }
	#coverage .wl-swatch i:first-child { border-start-start-radius: 3px; border-end-start-radius: 3px; }
	#coverage .wl-swatch i:last-child { border-start-end-radius: 3px; border-end-end-radius: 3px; }
	#coverage .wl-swatch i:only-child { width: 12px; }
	#coverage .wl-swatch-hollow i { background-color: transparent; box-shadow: inset 0 0 0 1.5px currentColor; }
	#coverage .wl-row-item { display: block; border-bottom: 1px solid $separator; }
	#coverage .wl-row-item:last-child { border-bottom: none; }
	#coverage .wl-row { display: flex; align-items: flex-start; gap: 0.7em; min-height: 44px; padding: 0.65em 0; color: inherit; -webkit-tap-highlight-color: transparent; }
	#coverage a.wl-row:active { opacity: 0.6; }
	#coverage .wl-row .wl-ic { font-size: 1.9em; }
	#coverage .wl-row-body { display: block; flex: 1; min-width: 0; }
	#coverage .wl-row-meta { display: flex; flex-wrap: wrap; align-items: center; column-gap: 0.45em; font-size: max(11px, 0.76em); line-height: 1.4; }
	#coverage .wl-row-name { font-size: 1.15em; font-weight: 600; }
	#coverage .wl-row-lean { color: $secondary; font-variant-numeric: tabular-nums; }
	#coverage .wl-now { font-size: 0.85em; line-height: 1.45; font-weight: 600; letter-spacing: 0.03em; text-transform: uppercase; padding: 0 0.6em; border-radius: 0.75em; background-color: color-mix(in srgb, currentColor 18%, transparent); color: $secondary; white-space: nowrap; }
	#coverage .wl-row-headline { display: block; margin-top: 0.12em; font-size: 0.94em; line-height: 1.31; }
	#coverage .wl-row-current .wl-row-headline { color: $secondary; }
	#coverage .wl-chevron { flex: none; align-self: center; width: 0.5em; height: 0.8em; color: $tertiary; }
	#coverage .wl-chevron:dir(rtl) { transform: scaleX(-1); }
	#coverage details.wl-more > summary { display: block; cursor: pointer; padding: 0.55em 0; padding-inline-start: 2.95em; border-top: 1px solid $separator; font-size: max(12px, 0.88em); line-height: 1.33; font-weight: 600; color: $secondary; }
	#coverage details.wl-more > summary::-webkit-details-marker { display: none; }
	#coverage details.wl-more[open] > summary { display: none; }
	#coverage details.wl-more[open] { border-top: 1px solid $separator; }
	#coverage .wl-empty { padding: 0.6em 0 0.25em 0; font-size: max(12px, 0.88em); line-height: 1.33; color: $secondary; }
	#coverage .wl-sub { margin-top: 0.6em; font-size: max(11px, 0.7em); line-height: 1.33; font-weight: 600; letter-spacing: 0.04em; text-transform: uppercase; color: $secondary; }
	#coverage .wl-havent { display: flex; flex-wrap: wrap; gap: 0.35em; padding: 0.4em 0 0.1em 0; }
	#coverage .wl-havent li { display: inline-flex; align-items: center; gap: 0.45em; max-width: 100%; padding-block: 3px; padding-inline: 4px 0.75em; border-radius: 1em; box-shadow: inset 0 0 0 1px $separator; }
	#coverage .wl-havent .wl-ic { font-size: 1.2em; }
	#coverage .wl-havent-name { min-width: 0; font-size: max(11px, 0.76em); line-height: 1.4; color: $secondary; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
	"""

	// MARK: - Wide

	private static let wideCSS = """
	@container wl-coverage (min-width: 33em) {
	#coverage .wl-plot { padding: 1.1em 0.9em 0.9em 0.9em; }
	#coverage .wl-cols { min-height: 5.6em; }
	#coverage .wl-col { padding-inline: 3px; }
	#coverage .wl-tile { display: flex; align-items: center; gap: 0.35em; max-width: 100%; padding-block: 3px; padding-inline: 3px 0.5em; border-radius: 0.75em; background-color: $raised; }
	#coverage .wl-col .wl-ic { font-size: 1.25em; }
	#coverage .wl-tile-name { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; min-width: 0; font-size: max(11px, 0.7em); line-height: 1.15; font-weight: 600; overflow: hidden; text-overflow: ellipsis; word-break: normal; overflow-wrap: normal; -webkit-hyphens: none; hyphens: none; }
	#coverage .wl-col .wl-ring { background-color: transparent; box-shadow: inset 0 0 0 1px $tertiary; }
	#coverage .wl-ring .wl-tile-name { color: $secondary; }
	#coverage .wl-tile-more { width: auto; height: auto; padding-inline: 0.7em; font-size: 1em; }
	#coverage .wl-more-text { font-size: max(11px, 0.74em); line-height: 1.9; }
	#coverage .wl-key .wl-tile { padding: 0; background-color: transparent; }
	#coverage .wl-filter { max-width: 26em; }
	#coverage[data-wl-filter="all"] .wl-groups { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); column-gap: 1.6em; align-items: start; }
	#coverage[data-wl-filter="all"] .wl-group { order: 0; }
	#coverage[data-wl-filter="all"] .wl-group-none { grid-column: 1 / -1; }
	#coverage[data-wl-filter="all"] .wl-row .wl-ic, #coverage[data-wl-filter="all"] .wl-chevron { display: none; }
	#coverage[data-wl-filter="all"] .wl-row-headline { font-size: 0.88em; }
	#coverage[data-wl-filter="all"] details.wl-more > summary { padding-inline-start: 0; }
	}
	"""
}
