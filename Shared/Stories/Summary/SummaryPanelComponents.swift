//
//  SummaryPanelComponents.swift
//  Wireloom
//
//  Small pieces the AI Summary panel's states share: text in the panel's
//  styles, the two button styles, the coverage bar and line, lean marks and
//  the status row (design 4.2, 5.2, 5.3, 7 and 8).
//

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - Text

/// The writing direction of a paragraph, from its own text, so that an
/// Arabic summary reads correctly in an English interface (design 8).
enum SummaryTextDirection {

	/// Nil when the text has no letter that decides it.
	static func direction(of text: String) -> LayoutDirection? {
		for scalar in text.unicodeScalars {
			if isRightToLeft(scalar) {
				return .rightToLeft
			}
			if scalar.properties.isAlphabetic {
				return .leftToRight
			}
		}
		return nil
	}

	/// Hebrew, Arabic and the other right-to-left blocks, with their presentation forms.
	static func isRightToLeft(_ scalar: Unicode.Scalar) -> Bool {
		switch scalar.value {
		case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF:
			true
		default:
			false
		}
	}
}

/// Summary text is selectable on Mac and iPad (design 8).
struct SummarySelectableText: ViewModifier {

	func body(content: Content) -> some View {
		#if os(macOS)
		content.textSelection(.enabled)
		#else
		if UIDevice.current.userInterfaceIdiom == .pad {
			content.textSelection(.enabled)
		} else {
			content
		}
		#endif
	}
}

/// A paragraph written by the model: leading-aligned in its own writing direction.
struct SummaryParagraph: View {

	let text: String
	let role: SummaryTextRole
	var isSecondary = false

	@Environment(\.layoutDirection) private var layoutDirection

	var body: some View {
		Text(verbatim: text)
			.font(role.font)
			.lineSpacing(lineSpacing)
			.foregroundStyle(isSecondary ? Color.secondary : Color.primary)
			.multilineTextAlignment(.leading)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: .leading)
			.environment(\.layoutDirection, SummaryTextDirection.direction(of: text) ?? layoutDirection)
			.modifier(SummarySelectableText())
	}

	private var lineSpacing: CGFloat {
		role == .summaryText ? SummaryPanelMetrics.textLineSpacing : 0.0
	}
}

/// A section header: Key Points, Sources Agree, How Coverage Differs, Sources.
struct SummarySectionHeader: View {

	let title: String

	var body: some View {
		Text(verbatim: title)
			.font(SummaryTextRole.sectionHeader.font)
			.foregroundStyle(Color.secondary)
			.frame(maxWidth: .infinity, alignment: .leading)
			.accessibilityAddTraits(.isHeader)
	}
}

/// Footnote text: status words, provider lines, attribution.
struct SummaryFootnote: View {

	let text: String

	var body: some View {
		Text(verbatim: text)
			.font(SummaryTextRole.footnote.font)
			.foregroundStyle(Color.secondary)
			.fixedSize(horizontal: false, vertical: true)
	}
}

// MARK: - Idle and error layouts

/// The 36 point symbol at the top of the idle and error layouts. Hidden at
/// accessibility text sizes (design 8).
struct SummaryStateSymbol: View {

	let name: String

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		if !dynamicTypeSize.isAccessibilitySize {
			Image(systemName: name)
				.font(Font.system(size: SummaryPanelMetrics.stateSymbolSize))
				.symbolRenderingMode(.hierarchical)
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
		}
	}
}

struct SummaryStateTitle: View {

	let text: String

	var body: some View {
		Text(verbatim: text)
			.font(SummaryTextRole.stateTitle.font)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.accessibilityAddTraits(.isHeader)
	}
}

struct SummaryStateMessage: View {

	let text: String

	var body: some View {
		Text(verbatim: text)
			.font(SummaryTextRole.stateMessage.font)
			.foregroundStyle(Color.secondary)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
	}
}

// MARK: - Buttons

/// The primary button's style: glass on the 26 releases and later, the
/// standard prominent style before (design 4.2).
private struct SummaryProminentButtonStyle: ViewModifier {

	func body(content: Content) -> some View {
		if #available(iOS 26, macOS 26, *) {
			content.buttonStyle(.glassProminent)
		} else {
			content.buttonStyle(.borderedProminent)
		}
	}
}

/// The primary button: a full-width capsule. Return activates it.
struct SummaryPrimaryButton: View {

	let title: String
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Text(verbatim: title)
				.multilineTextAlignment(.center)
				.frame(maxWidth: .infinity)
		}
		.modifier(SummaryProminentButtonStyle())
		.buttonBorderShape(.capsule)
		.controlSize(.large)
		.keyboardShortcut(.defaultAction)
	}
}

