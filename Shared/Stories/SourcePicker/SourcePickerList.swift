//
//  SourcePickerList.swift
//  Wireloom
//
//  The source picker's list (Technotes/PrePublishDesign.md 3.1, item 5):
//  sources grouped under pinned category headers, 60 points a row, each
//  with its selection circle, letter tile, name, lean and text level, and
//  the button that shows its other feeds. On Mac the arrow keys walk the
//  rows and Space toggles the one they are on.
//

import SwiftUI

struct SourcePickerList: View {

	let mode: SourcePickerMode
	let model: SourceSelectionModel
	let state: SourcePickerState
	/// True when the header, search, balance strip and chips scroll with the
	/// list, because there is too little room to keep them above it.
	let includesTopContent: Bool

	#if os(macOS)
	@FocusState private var isFocused: Bool
	@Environment(\.layoutDirection) private var layoutDirection
	#endif

	var body: some View {
		#if os(macOS)
		ScrollViewReader { proxy in
			scrollView
				.focusable(true, interactions: .edit)
				.focused($isFocused)
				.focusEffectDisabled()
				.onMoveCommand { direction in
					move(direction, proxy: proxy)
				}
				.onKeyPress(.space) {
					toggleHighlightedRow()
				}
				.onChange(of: isFocused) {
					focusDidChange()
				}
				.onChange(of: state.listFocusRequestCount) {
					isFocused = true
				}
				.background(SourcePickerColors.listBackground)
				.clipShape(RoundedRectangle(cornerRadius: SourcePickerMetrics.listCornerRadius, style: .continuous))
				.overlay {
					listBorder
				}
				.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
		}
		#else
		scrollView
			.scrollDismissesKeyboard(.interactively)
		#endif
	}
}

private extension SourcePickerList {

	var scrollView: some View {
		ScrollView {
			LazyVStack(alignment: .leading, spacing: 0.0, pinnedViews: [.sectionHeaders]) {
				if includesTopContent {
					SourcePickerTopContent(mode: mode, model: model, state: state)
				}
				listContent
			}
		}
		.overlay {
			if showsCenteredEmptyResult {
				SourcePickerEmptyResult(model: model)
			}
		}
		.disabled(model.isSubscribing)
		.opacity(model.isSubscribing ? 0.4 : 1.0)
	}

	@ViewBuilder var listContent: some View {
		let sections = visibleSections
		if sections.isEmpty {
			emptyContent
		} else {
			ForEach(sections) { section in
				Section {
					SourcePickerSectionRows(section: section, model: model, state: state)
				} header: {
					SourcePickerSectionHeader(title: section.category.name)
				}
			}
		}
	}

	/// The filters and search leave nothing, and what is above the list
	/// scrolls with it: "No sources match." goes under that, in the list.
	/// An empty catalog shows nothing at all.
	@ViewBuilder var emptyContent: some View {
		if model.hasActiveFilters && includesTopContent {
			SourcePickerEmptyResult(model: model)
				.padding(.top, 32.0)
		}
	}

	/// The filters and search leave nothing, and the list has its area to
	/// itself: "No sources match." goes in the middle of it.
	var showsCenteredEmptyResult: Bool {
		model.hasActiveFilters && !includesTopContent && visibleSections.isEmpty
	}

	/// The sections the model's filters and search leave.
	var visibleSections: [SourceSelectionModel.CategorySection] {
		model.categories
	}
}

// MARK: - Empty result

/// "No sources match." and Clear Filters, which resets the category, side,
/// feed text and search.
private struct SourcePickerEmptyResult: View {

	let model: SourceSelectionModel

	var body: some View {
		VStack(spacing: 12.0) {
			Text(verbatim: SourceCatalogStrings.noSourcesMatch)
				.foregroundStyle(.secondary)
				.multilineTextAlignment(.center)
				.fixedSize(horizontal: false, vertical: true)
			Button {
				model.clearFilters()
			} label: {
				Text(verbatim: SourceCatalogStrings.clearFiltersTitle)
			}
			.buttonStyle(.bordered)
		}
		.frame(maxWidth: .infinity)
		.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
	}
}

// MARK: - Keyboard (Mac)

#if os(macOS)
private extension SourcePickerList {

	var listBorder: some View {
		RoundedRectangle(cornerRadius: SourcePickerMetrics.listCornerRadius, style: .continuous)
			.strokeBorder(SourcePickerColors.separator, lineWidth: 1.0)
	}

