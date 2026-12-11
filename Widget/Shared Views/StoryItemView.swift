//
//  StoryItemView.swift
//  Wireloom Widget Extension
//
//  One story in the Top Stories widget: the headline, and under it the
//  coverage bar, the source count and, for a coverage gap, the flag. The
//  second line matches the coverage line in the app's article list.
//

import SwiftUI

struct StoryItemView: View {

	var story: WidgetStory
	var deepLink: URL

	private static let barHeight: CGFloat = 6.0
	private static let preferredBarWidth: CGFloat = 56.0
	private static let minimumBarWidth: CGFloat = 24.0
	private static let barMarginRight: CGFloat = 6.0

	var body: some View {
		Link(destination: deepLink, label: {
			VStack(alignment: .leading, spacing: 2) {
				Text(verbatim: story.headline)
					.font(.footnote)
					.bold()
					.lineLimit(1)
					.foregroundColor(.primary)

				HStack(alignment: .center, spacing: Self.barMarginRight) {
					// The bar gives up width before the text does.
					WidgetCoverageBarView(segments: story.segments)
						.frame(height: Self.barHeight)
						.frame(minWidth: Self.minimumBarWidth, idealWidth: Self.preferredBarWidth, maxWidth: Self.preferredBarWidth)
					Text(verbatim: countText)
						.font(.caption)
						.lineLimit(1)
						.foregroundColor(.secondary)
						.layoutPriority(1)
					if let gapFlagText = story.gapFlagText {
						Text(verbatim: gapFlagText)
							.font(.caption)
							.fontWeight(.semibold)
							.lineLimit(1)
							.foregroundColor(.primary)
							.layoutPriority(1)
					}
					Spacer(minLength: 0)
				}
			}
		})
		.accessibilityLabel(Text(verbatim: accessibilityText))
	}

	/// The count, and a separator when the flag follows it.
	var countText: String {
		if story.gapFlagText == nil {
			return story.sourceCountText
		}
		return story.sourceCountText + " ·"
	}

	/// The headline, then the coverage in words, so nothing depends on seeing the bar.
	var accessibilityText: String {
		story.headline + ", " + story.coverageDescription
	}
}

// MARK: - WidgetCoverageBarView

/// The coverage bar: one rounded segment per lean position that has
/// sources, as wide as its share of the sources, and a hollow segment at
/// the right end for sources with no label. The app supplies each
/// segment's colours.
struct WidgetCoverageBarView: View {

	let segments: [WidgetCoverageSegment]

	@Environment(\.colorScheme) private var colorScheme

	private static let segmentGap: CGFloat = 2.0
	private static let minimumSegmentWidth: CGFloat = 4.0
	private static let unlabelledLineWidth: CGFloat = 1.0

	private struct PlacedSegment: Identifiable {
		let id: Int
		let segment: WidgetCoverageSegment
		let width: CGFloat
	}

	var body: some View {
		GeometryReader { proxy in
			HStack(spacing: Self.segmentGap) {
				ForEach(placedSegments(barWidth: proxy.size.width)) { placedSegment in
					segmentView(placedSegment.segment)
						.frame(width: placedSegment.width, height: proxy.size.height)
				}
			}
		}
		.accessibilityHidden(true)
	}

	@ViewBuilder private func segmentView(_ segment: WidgetCoverageSegment) -> some View {
		if let color = color(for: segment) {
			Capsule()
				.fill(color)
		} else {
			Capsule()
				.strokeBorder(Color.secondary, lineWidth: Self.unlabelledLineWidth)
		}
	}

	private func color(for segment: WidgetCoverageSegment) -> Color? {
		guard let hex = colorScheme == .dark ? segment.darkHex : segment.lightHex else {
			return nil
		}
		return Self.color(hex: hex)
	}

	private func placedSegments(barWidth: CGFloat) -> [PlacedSegment] {
		guard !segments.isEmpty, barWidth > 0.0 else {
			return []
		}
		let totalGap = Self.segmentGap * CGFloat(segments.count - 1)
		let availableWidth = max(0.0, barWidth - totalGap)
		let widths = Self.segmentWidths(counts: segments.map(\.count), availableWidth: availableWidth)

		var placed = [PlacedSegment]()
		for (index, segment) in segments.enumerated() where index < widths.count {
			placed.append(PlacedSegment(id: index, segment: segment, width: widths[index]))
		}
		return placed
	}

	/// Parses "#RRGGBB" or "RRGGBB". Nil for anything else.
	static func color(hex: String) -> Color? {
		var digits = Substring(hex)
		if digits.hasPrefix("#") {
			digits = digits.dropFirst()
		}
		guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
			return nil
		}
		let red = Double((value >> 16) & 0xFF) / 255.0
		let green = Double((value >> 8) & 0xFF) / 255.0
		let blue = Double(value & 0xFF) / 255.0
		return Color(.sRGB, red: red, green: green, blue: blue, opacity: 1.0)
	}

	/// Proportional widths that add up to `availableWidth`. Segments that
	/// would be narrower than the minimum get the minimum, and the others
	/// share what is left. The same rule as the app's `CoverageBarLayout`,
	/// which is not part of the widget target.
	static func segmentWidths(counts: [Int], availableWidth: CGFloat) -> [CGFloat] {
		guard !counts.isEmpty else {
			return []
		}
		let minimumWidth = min(minimumSegmentWidth, availableWidth / CGFloat(counts.count))

		var widths = [CGFloat](repeating: 0.0, count: counts.count)
		var isAtMinimum = [Bool](repeating: false, count: counts.count)

		// Each pass fixes at least one more segment at the minimum, or finishes.
		for _ in 0..<counts.count {
			var flexibleCount = 0
			var fixedWidth: CGFloat = 0.0
			for (index, count) in counts.enumerated() {
				if isAtMinimum[index] {
					fixedWidth += minimumWidth
				} else {
					flexibleCount += max(0, count)
				}
			}
			let flexibleWidth = max(0.0, availableWidth - fixedWidth)

			var didFixSegment = false
			for (index, count) in counts.enumerated() where !isAtMinimum[index] {
				let width = flexibleCount > 0 ? flexibleWidth * CGFloat(max(0, count)) / CGFloat(flexibleCount) : 0.0
				if width < minimumWidth {
					isAtMinimum[index] = true
					didFixSegment = true
				} else {
					widths[index] = width
				}
			}
			if !didFixSegment {
				break
			}
		}

		for index in counts.indices where isAtMinimum[index] {
			widths[index] = minimumWidth
		}
		return widths
	}
}