/// A secondary button: bordered, a full-width capsule.
struct SummarySecondaryButton: View {

	let title: String
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Text(verbatim: title)
				.multilineTextAlignment(.center)
				.frame(maxWidth: .infinity)
		}
		.buttonStyle(.bordered)
		.buttonBorderShape(.capsule)
		.controlSize(.large)
	}
}

// MARK: - Coverage

/// The app's coverage bar, 6 points high, as wide as it is given. It is
/// decorative for VoiceOver: the line under it says the same in words.
struct SummaryCoverageBar: View {

	let summary: CoverageSummary

	var body: some View {
		SummaryCoverageBarRepresentable(segments: summary.segments)
			.frame(maxWidth: .infinity)
			.frame(height: SummaryPanelMetrics.coverageBarHeight)
			.accessibilityHidden(true)
	}
}

#if os(macOS)
private struct SummaryCoverageBarRepresentable: NSViewRepresentable {

	let segments: [CoverageBarSegment]

	func makeNSView(context: Context) -> CoverageBarView {
		let barView = CoverageBarView(frame: NSRect.zero)
		barView.segments = segments
		return barView
	}

	func updateNSView(_ nsView: CoverageBarView, context: Context) {
		nsView.segments = segments
	}
}
#else
private struct SummaryCoverageBarRepresentable: UIViewRepresentable {

	let segments: [CoverageBarSegment]

	func makeUIView(context: Context) -> CoverageBarView {
		let barView = CoverageBarView(frame: CGRect.zero)
		barView.segments = segments
		return barView
	}

	func updateUIView(_ uiView: CoverageBarView, context: Context) {
		uiView.segments = segments
	}
}
#endif

/// The coverage bar with its line under it: "5 sources · 2 Left · 1 Center · 2 Right".
struct SummaryCoverageBlock: View {

	let summary: CoverageSummary

	var body: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			SummaryCoverageBar(summary: summary)
			SummaryFootnote(text: StorySummaryStrings.coverageLine(for: summary))
				.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}

/// A source's lean mark: a 10 point dot in the lean colour, or a ring for a
/// source with no label. Decorative: the lean's name is always beside it.
struct SummaryLeanDot: View {

	let position: LeanScalePosition?

	@Environment(\.colorSchemeContrast) private var contrast

	var body: some View {
		mark
			.frame(width: SummaryPanelMetrics.leanDotSize, height: SummaryPanelMetrics.leanDotSize)
			.accessibilityHidden(true)
	}

	@ViewBuilder private var mark: some View {
		if let position {
			Circle()
				.fill(SummaryPanelColors.lean(position))
				.overlay {
					if contrast == .increased {
						Circle()
							.strokeBorder(Color.primary.opacity(SummaryPanelMetrics.contrastOutlineOpacity), lineWidth: SummaryPanelMetrics.contrastOutlineWidth)
					}
				}
		} else {
			Circle()
				.strokeBorder(HierarchicalShapeStyle.tertiary, lineWidth: SummaryPanelMetrics.leanRingLineWidth)
		}
	}
}

// MARK: - Status row

/// The row above a summary being made: what is happening, and Stop
/// (design 5.2 and 5.3).
struct SummaryStatusRow: View {

	enum Indicator {
		/// Pages are being read.
		case spinner
		/// The summary is being written: the Summarize symbol, animated.
		case writing
	}

	let indicator: Indicator
	let text: String
	let stop: () -> Void

	var body: some View {
		HStack(spacing: 10.0) {
			indicatorView
				.accessibilityHidden(true)
			Text(verbatim: text)
				.font(SummaryTextRole.sectionHeader.font)
				.fixedSize(horizontal: false, vertical: true)
				.frame(maxWidth: .infinity, alignment: .leading)
			Button(action: stop) {
				Text(verbatim: StorySummaryStrings.stopTitle)
			}
			.buttonStyle(.borderless)
		}
	}

	@ViewBuilder private var indicatorView: some View {
		switch indicator {
		case .spinner:
			ProgressView()
				.controlSize(.small)
		case .writing:
			SummaryAnimatedSymbol(name: SummarySymbol.summarize)
				.foregroundStyle(SummaryPanelColors.accent)
		}
	}
}

/// A symbol with the working effect, which is left out with Reduce Motion (design 7).
struct SummaryAnimatedSymbol: View {

	let name: String

	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		Image(systemName: name)
			.symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
	}
}
