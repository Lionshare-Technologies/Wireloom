//
//  CoverageBarView.swift
//  Wireloom
//
//  The coverage bar: one rounded segment per lean position that has
//  sources, as wide as its share of the sources, and a hollow segment at
//  the right end for sources with no label.
//

import AppKit

final class CoverageBarView: NSView {

	var segments = [CoverageBarSegment]() {
		didSet {
			if segments != oldValue {
				needsDisplay = true
			}
		}
	}

	/// On a selected row with the emphasized highlight, the segments get a
	/// light outline so they stand out from the highlight colour.
	var isOnEmphasizedSelection = false {
		didSet {
			if isOnEmphasizedSelection != oldValue {
				needsDisplay = true
			}
		}
	}

	private static let unlabelledLineWidth: CGFloat = 1.0
	private static let emphasizedOutlineWidth: CGFloat = 1.0

	nonisolated override var isFlipped: Bool {
		return true
	}

	override func draw(_ dirtyRect: NSRect) {
		let rects = CoverageBarLayout.segmentRects(for: segments, in: bounds)
		for (segment, rect) in zip(segments, rects) {
			switch segment.kind {
			case .position(let position):
				position.color.setFill()
				Self.roundedPath(in: rect).fill()
				if isOnEmphasizedSelection {
					strokeOutline(in: rect, color: NSColor.white, lineWidth: Self.emphasizedOutlineWidth)
				}
			case .unlabelled:
				let color = isOnEmphasizedSelection ? NSColor.white : NSColor.secondaryLabelColor
				strokeOutline(in: rect, color: color, lineWidth: Self.unlabelledLineWidth)
			}
		}
	}
}

private extension CoverageBarView {

	static func roundedPath(in rect: NSRect) -> NSBezierPath {
		let radius = min(rect.width, rect.height) / 2.0
		return NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
	}

	/// Strokes just inside `rect`, so the outline stays within the segment.
	func strokeOutline(in rect: NSRect, color: NSColor, lineWidth: CGFloat) {
		let insetRect = rect.insetBy(dx: lineWidth / 2.0, dy: lineWidth / 2.0)
		guard insetRect.width > 0.0, insetRect.height > 0.0 else {
			return
		}
		let path = Self.roundedPath(in: insetRect)
		path.lineWidth = lineWidth
		color.setStroke()
		path.stroke()
	}
}
