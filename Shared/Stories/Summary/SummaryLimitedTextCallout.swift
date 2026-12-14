//
//  SummaryLimitedTextCallout.swift
//  Wireloom
//
//  The "Limited source text." callout (Technotes/PrePublishDesign.md 1.1
//  and 5.2): one view for the AI Summary panel, before a summary and with
//  one showing, and for the Coverage Gap panel's What the Coverage
//  Emphasises section. It has the warning symbol, the title and text, the
//  Use Reader View Text… button, which opens the disclaimer, and a close
//  button whose popover asks whether to hide the warning for this article
//  or story, or everywhere.
//
//  The words are in `StorySummaryStrings`. The callout decides nothing: it
//  is shown only while the panel's state carries a warning, and its buttons
//  call what the panel gives it.
//

import SwiftUI
import StorySummarizer
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// What the callout's buttons do. The panel that shows it supplies them.
struct SummaryLimitedTextActions {
	/// Use Reader View Text…: opens the disclaimer.
	let useReaderViewText: () -> Void
	/// Just This One: hides the warning for this article or story.
	let hideJustThisOne: () -> Void
	/// For All Articles and Stories: turns Warn About Limited Source Text off.
	let hideEverywhere: () -> Void
}

/// Sizes of the callout (design 1.1 and 5.2).
enum SummaryLimitedTextMetrics {

	static let cornerRadius: CGFloat = 12.0
	static let padding: CGFloat = 12.0
	static let symbolGap: CGFloat = 10.0
	static let titleGap: CGFloat = 2.0
	static let buttonGap: CGFloat = 8.0
	/// The close button's glyph, and the room the title leaves for it.
	static let closeGlyphSize: CGFloat = 11.0
	static let closeGlyphReserve: CGFloat = 20.0
	/// The popover that asks what to hide.
	static let popoverWidth: CGFloat = 260.0
	static let popoverPadding: CGFloat = 14.0
	static let popoverTextGap: CGFloat = 12.0
	static let popoverButtonGap: CGFloat = 8.0
	/// The idle layout's top padding when the callout is above it.
	static let stateTopPaddingUnderCallout: CGFloat = 6.0

	#if os(macOS)
	static let closeHitSize: CGFloat = 28.0
	#else
	static let closeHitSize: CGFloat = 44.0
	#endif

	/// Mac only. False: the close button opens a popover from the panel's
	/// popover, as on iPhone and iPad. True: the question and its two
	/// buttons open inside the callout instead. Set it to true if the
	/// panel's popover closes when the second popover opens.
	static let confirmsHidingInlineOnMac = false
}

// MARK: - What the panels read

extension SummaryScopeState {

	/// "Limited source text." for this state: before a summary, and with one
	/// showing. Nil while a summary is read or written.
	var incompleteDataWarning: SummaryIncompleteDataWarning? {
		switch self {
		case .idle(let idle):
			idle.incompleteDataWarning
		case .done(let display):
			display.incompleteDataWarning
		case .disabled, .checking, .reading, .writing, .failed:
			nil
		}
	}

	/// Whether the callout offers Use Reader View Text….
	var canOfferReaderViewText: Bool {
		switch self {
		case .idle(let idle):
			idle.canOfferReaderViewText
		case .done(let display):
			display.canOfferReaderViewText
		case .disabled, .checking, .reading, .writing, .failed:
			false
		}
	}
}

extension CoverageGapAIState {

	/// Whether the section's callout offers Use Reader View Text….
	var canOfferReaderViewText: Bool {
		switch self {
		case .notStarted(let idle):
			idle.canOfferReaderViewText
		case .done(_, let display), .writtenWithoutComparison(let display):
			display.canOfferReaderViewText
		case .hidden, .checking, .confirmation, .unavailable, .reading, .writing, .noComparisonWritten, .failed:
			false
		}
	}
}

// MARK: - Callout

struct SummaryLimitedTextCallout: View {

	let warning: SummaryIncompleteDataWarning
	/// The Coverage Gap panel's section, which says "analysis".
	var isCoverageGap = false
	let showsReaderViewTextButton: Bool
	let actions: SummaryLimitedTextActions