	/// The rows in the order they are shown.
	var rowReferences: [SourcePickerRowReference] {
		var rows = [SourcePickerRowReference]()
		for section in visibleSections {
			for item in section.items {
				rows.append(.source(item))
				if state.isExpanded(item) && !item.isAlreadySubscribed {
					for feed in item.otherFeeds {
						rows.append(.feed(feed, item))
					}
				}
			}
		}
		return rows
	}

	var highlightedRow: SourcePickerRowReference? {
		guard let highlightedRowID = state.highlightedRowID else {
			return nil
		}
		return rowReferences.first { $0.id == highlightedRowID }
	}

	func focusDidChange() {
		state.isListFocused = isFocused
		if isFocused && highlightedRow == nil {
			state.highlightedRowID = rowReferences.first?.id
		}
	}

	/// Up and down move the highlight. The arrow that points the way the
	/// text reads shows a source's other feeds, and the opposite one hides them.
	func move(_ direction: MoveCommandDirection, proxy: ScrollViewProxy) {
		if direction == .up {
			moveHighlight(by: -1, proxy: proxy)
		} else if direction == .down {
			moveHighlight(by: 1, proxy: proxy)
		} else if direction == .left {
			setHighlightedSourceExpanded(layoutDirection == .rightToLeft)
		} else if direction == .right {
			setHighlightedSourceExpanded(layoutDirection == .leftToRight)
		}
	}

	func moveHighlight(by offset: Int, proxy: ScrollViewProxy) {
		let rows = rowReferences
		guard !rows.isEmpty else {
			return
		}
		var newIndex = 0
		if let currentIndex = rows.firstIndex(where: { $0.id == state.highlightedRowID }) {
			newIndex = min(max(currentIndex + offset, 0), rows.count - 1)
		}
		let rowID = rows[newIndex].id
		state.highlightedRowID = rowID
		proxy.scrollTo(rowID)
	}

	func setHighlightedSourceExpanded(_ isExpanded: Bool) {
		guard case .source(let item) = highlightedRow, !item.otherFeeds.isEmpty, !item.isAlreadySubscribed else {
			return
		}
		state.setExpanded(isExpanded, for: item)
	}

	func toggleHighlightedRow() -> KeyPress.Result {
		guard let highlightedRow else {
			return .ignored
		}
		switch highlightedRow {
		case .source(let item):
			model.toggleSelection(of: item)
		case .feed(let feed, let item):
			model.toggleSelection(of: feed, of: item)
		}
		return .handled
	}
}
#endif

// MARK: - Sections

/// A category's name, pinned to the top of the list while its sources are showing.
private struct SourcePickerSectionHeader: View {

	let title: String

	var body: some View {
		Text(verbatim: title)
			.font(SourcePickerMetrics.sectionHeaderFont)
			.foregroundStyle(.secondary)
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(.leading, SourcePickerMetrics.sectionHeaderLeadingPadding)
			.padding(.top, SourcePickerMetrics.sectionHeaderTopPadding)
			.padding(.bottom, SourcePickerMetrics.sectionHeaderBottomPadding)
			.background(SourcePickerColors.listBackground)
			.accessibilityAddTraits(.isHeader)
	}
}

private struct SourcePickerSectionRows: View {

	let section: SourceSelectionModel.CategorySection
	let model: SourceSelectionModel
	let state: SourcePickerState

	var body: some View {
		ForEach(section.items) { item in
			SourcePickerSourceGroup(item: item, showsSeparator: item.id != firstItemID, model: model, state: state)
		}
	}

	private var firstItemID: String? {
		section.items.first?.id
	}
}

/// A source's row and, when it is expanded, a row for each of its other feeds.
private struct SourcePickerSourceGroup: View {

	let item: SourceSelectionModel.SourceItem
	let showsSeparator: Bool
	let model: SourceSelectionModel
	let state: SourcePickerState

	var body: some View {
		VStack(spacing: 0.0) {
			SourcePickerSourceRow(item: item, showsSeparator: showsSeparator, model: model, state: state)
			if state.isExpanded(item) && !item.isAlreadySubscribed {
				ForEach(item.otherFeeds) { feed in
					SourcePickerFeedRow(feed: feed, item: item, model: model, state: state)
				}
			}
		}
	}
}

// MARK: - Rows

/// The selection circle, the letter tile, the name with its lean and text
/// level, and at the trailing edge "Subscribed" or the button for the
/// source's other feeds. Everything but that button toggles the selection.
private struct SourcePickerSourceRow: View {

