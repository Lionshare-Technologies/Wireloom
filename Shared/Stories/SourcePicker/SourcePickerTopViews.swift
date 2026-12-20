//
//  SourcePickerTopViews.swift
//  Wireloom
//
//  What sits above the source picker's list (Technotes/PrePublishDesign.md
//  3.1, items 1 to 4, and 6.4): the onboarding header with its question
//  mark, the search field, the balance strip with its status symbol, the
//  Side and Feed Text filters, and the category chips.
//

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import StoryKit

/// The header (onboarding only), search, the balance strip, the filters and the chips.
struct SourcePickerTopContent: View {

	let mode: SourcePickerMode
	@Bindable var model: SourceSelectionModel
	let state: SourcePickerState

	var body: some View {
		VStack(spacing: 0.0) {
			if showsHeader {
				SourcePickerHeader(state: state)
			}
			searchField
			SourcePickerBalanceStrip(model: model)
				.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
				.padding(.bottom, SourcePickerMetrics.blockSpacing)
			SourcePickerFilterRow(model: model)
				.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
				.padding(.bottom, SourcePickerMetrics.filterSpacing)
			SourcePickerCategoryChips(model: model)
				.padding(.bottom, SourcePickerMetrics.chipsBottomPadding)
		}
	}

	private var isSearching: Bool {
		!model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
	}

	/// On iPhone and iPad the header makes room for results while there is search text.
	private var showsHeader: Bool {
		#if os(macOS)
		return mode == .onboarding
		#else
		return mode == .onboarding && !isSearching
		#endif
	}

	private var searchField: some View {
		SourcePickerSearchField(text: $model.searchText)
			.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
			.padding(.top, showsHeader ? 0.0 : searchTopPadding)
			.padding(.bottom, SourcePickerMetrics.blockSpacing)
	}

	/// With no header above it, the field needs its own room at the top in onboarding.
	private var searchTopPadding: CGFloat {
		mode == .onboarding ? SourcePickerMetrics.blockSpacing : 0.0
	}
}

// MARK: - Header

/// "Choose Your Sources", the question mark that explains lean labels, and the introduction.
private struct SourcePickerHeader: View {

	@Bindable var state: SourcePickerState

	var body: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			HStack(alignment: .center, spacing: 8.0) {
				Text(verbatim: SourceCatalogStrings.chooseYourSourcesTitle)
					.font(SourcePickerMetrics.titleFont)
					.fixedSize(horizontal: false, vertical: true)
					.accessibilityAddTraits(.isHeader)
					.storyIntroductionTitleFocus(once: $state.wasTitleFocused)
				Spacer(minLength: 0.0)
				helpButton
					.popover(isPresented: $state.isShowingLeanExplanation) {
						SourcePickerLeanExplanation()
					}
			}
			Text(verbatim: SourceCatalogStrings.introduction)
				.font(SourcePickerMetrics.introductionFont)
				.foregroundStyle(.secondary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.padding(.horizontal, SourcePickerMetrics.headerHorizontalPadding)
		.padding(.top, SourcePickerMetrics.headerTopPadding)
		.padding(.bottom, SourcePickerMetrics.blockSpacing)
	}

	#if os(macOS)
	private var helpButton: some View {
		HelpLink {
			state.isShowingLeanExplanation = true
		}
		.accessibilityLabel(Text(verbatim: SourceCatalogStrings.aboutLeanLabelsAccessibilityLabel))
	}
	#else
	private var helpButton: some View {
		Button {
			state.isShowingLeanExplanation = true
		} label: {
			Image(systemName: "questionmark")
				.font(Font.system(size: 15.0, weight: .semibold))
				.frame(width: SourcePickerMetrics.helpButtonSize, height: SourcePickerMetrics.helpButtonSize)
				.background(Circle().fill(SourcePickerColors.fill))
				.frame(minWidth: 44.0, minHeight: 44.0)
				.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.foregroundStyle(.tint)
		.accessibilityLabel(Text(verbatim: SourceCatalogStrings.aboutLeanLabelsAccessibilityLabel))
	}
	#endif
}

/// The introduction's own explanation of lean labels, in a popover.
private struct SourcePickerLeanExplanation: View {

