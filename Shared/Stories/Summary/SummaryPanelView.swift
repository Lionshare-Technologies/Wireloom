//
//  SummaryPanelView.swift
//  Wireloom
//
//  The AI Summary panel (design 4): one view for the sheet on iPhone and
//  the popover on iPad and Mac. It holds the header, the Article | Story
//  switch when the story has two or more sources, and the state of the
//  scope in view. The container (the system's sheet or popover) supplies
//  the material; nothing here draws glass of its own. On iPad the popover
//  has an opaque background, so the article does not show through.
//

import SwiftUI
import StorySummarizer
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct SummaryPanelView: View {

	let model: SummaryPanelModel

	var body: some View {
		container
			.tint(SummaryPanelColors.accent)
			.modifier(SummaryHaptics(model: model))
	}
}

private extension SummaryPanelView {

	@ViewBuilder var container: some View {
		#if os(macOS)
		SummaryPopoverContainer(model: model)
		#else
		switch model.container {
		case .sheet:
			SummarySheetContainer(model: model)
		case .popover:
			SummaryPopoverContainer(model: model)
		}
		#endif
	}
}

// MARK: - Colours

/// The panel's colours that are not SwiftUI's own semantic styles.
@MainActor enum SummaryPanelColors {

	/// The app's accent colour.
	static var accent: Color {
		#if os(macOS)
		return Color.accentColor
		#else
		return Color(uiColor: Assets.Colors.primaryAccent)
		#endif
	}

	/// The fill of cards and notices.
	static var cardFill: Color {
		#if os(macOS)
		return Color(nsColor: NSColor.quaternarySystemFill)
		#else
		return Color(uiColor: UIColor.quaternarySystemFill)
		#endif
	}

	/// A lean position's colour, from the app's one definition of the five.
	static func lean(_ position: LeanScalePosition) -> Color {
		#if os(macOS)
		return Color(nsColor: position.color)
		#else
		return Color(uiColor: position.color)
		#endif
	}

	/// A side's colour: the colour of Left, Center or Right.
	static func side(_ coverageSide: CoverageSide) -> Color {
		switch coverageSide {
		case .left:
			lean(.left)
		case .center:
			lean(.center)
		case .right:
			lean(.right)
		}
	}
}

// MARK: - Sheet

#if os(iOS)
/// The sheet: an inline navigation title, then More and Close (design 4.1).
private struct SummarySheetContainer: View {

	let model: SummaryPanelModel

