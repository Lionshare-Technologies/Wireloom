//
//  CoverageGapPanelView.swift
//  Wireloom
//
//  The Coverage Gap panel (Technotes/CoverageGapsDesign.md 8.2 and 8.3):
//  one view for the sheet on iPhone and the popover on iPad and Mac, in
//  the AI Summary panel's container style. The header is "Coverage Gap"
//  with the More menu; then the status, Your Sources, When Each Side
//  Reported, Headlines by Side, Words and Names, What the Coverage
//  Emphasises, the source lists, Search for This Story and the footnote.
//  While Coverage Gaps is locked it shows the locked screen's content.
//

import SwiftUI
import StoryKit
import StorySummarizer
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct CoverageGapPanelView: View {

	let model: CoverageGapPanelModel

	var body: some View {
		container
			.tint(SummaryPanelColors.accent)
			.modifier(CoverageGapHaptics(model: model))
	}

	@ViewBuilder private var container: some View {
		#if os(macOS)
		CoverageGapPopoverContainer(model: model)
		#else
		switch model.container {
		case .sheet:
			CoverageGapSheetContainer(model: model)
		case .popover:
			CoverageGapPopoverContainer(model: model)
		}
		#endif
	}
}

// MARK: - Sheet

#if os(iOS)
/// The sheet: an inline navigation title, then More and Close, as the AI Summary's.
private struct CoverageGapSheetContainer: View {

	let model: CoverageGapPanelModel

	var body: some View {
		NavigationStack {
			CoverageGapScrollingContent(model: model, contentHeight: nil)
				.navigationTitle(Text(verbatim: CoverageGapStrings.panelTitle))
				.navigationBarTitleDisplayMode(.inline)
				.toolbar {
					ToolbarItemGroup(placement: .topBarTrailing) {
						CoverageGapMoreMenu(model: model, symbolName: "ellipsis")
						closeButton
					}
				}
		}
	}

	private var closeButton: some View {
		Button {
			model.close()
		} label: {
			Image(systemName: "xmark")
		}
		.accessibilityLabel(Text(verbatim: StorySummaryStrings.closeTitle))
	}
}
#endif

// MARK: - Popover

/// The popover: a header row, then the content, as wide as the AI Summary's and as tall
/// as the content between the AI Summary's minimum and maximum.
private struct CoverageGapPopoverContainer: View {

	let model: CoverageGapPanelModel
	@State private var contentHeight: CGFloat = 0.0

	var body: some View {
		VStack(spacing: 0.0) {
			CoverageGapPopoverHeader(model: model)
			CoverageGapScrollingContent(model: model, contentHeight: $contentHeight)
		}
		.frame(width: SummaryPanelMetrics.popoverWidth, height: popoverHeight)
		.modifier(SummaryPopoverBackground())
		.onChange(of: popoverHeight, initial: true) { _, newHeight in
			model.popoverHeightHandler?(newHeight)
		}
		.modifier(CoverageGapPopoverCommands(model: model))
	}

	private var popoverHeight: CGFloat {
		SummaryPanelMetrics.popoverHeight(contentHeight: contentHeight, maximumHeight: model.popoverMaximumHeight)
	}
}

private struct CoverageGapPopoverHeader: View {

	let model: CoverageGapPanelModel

	var body: some View {
		HStack(spacing: 8.0) {
			Text(verbatim: CoverageGapStrings.panelTitle)
				.font(Font.headline)
				.accessibilityAddTraits(.isHeader)
			Spacer(minLength: 8.0)
			CoverageGapMoreMenu(model: model, symbolName: "ellipsis.circle")
				.foregroundStyle(Color.secondary)
		}
		.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
		.frame(height: SummaryPanelMetrics.popoverHeaderHeight)
	}
}

/// Escape closes the popover, and ⌘C with nothing selected copies, as in the AI Summary.
private struct CoverageGapPopoverCommands: ViewModifier {

