//
//  TopicChipViews.swift
//  Wireloom
//
//  The keyword chips of a Wireloom topic: a wrapping layout and the chip
//  itself (Technotes/Wireloom11Design.md, section 5). The layout is for both
//  platforms; the chip is the one iPhone and iPad show (the Mac's is in
//  Mac/Preferences/Topics).
//

import SwiftUI

/// Lays its subviews out in rows, starting a new row when the next subview
/// does not fit. A subview wider than the layout gets the layout's width, so
/// a long chip wraps its own text.
struct TopicChipFlowLayout: Layout {

	var spacing: CGFloat = 8

	func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
		let arrangement = arrange(subviews, maximumWidth: proposal.width ?? .infinity)
		return arrangement.size
	}

	func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
		let arrangement = arrange(subviews, maximumWidth: bounds.width)
		for (index, frame) in arrangement.frames.enumerated() where index < subviews.count {
			let point = CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY)
			subviews[index].place(at: point, anchor: .topLeading, proposal: ProposedViewSize(width: frame.width, height: frame.height))
		}
	}

	private func arrange(_ subviews: Subviews, maximumWidth: CGFloat) -> (frames: [CGRect], size: CGSize) {
		var frames = [CGRect]()
		var x: CGFloat = 0
		var y: CGFloat = 0
		var rowHeight: CGFloat = 0
		var widestRow: CGFloat = 0
		let proposedWidth: CGFloat? = maximumWidth.isFinite ? maximumWidth : nil

		for subview in subviews {
			let size = subview.sizeThatFits(ProposedViewSize(width: proposedWidth, height: nil))
			if x > 0, x + size.width > maximumWidth {
				x = 0
				y += rowHeight + spacing
				rowHeight = 0
			}
			frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
			x += size.width + spacing
			rowHeight = max(rowHeight, size.height)
			widestRow = max(widestRow, x - spacing)
		}
		return (frames, CGSize(width: widestRow, height: y + rowHeight))
	}
}

#if os(iOS)

/// One keyword: a capsule 28 pt high with 13 pt text, growing with Dynamic Type.
struct TopicKeywordChip: View {

	let text: String
	/// The "N more" chip: an outline instead of a fill.
	var isOutlined = false

	@ScaledMetric(relativeTo: .footnote) private var minimumHeight: CGFloat = 28

	var body: some View {
		Text(verbatim: text)
			.font(.footnote)
			.foregroundStyle(isOutlined ? Color.secondary : Color.primary)
			.multilineTextAlignment(.leading)
			.padding(.horizontal, 11)
			.padding(.vertical, 4)
			.frame(minHeight: minimumHeight)
			.background {
				if isOutlined {
					RoundedRectangle(cornerRadius: minimumHeight / 2, style: .continuous)
						.strokeBorder(Color(uiColor: .separator), lineWidth: 1)
				} else {
					RoundedRectangle(cornerRadius: minimumHeight / 2, style: .continuous)
						.fill(Color(uiColor: .tertiarySystemFill))
				}
			}
	}
}

#endif