	let item: SourceSelectionModel.SourceItem
	let showsSeparator: Bool
	let model: SourceSelectionModel
	let state: SourcePickerState

	var body: some View {
		HStack(spacing: SourcePickerMetrics.rowSpacing) {
			selectButton
			trailingContent
		}
		.padding(.leading, SourcePickerMetrics.rowLeadingPadding)
		.padding(.trailing, SourcePickerMetrics.rowTrailingPadding)
		.frame(minHeight: SourcePickerMetrics.rowMinimumHeight)
		.modifier(SourcePickerRowChrome(rowID: rowID, showsSeparator: showsSeparator, state: state))
	}

	private var rowID: String {
		SourcePickerRowReference.rowID(for: item)
	}

	private var isSelected: Bool {
		model.isSelected(item)
	}

	private var isExpanded: Bool {
		state.isExpanded(item)
	}

	private var leanName: String {
		item.suggestedLean?.name ?? SourceCatalogStrings.unlabelledTitle
	}

	private var selectButton: some View {
		Button {
			state.rowWasActivated(rowID)
			model.toggleSelection(of: item)
		} label: {
			selectLabel
		}
		.buttonStyle(SourcePickerRowButtonStyle())
		.disabled(item.isAlreadySubscribed)
		.accessibilityLabel(Text(verbatim: SourceCatalogStrings.rowAccessibilityLabel(name: item.name, lean: leanName, textLevel: item.textLevel.name)))
		.accessibilityValue(Text(verbatim: item.isAlreadySubscribed ? SourceCatalogStrings.subscribedBadge : ""))
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}

	private var selectLabel: some View {
		HStack(spacing: SourcePickerMetrics.rowSpacing) {
			SourcePickerSelectionMark(isOn: isSelected || item.isAlreadySubscribed, isSubscribed: item.isAlreadySubscribed, size: SourcePickerMetrics.selectionCircleSize)
			SourcePickerLetterTile(name: item.name)
			SourcePickerSourceText(name: item.name, lean: item.suggestedLean, detail: SourceCatalogStrings.rowDetail(lean: leanName, textLevel: item.textLevel.name))
			Spacer(minLength: 0.0)
		}
		.padding(.vertical, 8.0)
		.frame(maxHeight: .infinity)
		.contentShape(Rectangle())
		.opacity(item.isAlreadySubscribed ? 0.5 : 1.0)
	}

	@ViewBuilder private var trailingContent: some View {
		if item.isAlreadySubscribed {
			Text(verbatim: SourceCatalogStrings.subscribedBadge)
				.font(SourcePickerMetrics.subscribedFont)
				.foregroundStyle(.secondary)
				.accessibilityHidden(true)
		} else if !item.otherFeeds.isEmpty {
			expandButton
		}
	}

	private var expandButton: some View {
		Button {
			state.setExpanded(!isExpanded, for: item)
		} label: {
			Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
				.font(Font.system(size: 12.0, weight: .bold))
				.foregroundStyle(.secondary)
				.frame(width: SourcePickerMetrics.expandButtonSize, height: SourcePickerMetrics.expandButtonSize)
				.background(Circle().fill(SourcePickerColors.lightFill))
				.frame(minWidth: SourcePickerMetrics.expandButtonHitSize, minHeight: SourcePickerMetrics.expandButtonHitSize)
				.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text(verbatim: expandAccessibilityLabel))
	}

	private var expandAccessibilityLabel: String {
		if isExpanded {
			return SourceCatalogStrings.hideMoreFeedsAccessibilityLabel(sourceName: item.name)
		}
		return SourceCatalogStrings.showMoreFeedsAccessibilityLabel(sourceName: item.name)
	}
}

/// One of a source's other feeds, indented under it, with its own selection circle.
private struct SourcePickerFeedRow: View {

	let feed: SourceCatalogFeed
	let item: SourceSelectionModel.SourceItem
	let model: SourceSelectionModel
	let state: SourcePickerState

	var body: some View {
		Button {
			state.rowWasActivated(rowID)
			model.toggleSelection(of: feed, of: item)
		} label: {
			label
		}
		.buttonStyle(SourcePickerRowButtonStyle())
		.accessibilityLabel(Text(verbatim: SourceCatalogStrings.feedName(sourceName: item.name, feedTitle: feed.title)))
		.accessibilityAddTraits(isSelected ? .isSelected : [])
		.padding(.leading, SourcePickerMetrics.feedRowLeadingPadding)
		.padding(.trailing, SourcePickerMetrics.rowTrailingPadding)
		.frame(minHeight: SourcePickerMetrics.feedRowMinimumHeight)
		.modifier(SourcePickerRowChrome(rowID: rowID, showsSeparator: true, state: state))
	}