	let model: CoverageGapPanelModel

	func body(content: Content) -> some View {
		#if os(macOS)
		content
			.onExitCommand {
				model.close()
			}
			.onCopyCommand {
				copyProviders
			}
		#else
		content
		#endif
	}

	#if os(macOS)
	private var copyProviders: [NSItemProvider] {
		guard let text = model.copyText else {
			return []
		}
		return [NSItemProvider(object: text as NSString)]
	}
	#endif
}

// MARK: - Content

private struct CoverageGapScrollingContent: View {

	let model: CoverageGapPanelModel
	/// Where the content's height is reported, for a popover that fits it.
	let contentHeight: Binding<CGFloat>?

	var body: some View {
		ScrollView {
			CoverageGapPanelContent(model: model)
				.onGeometryChange(for: CGFloat.self) { proxy in
					proxy.size.height
				} action: { newHeight in
					contentHeight?.wrappedValue = newHeight
				}
		}
	}
}

private struct CoverageGapPanelContent: View {

	let model: CoverageGapPanelModel

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.blockSpacing) {
			if let detail = model.detail {
				if model.isLocked {
					lockedContent
				} else {
					CoverageGapSections(model: model, detail: detail)
				}
			}
		}
		.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
		.padding(.bottom, SummaryPanelMetrics.bottomPadding)
		.frame(maxWidth: .infinity, alignment: .topLeading)
		.id(model.articleIdentity)
		.transition(AnyTransition.opacity)
	}

	/// Dropping below the bar with the panel open: the locked screen's content (design 8.3).
	private var lockedContent: some View {
		FeedMixView(mode: .locked, mix: model.feedMix, labelFeeds: {
			model.labelFeeds()
		}, addFeed: {
			model.addFeed()
		})
		.padding(.top, SummaryPanelMetrics.stateTopPadding)
	}
}

/// The sections of an unlocked panel, in the order of design 8.2.
private struct CoverageGapSections: View {

	let model: CoverageGapPanelModel
	let detail: CoverageGapDetail

	var body: some View {
		CoverageGapStatusBlock(detail: detail)
		if showsJudgedSections {
			judgedSections
		}
		CoverageGapCoveredSection(detail: detail, currentArticleKey: model.articleKey) { row in
			model.openSource(row)
		}
		if model.hasGap {
			CoverageGapNotCoveringSections(detail: detail) { source in
				model.openFeed(source)
			}
		}
		CoverageGapActionButtons(model: model, detail: detail)
		SummaryFootnote(text: CoverageGapStrings.footnote)
			.frame(maxWidth: .infinity, alignment: .leading)
	}

	/// Too few labelled sources shows only the sources and Label Feeds….
	private var showsJudgedSections: Bool {
		if case .tooFewLabelledSources = detail.status {
			return false
		}
		return true
	}

	@ViewBuilder private var judgedSections: some View {
		GapSourcesSection(detail: detail) {
			model.showFeedsBySide()
		}
		if detail.showsTimeline {
			GapTimelineSection(detail: detail)
		}
		GapHeadlinesSection(detail: detail)
		GapWordsSection(language: model.language)
		if model.hasGap {
			GapAISection(model: model)
		}
	}
}

// MARK: - Status

/// The capsule, the headline and the sentence (design 8.3).
private struct CoverageGapStatusBlock: View {

	let detail: CoverageGapDetail

	var body: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			if let capsule = detail.statusCapsule {
				CoverageGapCapsule(text: capsule)
			}
			if let headline = detail.headline {
				Text(verbatim: headline)
					.font(SummaryTextRole.lead.font)
					.fixedSize(horizontal: false, vertical: true)
					.frame(maxWidth: .infinity, alignment: .leading)
					.accessibilityAddTraits(.isHeader)
			}
			if let sentence = detail.sentence {
				SummaryParagraph(text: sentence, role: .stateMessage, isSecondary: true)
			}
		}
		.padding(.top, 4.0)
	}
}