	var body: some View {
		StoryIntroductionPointView(point: StoryIntroduction.leanLabelsPoint)
			.padding(16.0)
			.frame(idealWidth: 320.0, maxWidth: 360.0)
			.presentationCompactAdaptation(.popover)
	}
}

// MARK: - Search

#if os(macOS)
/// The system search field.
private struct SourcePickerSearchField: NSViewRepresentable {

	@Binding var text: String

	func makeCoordinator() -> Coordinator {
		Coordinator(text: $text)
	}

	func makeNSView(context: Context) -> NSSearchField {
		let searchField = NSSearchField(frame: NSRect.zero)
		searchField.placeholderString = SourceCatalogStrings.searchPrompt
		searchField.controlSize = .large
		searchField.sendsSearchStringImmediately = true
		searchField.delegate = context.coordinator
		searchField.stringValue = text
		return searchField
	}

	func updateNSView(_ nsView: NSSearchField, context: Context) {
		context.coordinator.text = $text
		if nsView.stringValue != text {
			nsView.stringValue = text
		}
	}

	@MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {

		var text: Binding<String>

		init(text: Binding<String>) {
			self.text = text
		}

		func controlTextDidChange(_ obj: Notification) {
			guard let searchField = obj.object as? NSSearchField else {
				return
			}
			text.wrappedValue = searchField.stringValue
		}
	}
}
#else
/// A search field in the system's shape and fill, in the content as drawn in frames 3a and 3g.
private struct SourcePickerSearchField: View {

	@Binding var text: String

	var body: some View {
		HStack(spacing: 6.0) {
			Image(systemName: "magnifyingglass")
				.foregroundStyle(.secondary)
				.accessibilityHidden(true)
			TextField(text: $text, prompt: Text(verbatim: SourceCatalogStrings.searchPrompt)) {
				Text(verbatim: SourceCatalogStrings.searchPrompt)
			}
			.textInputAutocapitalization(.never)
			.autocorrectionDisabled()
			.submitLabel(.search)
			if !text.isEmpty {
				clearButton
			}
		}
		.padding(.horizontal, 12.0)
		.padding(.vertical, 6.0)
		.frame(minHeight: SourcePickerMetrics.searchFieldHeight)
		.background(Capsule(style: .continuous).fill(SourcePickerColors.fill))
	}

	private var clearButton: some View {
		Button {
			text = ""
		} label: {
			Image(systemName: "xmark.circle.fill")
				.foregroundStyle(.secondary)
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text(verbatim: SourceCatalogStrings.clearSearchAccessibilityLabel))
	}
}
#endif

// MARK: - Balance strip

/// The coverage bar of the selection plus the feeds already followed, the
/// counts by side, what the selection is enough for in words, and the same
/// as a symbol at the trailing edge. VoiceOver reads it as one element; the
/// sentence comes from the symbol's label.
private struct SourcePickerBalanceStrip: View {

	let model: SourceSelectionModel

	var body: some View {
		HStack(alignment: .center, spacing: SourcePickerMetrics.statusSymbolSpacing) {
			SourcePickerBalanceSummary(mix: model.coverageOfSelection, statusText: model.statusText)
				.frame(maxWidth: .infinity, alignment: .leading)
			SourcePickerStatusSymbol(readiness: model.readiness, label: model.statusText)
		}
		.accessibilityElement(children: .combine)
	}
}

/// What the selection plus the feeds already followed is enough for: a red
/// cross, a yellow warning triangle or a green checkmark. The shape differs
/// with the colour, and the line under the strip says the same in words.
private struct SourcePickerStatusSymbol: View {

	let readiness: SourceSelectionReadiness
	let label: String

	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@ScaledMetric(relativeTo: .body) private var size: CGFloat = SourcePickerMetrics.statusSymbolSize

	var body: some View {
		ZStack {
			Image(systemName: symbolName)
				.resizable()
				.scaledToFit()
				.foregroundStyle(color)
				.id(readiness)
				.transition(.opacity)
		}
		.frame(width: size, height: size)
		.animation(reduceMotion ? nil : Animation.default, value: readiness)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: label))
	}

	private var symbolName: String {
		switch readiness {
		case .notEnoughForStories:
			"xmark.circle.fill"
		case .storiesOnly:
			"exclamationmark.triangle.fill"
		case .storiesAndCoverageGaps:
			"checkmark.circle.fill"
		}
	}

	private var color: Color {
		switch readiness {
		case .notEnoughForStories:
			Color.red
		case .storiesOnly:
			Color.yellow
		case .storiesAndCoverageGaps:
			Color.green
		}
	}
}