	private var rowID: String {
		SourcePickerRowReference.rowID(for: feed)
	}

	private var isSelected: Bool {
		model.isSelected(feed)
	}

	private var label: some View {
		HStack(spacing: SourcePickerMetrics.rowSpacing) {
			SourcePickerSelectionMark(isOn: isSelected, isSubscribed: false, size: SourcePickerMetrics.feedSelectionCircleSize)
			Text(verbatim: feed.title)
				.font(SourcePickerMetrics.nameFont)
				.foregroundStyle(Color.primary)
			Spacer(minLength: 0.0)
		}
		.padding(.vertical, 6.0)
		.frame(maxHeight: .infinity)
		.contentShape(Rectangle())
	}
}

// MARK: - Row parts

/// What every row has: the separator above it, the keyboard's highlight on
/// Mac, and the identifier the list scrolls to.
private struct SourcePickerRowChrome: ViewModifier {

	let rowID: String
	let showsSeparator: Bool
	let state: SourcePickerState

	func body(content: Content) -> some View {
		content
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(highlightColor)
			.overlay(alignment: .top) {
				if showsSeparator {
					Divider()
						.padding(.leading, SourcePickerMetrics.separatorLeadingInset)
				}
			}
			.id(rowID)
	}

	private var highlightColor: Color {
		#if os(macOS)
		if state.isListFocused && state.highlightedRowID == rowID {
			return SourcePickerColors.keyboardHighlight
		}
		#endif
		return Color.clear
	}
}

/// Draws the row as it is; a press dims it a little.
private struct SourcePickerRowButtonStyle: ButtonStyle {

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.opacity(configuration.isPressed ? 0.6 : 1.0)
	}
}

/// `circle`, or `checkmark.circle.fill` in the accent colour. For a source
/// already followed, the checkmark is in the secondary colour.
private struct SourcePickerSelectionMark: View {

	let isOn: Bool
	let isSubscribed: Bool
	let size: CGFloat

	var body: some View {
		Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
			.resizable()
			.scaledToFit()
			.frame(width: size, height: size)
			.foregroundStyle(style)
			.accessibilityHidden(true)
	}

	private var style: AnyShapeStyle {
		if isSubscribed {
			return AnyShapeStyle(HierarchicalShapeStyle.secondary)
		}
		if isOn {
			return AnyShapeStyle(TintShapeStyle())
		}
		return AnyShapeStyle(HierarchicalShapeStyle.tertiary)
	}
}

/// The site's icon: the first letter of its name on the secondary fill.
private struct SourcePickerLetterTile: View {

	let name: String

	private static let cornerRadiusRatio: CGFloat = 0.24
	private static let letterSizeRatio: CGFloat = 0.5

	var body: some View {
		RoundedRectangle(cornerRadius: SourcePickerMetrics.tileSize * Self.cornerRadiusRatio, style: .continuous)
			.fill(SourcePickerColors.fill)
			.frame(width: SourcePickerMetrics.tileSize, height: SourcePickerMetrics.tileSize)
			.overlay {
				Text(verbatim: letter)
					.font(Font.system(size: SourcePickerMetrics.tileSize * Self.letterSizeRatio, weight: .bold))
					.foregroundStyle(.secondary)
			}
			.accessibilityHidden(true)
	}

	private var letter: String {
		guard let first = name.first else {
			return ""
		}
		return String(first).uppercased()
	}
}

/// The name, and under it the lean dot with "Lean Left · Full text".
private struct SourcePickerSourceText: View {

	let name: String
	let lean: LeanScalePosition?
	let detail: String

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			Text(verbatim: name)
				.font(SourcePickerMetrics.nameFont)
				.foregroundStyle(Color.primary)
				.lineLimit(lineLimit)
			HStack(alignment: .center, spacing: 5.0) {
				SummaryLeanDot(position: lean)
				Text(verbatim: detail)
					.font(SourcePickerMetrics.detailFont)
					.foregroundStyle(.secondary)
					.lineLimit(lineLimit)
			}
		}
	}

	/// Rows grow at the accessibility text sizes rather than cut names short.
	private var lineLimit: Int {
		dynamicTypeSize.isAccessibilitySize ? 3 : 1
	}
}