/// "Strong Gap", "Strong Gap · 2 sides" or "Closed".
struct CoverageGapCapsule: View {

	let text: String

	var body: some View {
		Text(verbatim: text)
			.font(SummaryTextRole.footnote.font.weight(.semibold))
			.padding(.horizontal, 8.0)
			.padding(.vertical, 3.0)
			.background {
				Capsule(style: .continuous)
					.fill(SummaryPanelColors.cardFill)
			}
	}
}

// MARK: - Buttons

/// Search for This Story and, when it would help, Label Feeds….
private struct CoverageGapActionButtons: View {

	let model: CoverageGapPanelModel
	let detail: CoverageGapDetail

	var body: some View {
		VStack(spacing: 10.0) {
			if detail.searchHeadline != nil {
				SummarySecondaryButton(title: CoverageGapStrings.searchForThisStoryTitle) {
					model.searchForStory()
				}
			}
			if showsLabelFeeds {
				SummarySecondaryButton(title: CoverageGapStrings.labelFeedsTitle) {
					model.labelFeeds()
				}
			}
		}
	}

	/// When labels are what is missing: unlabelled sources, too few labelled ones, or a side that can't be tested.
	private var showsLabelFeeds: Bool {
		if !detail.unlabelledSources.isEmpty {
			return true
		}
		switch detail.status {
		case .tooFewLabelledSources, .sideNotTestable:
			return true
		case .locked, .tooEarly, .noGap, .gap:
			return false
		}
	}
}

// MARK: - More menu

/// Copy, Your Feeds by Side, Stories Settings… (design 8.2).
private struct CoverageGapMoreMenu: View {

	let model: CoverageGapPanelModel
	let symbolName: String

	var body: some View {
		Menu {
			copyButton
			feedsBySideButton
			Divider()
			settingsButton
		} label: {
			Image(systemName: symbolName)
		}
		.modifier(CoverageGapBorderlessMenu())
		.accessibilityLabel(Text(verbatim: StorySummaryStrings.moreTitle))
	}

	private var copyButton: some View {
		Button {
			model.copy()
		} label: {
			Label {
				Text(verbatim: CoverageGapStrings.copyTitle)
			} icon: {
				Image(systemName: "doc.on.doc")
			}
		}
		.disabled(model.copyText == nil)
	}

	private var feedsBySideButton: some View {
		Button {
			model.showFeedsBySide()
		} label: {
			Label {
				Text(verbatim: CoverageGapStrings.yourFeedsBySideMenuTitle)
			} icon: {
				Image(systemName: CoverageGapStrings.badgeSymbolName)
			}
		}
	}

	private var settingsButton: some View {
		Button {
			model.openSettings()
		} label: {
			Label {
				Text(verbatim: CoverageGapStrings.storiesSettingsTitle)
			} icon: {
				Image(systemName: "gearshape")
			}
		}
	}
}

/// On Mac a menu is a bordered pull-down button unless told otherwise.
private struct CoverageGapBorderlessMenu: ViewModifier {

	func body(content: Content) -> some View {
		#if os(macOS)
		content
			.menuStyle(.button)
			.buttonStyle(.borderless)
			.menuIndicator(.hidden)
			.fixedSize()
		#else
		content
		#endif
	}
}

// MARK: - Haptics

/// iPhone only: success when a comparison finishes, error when one fails.
private struct CoverageGapHaptics: ViewModifier {

	let model: CoverageGapPanelModel

	func body(content: Content) -> some View {
		#if os(macOS)
		content
		#else
		if UIDevice.current.userInterfaceIdiom == .phone {
			content
				.sensoryFeedback(.success, trigger: model.successCount)
				.sensoryFeedback(.error, trigger: model.failureCount)
		} else {
			content
		}
		#endif
	}
}