/// The bar, "3 Left · 1 Center · 0 Right", and what the selection is enough for.
private struct SourcePickerBalanceSummary: View {

	let mix: CoverageGapFeedMix
	let statusText: String

	var body: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			bar
			VStack(alignment: .leading, spacing: 1.0) {
				Text(verbatim: countsLine)
					.fixedSize(horizontal: false, vertical: true)
				Text(verbatim: statusText)
					.fixedSize(horizontal: false, vertical: true)
					.accessibilityHidden(true)
			}
			.font(SourcePickerMetrics.balanceFont)
			.foregroundStyle(.secondary)
		}
	}

	@ViewBuilder private var bar: some View {
		let segments = Self.segments(for: mix)
		if segments.isEmpty {
			Capsule(style: .continuous)
				.fill(SourcePickerColors.fill)
				.frame(maxWidth: .infinity)
				.frame(height: SourcePickerMetrics.balanceBarHeight)
				.accessibilityHidden(true)
		} else {
			SourcePickerCoverageBar(segments: segments)
				.frame(maxWidth: .infinity)
				.frame(height: SourcePickerMetrics.balanceBarHeight)
				.accessibilityHidden(true)
		}
	}

	private var countsLine: String {
		SourceCatalogStrings.sideCountsLine(left: mix.count(for: .left), center: mix.count(for: .center), right: mix.count(for: .right))
	}

	/// One segment per position that has feeds, Left to Right, then the feeds with no label.
	private static func segments(for mix: CoverageGapFeedMix) -> [CoverageBarSegment] {
		var segments = [CoverageBarSegment]()
		for position in LeanScalePosition.allCases {
			let count = mix.count(forPositionID: position.positionID)
			if count > 0 {
				segments.append(CoverageBarSegment(kind: .position(position), count: count))
			}
		}
		if mix.unlabelledCount > 0 {
			segments.append(CoverageBarSegment(kind: .unlabelled, count: mix.unlabelledCount))
		}
		return segments
	}
}

// The app's coverage bar, at whatever size it is given.
#if os(macOS)
private struct SourcePickerCoverageBar: NSViewRepresentable {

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
private struct SourcePickerCoverageBar: UIViewRepresentable {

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

// MARK: - Filters

/// The Side and Feed Text menus, side by side at the leading edge. On
/// iPhone and iPad they go one above the other at the accessibility text
/// sizes, and whenever the two do not fit the width, so neither title is cut short.
private struct SourcePickerFilterRow: View {

	@Bindable var model: SourceSelectionModel

	#if os(iOS)
	@Environment(\.dynamicTypeSize) private var dynamicTypeSize
	#endif

	var body: some View {
		layout
			.frame(maxWidth: .infinity, alignment: .leading)
	}

	#if os(macOS)
	private var layout: some View {
		sideBySide
	}
	#else
	@ViewBuilder private var layout: some View {
		if dynamicTypeSize.isAccessibilitySize {
			stacked
		} else {
			ViewThatFits(in: .horizontal) {
				sideBySide
				stacked
			}
		}
	}

	private var stacked: some View {
		VStack(alignment: .leading, spacing: SourcePickerMetrics.filterSpacing) {
			sideMenu
			textLevelMenu
		}
	}
	#endif

	private var sideBySide: some View {
		HStack(spacing: SourcePickerMetrics.filterSpacing) {
			sideMenu
			textLevelMenu
		}
	}

	private var sideMenu: some View {
		SourcePickerFilterMenu(title: SourceCatalogStrings.sideFilterButtonTitle(model.sideFilter), isActive: model.sideFilter != .all) {
			sidePicker
		}
	}

	private var textLevelMenu: some View {
		SourcePickerFilterMenu(title: SourceCatalogStrings.textLevelFilterButtonTitle(model.textLevelFilter), isActive: model.textLevelFilter != .any) {
			textLevelPicker
		}
	}