	@State private var isConfirmingHide = false
	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryLimitedTextMetrics.buttonGap) {
			SummaryLimitedTextWords(text: text)
			if showsReaderViewTextButton {
				readerViewTextRow
			}
			if showsInlineChoices {
				inlineChoicesRow
			}
		}
		.padding(SummaryLimitedTextMetrics.padding)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background {
			RoundedRectangle(cornerRadius: SummaryLimitedTextMetrics.cornerRadius, style: .continuous)
				.fill(SummaryLimitedTextColors.fill)
		}
		.overlay(alignment: .topTrailing) {
			SummaryHideWarningButton(isConfirming: $isConfirmingHide, usesPopover: !Self.confirmsInline, actions: actions)
		}
	}
}

private extension SummaryLimitedTextCallout {

	static var confirmsInline: Bool {
		#if os(macOS)
		return SummaryLimitedTextMetrics.confirmsHidingInlineOnMac
		#else
		return false
		#endif
	}

	var text: String {
		StorySummaryStrings.incompleteDataWarningText(for: warning, isCoverageGap: isCoverageGap)
	}

	var showsInlineChoices: Bool {
		Self.confirmsInline && isConfirmingHide
	}

	/// The button under the text, in line with it; at accessibility text
	/// sizes it takes the callout's full width.
	@ViewBuilder var readerViewTextRow: some View {
		if dynamicTypeSize.isAccessibilitySize {
			SummaryUseReaderViewTextButton(isFullWidth: true, action: actions.useReaderViewText)
		} else {
			HStack(alignment: .center, spacing: SummaryLimitedTextMetrics.symbolGap) {
				SummaryLimitedTextSymbol()
					.hidden()
				SummaryUseReaderViewTextButton(isFullWidth: false, action: actions.useReaderViewText)
			}
		}
	}

	/// Mac, when hiding is confirmed inside the callout: the popover's content, in place.
	var inlineChoicesRow: some View {
		SummaryHideWarningChoices(actions: actions) {
			isConfirmingHide = false
		}
		.padding(.top, SummaryLimitedTextMetrics.buttonGap)
		.transition(AnyTransition.opacity)
	}
}

/// The callout's fill: the system's secondary fill, and on Mac the
/// quaternary fill the panel's cards use (design 1.1).
@MainActor private enum SummaryLimitedTextColors {

	static var fill: Color {
		#if os(macOS)
		return Color(nsColor: NSColor.quaternarySystemFill)
		#else
		return Color(uiColor: UIColor.secondarySystemFill)
		#endif
	}
}

/// The warning symbol, in system orange at the size of body text.
private struct SummaryLimitedTextSymbol: View {

	var body: some View {
		Image(systemName: "exclamationmark.triangle.fill")
			.font(Font.body)
			.foregroundStyle(Color.orange)
	}
}

/// The symbol, the title and the text. For VoiceOver they are one element,
/// which begins with the symbol's own name, "Warning".
private struct SummaryLimitedTextWords: View {

	let text: String

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: SummaryLimitedTextMetrics.symbolGap) {
			SummaryLimitedTextSymbol()
			VStack(alignment: .leading, spacing: SummaryLimitedTextMetrics.titleGap) {
				title
				message
			}
		}
		.accessibilityElement(children: .combine)
	}

	private var title: some View {
		Text(verbatim: StorySummaryStrings.incompleteDataWarningTitle)
			.font(Font.subheadline.weight(.semibold))
			.foregroundStyle(Color.primary)
			.multilineTextAlignment(.leading)
			.fixedSize(horizontal: false, vertical: true)
			.padding(.trailing, SummaryLimitedTextMetrics.closeGlyphReserve)
	}

	private var message: some View {
		Text(verbatim: text)
			.font(Font.subheadline)
			.foregroundStyle(Color.secondary)
			.multilineTextAlignment(.leading)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: .leading)
	}
}

/// Use Reader View Text…: a small bordered button. It opens the disclaimer.
private struct SummaryUseReaderViewTextButton: View {

	let isFullWidth: Bool
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Text(verbatim: StorySummaryStrings.useReaderViewTextButtonTitle)
				.multilineTextAlignment(.center)
				.frame(maxWidth: isFullWidth ? .infinity : nil)
		}
		.buttonStyle(.bordered)
		.controlSize(.small)
		.modifier(SummaryLimitedTextButtonShape())
	}
}

