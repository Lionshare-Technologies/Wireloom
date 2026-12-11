//
//  CoverageBarView.swift
//  Wireloom
//
//  The coverage bar: one rounded segment per lean position that has
//  sources, as wide as its share of the sources, and a hollow segment at
//  the right end for sources with no label.
//

import UIKit

final class CoverageBarView: UIView {

	var segments = [CoverageBarSegment]() {
		didSet {
			if segments != oldValue {
				setNeedsDisplay()
			}
		}
	}

	/// On a row selected with the accent colour, the segments get a light
	/// outline so they stand out from the selection.
	var isOnAccentSelection = false {
		didSet {
			if isOnAccentSelection != oldValue {
				setNeedsDisplay()
			}
		}
	}

	private static let unlabelledLineWidth: CGFloat = 1.0
	private static let accentOutlineWidth: CGFloat = 1.0

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	override func draw(_ rect: CGRect) {
		let segmentRects = CoverageBarLayout.segmentRects(for: segments, in: bounds)
		for (segment, segmentRect) in zip(segments, segmentRects) {
			switch segment.kind {
			case .position(let position):
				position.color.setFill()
				Self.roundedPath(in: segmentRect).fill()
				if isOnAccentSelection {
					strokeOutline(in: segmentRect, color: UIColor.white, lineWidth: Self.accentOutlineWidth)
				}
			case .unlabelled:
				let color = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
				strokeOutline(in: segmentRect, color: color, lineWidth: Self.unlabelledLineWidth)
			}
		}
	}
}

private extension CoverageBarView {

	func commonInit() {
		isOpaque = false
		backgroundColor = UIColor.clear
		contentMode = .redraw
	}

	static func roundedPath(in rect: CGRect) -> UIBezierPath {
		let radius = min(rect.width, rect.height) / 2.0
		return UIBezierPath(roundedRect: rect, cornerRadius: radius)
	}

	/// Strokes just inside `rect`, so the outline stays within the segment.
	func strokeOutline(in rect: CGRect, color: UIColor, lineWidth: CGFloat) {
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