	private var sidePicker: some View {
		Picker(selection: $model.sideFilter) {
			ForEach(SourceSideFilter.allCases, id: \.self) { filter in
				Text(verbatim: filter.name)
					.tag(filter)
			}
		} label: {
			Text(verbatim: SourceCatalogStrings.sideFilterTitle)
		}
		.pickerStyle(.inline)
		.labelsHidden()
	}

	private var textLevelPicker: some View {
		Picker(selection: $model.textLevelFilter) {
			ForEach(SourceTextLevelFilter.allCases, id: \.self) { filter in
				Text(verbatim: filter.name)
					.tag(filter)
			}
		} label: {
			Text(verbatim: SourceCatalogStrings.textLevelFilterTitle)
		}
		.pickerStyle(.inline)
		.labelsHidden()
	}
}

/// A menu button titled with its current choice ("Side: Left"), whose menu
/// has a checkmark on that choice. With a choice other than the default it
/// is filled with the accent colour, like a chosen chip. On iPhone and iPad
/// it is a capsule like the chips, with a small chevron; on Mac, a small
/// pull-down button.
private struct SourcePickerFilterMenu<Choices: View>: View {

	let title: String
	let isActive: Bool
	let choices: Choices

	init(title: String, isActive: Bool, @ViewBuilder choices: () -> Choices) {
		self.title = title
		self.isActive = isActive
		self.choices = choices()
	}

	var body: some View {
		#if os(macOS)
		Menu {
			choices
		} label: {
			Text(verbatim: title)
		}
		.menuStyle(.button)
		.modifier(SourcePickerFilterMenuProminence(isActive: isActive))
		.controlSize(.small)
		.fixedSize()
		#else
		Menu {
			choices
		} label: {
			capsuleLabel
		}
		#endif
	}

	#if os(iOS)
	private var capsuleLabel: some View {
		HStack(spacing: 4.0) {
			Text(verbatim: title)
			Image(systemName: "chevron.down")
				.imageScale(.small)
				.accessibilityHidden(true)
		}
		.font(SourcePickerMetrics.chipFont)
		.foregroundStyle(isActive ? Color.white : Color.primary)
		.padding(.horizontal, SourcePickerMetrics.chipHorizontalPadding)
		.frame(minHeight: SourcePickerMetrics.chipHeight)
		.background(Capsule(style: .continuous).fill(fillStyle))
		.contentShape(Capsule(style: .continuous))
	}

	private var fillStyle: AnyShapeStyle {
		isActive ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(SourcePickerColors.fill)
	}
	#endif
}

#if os(macOS)
/// The accent fill for a filter with a choice other than its default.
private struct SourcePickerFilterMenuProminence: ViewModifier {

	let isActive: Bool

	func body(content: Content) -> some View {
		if isActive {
			content
				.buttonStyle(.borderedProminent)
		} else {
			content
				.buttonStyle(.bordered)
		}
	}
}
#endif

// MARK: - Category chips

/// All, then each category: one row that scrolls sideways. One is chosen at a time.
private struct SourcePickerCategoryChips: View {

	let model: SourceSelectionModel

	var body: some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: SourcePickerMetrics.chipSpacing) {
				SourcePickerChip(title: SourceCatalogStrings.allCategoriesTitle, isSelected: model.categoryFilter == nil) {
					model.categoryFilter = nil
				}
				ForEach(SourceCatalogCategory.allCases) { category in
					SourcePickerChip(title: category.name, isSelected: model.categoryFilter == category) {
						model.categoryFilter = category
					}
				}
			}
			.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
		}
	}
}

/// A capsule button, filled with the accent colour when chosen.
private struct SourcePickerChip: View {

	let title: String
	let isSelected: Bool
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Text(verbatim: title)
				.font(SourcePickerMetrics.chipFont)
				.foregroundStyle(isSelected ? Color.white : Color.primary)
				.padding(.horizontal, SourcePickerMetrics.chipHorizontalPadding)
				.frame(minHeight: SourcePickerMetrics.chipHeight)
				.background(Capsule(style: .continuous).fill(fillStyle))
				.contentShape(Capsule(style: .continuous))
		}
		.buttonStyle(.plain)
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}

	private var fillStyle: AnyShapeStyle {
		isSelected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(SourcePickerColors.fill)
	}
}