/// A capsule on iPhone and iPad, as the panel's other small buttons are;
/// the system's push button on Mac (design 1.1, frame 1c).
private struct SummaryLimitedTextButtonShape: ViewModifier {

	func body(content: Content) -> some View {
		#if os(macOS)
		content
		#else
		content.buttonBorderShape(.capsule)
		#endif
	}
}

// MARK: - Hiding

/// The close button at the callout's top trailing corner (design 5.2). It
/// hides nothing by itself: it opens the question.
private struct SummaryHideWarningButton: View {

	@Binding var isConfirming: Bool
	/// False on Mac when the question opens inside the callout instead.
	let usesPopover: Bool
	let actions: SummaryLimitedTextActions

	var body: some View {
		Button {
			isConfirming.toggle()
		} label: {
			glyph
		}
		.buttonStyle(.borderless)
		.accessibilityLabel(Text(verbatim: StorySummaryStrings.hideWarningAccessibilityLabel))
		.background(alignment: .topTrailing) {
			popoverAnchor
		}
	}

	/// The glyph sits where the callout's padding ends; the area around it
	/// that takes the press reaches the callout's corner.
	private var glyph: some View {
		Image(systemName: "xmark")
			.font(Font.system(size: SummaryLimitedTextMetrics.closeGlyphSize, weight: .semibold))
			.foregroundStyle(Color.secondary)
			.padding([.top, .trailing], SummaryLimitedTextMetrics.padding)
			.frame(width: SummaryLimitedTextMetrics.closeHitSize, height: SummaryLimitedTextMetrics.closeHitSize, alignment: .topTrailing)
			.contentShape(Rectangle())
	}

	/// The popover points at the glyph, not at the middle of the area around it.
	private var popoverAnchor: some View {
		Color.clear
			.frame(width: SummaryLimitedTextMetrics.closeGlyphSize, height: SummaryLimitedTextMetrics.closeGlyphSize)
			.popover(isPresented: popoverBinding) {
				SummaryHideWarningPopover(actions: actions) {
					isConfirming = false
				}
			}
			.padding([.top, .trailing], SummaryLimitedTextMetrics.padding)
			.accessibilityHidden(true)
	}

	private var popoverBinding: Binding<Bool> {
		Binding {
			usesPopover && isConfirming
		} set: { isPresented in
			isConfirming = isPresented
		}
	}
}

/// The popover: about 260 points wide, and a popover on iPhone too.
private struct SummaryHideWarningPopover: View {

	let actions: SummaryLimitedTextActions
	let close: () -> Void

	var body: some View {
		SummaryHideWarningChoices(actions: actions, close: close)
			.padding(SummaryLimitedTextMetrics.popoverPadding)
			.frame(width: SummaryLimitedTextMetrics.popoverWidth)
			.tint(SummaryPanelColors.accent)
			.presentationCompactAdaptation(.popover)
	}
}

/// "Hide this warning?", then Just This One and For All Articles and Stories.
private struct SummaryHideWarningChoices: View {

	let actions: SummaryLimitedTextActions
	/// Closes the question before the choice is carried out.
	let close: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryLimitedTextMetrics.popoverTextGap) {
			Text(verbatim: StorySummaryStrings.hideWarningPopoverText)
				.font(Font.subheadline)
				.multilineTextAlignment(.leading)
				.fixedSize(horizontal: false, vertical: true)
				.frame(maxWidth: .infinity, alignment: .leading)
			VStack(spacing: SummaryLimitedTextMetrics.popoverButtonGap) {
				SummaryHideWarningChoiceButton(title: StorySummaryStrings.hideWarningJustThisOneTitle) {
					close()
					actions.hideJustThisOne()
				}
				SummaryHideWarningChoiceButton(title: StorySummaryStrings.hideWarningEverywhereTitle) {
					close()
					actions.hideEverywhere()
				}
			}
		}
	}
}

/// A full-width bordered button of the question.
private struct SummaryHideWarningChoiceButton: View {

	let title: String
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Text(verbatim: title)
				.multilineTextAlignment(.center)
				.frame(maxWidth: .infinity)
		}
		.buttonStyle(.bordered)
	}
}