	var body: some View {
		NavigationStack {
			SummaryScrollingContent(model: model, contentHeight: nil)
				.navigationTitle(Text(verbatim: StorySummaryStrings.panelTitle))
				.navigationBarTitleDisplayMode(.inline)
				.toolbar {
					ToolbarItemGroup(placement: .topBarTrailing) {
						SummaryMoreMenu(model: model, symbolName: "ellipsis")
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

/// The popover: a header row, then the content, 400 points wide on Mac and
/// 440 on iPad, and as tall as the content between its minimum and maximum
/// (design 4).
private struct SummaryPopoverContainer: View {

	let model: SummaryPanelModel
	@State private var contentHeight: CGFloat = 0.0

	var body: some View {
		VStack(spacing: 0.0) {
			SummaryPopoverHeader(model: model)
			SummaryScrollingContent(model: model, contentHeight: $contentHeight)
		}
		.frame(width: SummaryPanelMetrics.popoverWidth, height: popoverHeight)
		.modifier(SummaryPopoverBackground())
		.onChange(of: popoverHeight, initial: true) { _, newHeight in
			model.popoverHeightHandler?(newHeight)
		}
		.modifier(SummaryPopoverCommands(model: model))
	}

	private var popoverHeight: CGFloat {
		SummaryPanelMetrics.popoverHeight(contentHeight: contentHeight, maximumHeight: model.popoverMaximumHeight)
	}
}

private struct SummaryPopoverHeader: View {

	let model: SummaryPanelModel

	var body: some View {
		HStack(spacing: 8.0) {
			Text(verbatim: StorySummaryStrings.panelTitle)
				.font(Font.headline)
				.accessibilityAddTraits(.isHeader)
			Spacer(minLength: 8.0)
			SummaryMoreMenu(model: model, symbolName: "ellipsis.circle")
				.foregroundStyle(Color.secondary)
		}
		.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
		.frame(height: SummaryPanelMetrics.popoverHeaderHeight)
	}
}

/// Escape closes the popover, and ⌘C with nothing selected copies the
/// summary (design 8). Mac only; on iPad the system handles Escape.
private struct SummaryPopoverCommands: ViewModifier {

	let model: SummaryPanelModel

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

/// The scrolling part. While a summary is written it stays on the newest
/// line unless the user has scrolled up (design 5.3).
private struct SummaryScrollingContent: View {

	let model: SummaryPanelModel
	/// Where the content's height is reported, for a popover that fits it.
	let contentHeight: Binding<CGFloat>?

	var body: some View {
		ScrollView {
			SummaryPanelContent(model: model)
				.onGeometryChange(for: CGFloat.self) { proxy in
					proxy.size.height
				} action: { newHeight in
					contentHeight?.wrappedValue = newHeight
				}
		}
		.defaultScrollAnchor(scrollAnchor)
	}

	private var scrollAnchor: UnitPoint {
		model.currentState.kind == .writing ? UnitPoint.bottom : UnitPoint.top
	}
}

private struct SummaryPanelContent: View {

	let model: SummaryPanelModel

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.blockSpacing) {
			if model.hasStoryScope {
				SummaryScopeSwitch(model: model)
			}
			if let warning = model.currentState.incompleteDataWarning {
				SummaryPanelLimitedTextCallout(model: model, warning: warning)
					.transition(AnyTransition.opacity)
			}
			SummaryStateView(model: model, state: model.currentState)
		}
		.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
		.padding(.bottom, SummaryPanelMetrics.bottomPadding)
		.frame(maxWidth: .infinity, alignment: .topLeading)
		.id(model.articleIdentity)
		.transition(AnyTransition.opacity)
	}
}

/// "Limited source text.", under the switch and above everything else, before
/// a summary and with one showing (Technotes/PrePublishDesign.md 1.1).
private struct SummaryPanelLimitedTextCallout: View {

	let model: SummaryPanelModel
	let warning: SummaryIncompleteDataWarning

	var body: some View {
		SummaryLimitedTextCallout(warning: warning, showsReaderViewTextButton: model.currentState.canOfferReaderViewText, actions: model.limitedTextActions)
	}
}

/// The Article | Story switch. Switching never starts anything.
private struct SummaryScopeSwitch: View {

	let model: SummaryPanelModel

	var body: some View {
		Picker(selection: selection) {
			ForEach(SummaryScope.allCases, id: \.self) { scope in
				Text(verbatim: StorySummaryStrings.scopeTitle(scope))
					.tag(scope)
			}
		} label: {
			Text(verbatim: StorySummaryStrings.scopeAccessibilityLabel)
		}
		.pickerStyle(.segmented)
		.labelsHidden()
		.frame(maxWidth: .infinity)
		.accessibilityLabel(Text(verbatim: StorySummaryStrings.scopeAccessibilityLabel))
	}

	private var selection: Binding<SummaryScope> {
		Binding {
			model.scope
		} set: { newScope in
			model.select(newScope)
		}
	}
}

/// The state of the scope in view, each in its own view (design 5).
private struct SummaryStateView: View {

	let model: SummaryPanelModel
	let state: SummaryScopeState

	var body: some View {
		switch state {
		case .disabled, .checking:
			SummaryCheckingView()
				.transition(AnyTransition.opacity)
		case .idle(let idle):
			SummaryIdleView(model: model, idle: idle)
				.transition(AnyTransition.opacity)
		case .reading(let reading):
			SummaryReadingView(model: model, reading: reading)
				.transition(AnyTransition.opacity)
		case .writing(let writing):
			SummaryWritingView(model: model, writing: writing)
				.transition(AnyTransition.opacity)
		case .done(let display):
			SummaryDoneView(model: model, display: display)
				.transition(AnyTransition.opacity)
		case .failed(let failure):
			SummaryFailureView(model: model, failure: failure)
				.transition(AnyTransition.opacity)
		}
	}
}

/// Shown for the moment the stored summary is looked up: nothing.
private struct SummaryCheckingView: View {

	var body: some View {
		Color.clear
			.frame(height: 1.0)
			.accessibilityHidden(true)
	}
}

// MARK: - More menu

/// Summarize Again, Copy Summary, Share Summary…, Stories Settings… (design 4.1).
struct SummaryMoreMenu: View {

	let model: SummaryPanelModel
	let symbolName: String

	var body: some View {
		Menu {
			if model.canSummarizeAgain {
				summarizeAgainButton
			}
			copyButton
			shareButton
			Divider()
			settingsButton
		} label: {
			Image(systemName: symbolName)
		}
		.modifier(SummaryBorderlessMenu())
		.accessibilityLabel(Text(verbatim: StorySummaryStrings.moreTitle))
	}
}

private extension SummaryMoreMenu {

	var summarizeAgainButton: some View {
		Button {
			model.summarizeAgain()
		} label: {
			SummaryMenuLabel(title: StorySummaryStrings.summarizeAgainTitle, symbolName: "arrow.clockwise")
		}
	}

	var copyButton: some View {
		Button {
			model.copySummary()
		} label: {
			SummaryMenuLabel(title: StorySummaryStrings.copySummaryTitle, symbolName: "doc.on.doc")
		}
		.disabled(model.copyText == nil)
	}

	@ViewBuilder var shareButton: some View {
		if let shareText = model.shareText {
			ShareLink(item: shareText) {
				SummaryMenuLabel(title: StorySummaryStrings.shareSummaryTitle, symbolName: "square.and.arrow.up")
			}
		} else {
			Button {
			} label: {
				SummaryMenuLabel(title: StorySummaryStrings.shareSummaryTitle, symbolName: "square.and.arrow.up")
			}
			.disabled(true)
		}
	}

	var settingsButton: some View {
		Button {
			model.openSettings()
		} label: {
			SummaryMenuLabel(title: StorySummaryStrings.storiesSettingsTitle, symbolName: "gearshape")
		}
	}
}

private struct SummaryMenuLabel: View {

	let title: String
	let symbolName: String

	var body: some View {
		Label {
			Text(verbatim: title)
		} icon: {
			Image(systemName: symbolName)
		}
	}
}

/// On Mac a menu is a bordered pull-down button unless told otherwise.
private struct SummaryBorderlessMenu: ViewModifier {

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

/// iPhone only: success when a summary finishes, error when one fails,
/// selection on Stop (design 7).
private struct SummaryHaptics: ViewModifier {

	let model: SummaryPanelModel

	func body(content: Content) -> some View {
		#if os(macOS)
		content
		#else
		if UIDevice.current.userInterfaceIdiom == .phone {
			content
				.sensoryFeedback(.success, trigger: model.successCount)
				.sensoryFeedback(.error, trigger: model.failureCount)
				.sensoryFeedback(.selection, trigger: model.stopCount)
		} else {
			content
		}
		#endif
	}
}
