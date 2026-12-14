//
//  SubscriptionsStripView.swift
//  Wireloom
//
//  The strip above the Mac Subscriptions table: the title with the number of
//  feeds, the health filter with a count in each segment, and a help button
//  whose popover explains the health levels (Technotes/PrePublishDesign.md,
//  section 2.2).
//

import SwiftUI
import StoryKit

struct SubscriptionsStripView: View {

	@Bindable var model: SubscriptionsViewModel
	/// False while there are no feeds: nothing to count or filter.
	let showsFilter: Bool
	let paneWidth: Double

	@State private var isShowingHelp = false

	static let height = 52.0
	/// From this pane width the filter sits in the middle of the strip, clear of the title.
	private static let centeredFilterMinimumPaneWidth = 900.0
	private static let leadingPadding = 20.0
	private static let trailingPadding = 16.0
	private static let minimumSpacing = 12.0

	var body: some View {
		content
			.padding(.leading, Self.leadingPadding)
			.padding(.trailing, Self.trailingPadding)
			.frame(minHeight: Self.height)
	}
}

// MARK: - Private

private extension SubscriptionsStripView {

	@ViewBuilder var content: some View {
		if !showsFilter {
			row(showsCount: false, filter: EmptyView())
		} else if paneWidth >= Self.centeredFilterMinimumPaneWidth {
			centeredRow
		} else {
			fittedRow
		}
	}

	/// The filter in the middle of the strip, whatever the widths of the title and the help button.
	var centeredRow: some View {
		ZStack {
			row(showsCount: true, filter: EmptyView())
			segmentedFilter
		}
	}

	/// In a narrow pane the filter sits between the title and the help button. The count goes first, then the segments become a menu.
	var fittedRow: some View {
		ViewThatFits(in: .horizontal) {
			row(showsCount: true, filter: segmentedFilter)
			row(showsCount: false, filter: segmentedFilter)
			row(showsCount: false, filter: menuFilter)
		}
	}

	func row<Filter: View>(showsCount: Bool, filter: Filter) -> some View {
		HStack(spacing: 0.0) {
			titleGroup(showsCount: showsCount)
			Spacer(minLength: Self.minimumSpacing)
			filter
			Spacer(minLength: Self.minimumSpacing)
			helpButton
		}
	}

	// MARK: Title

	func titleGroup(showsCount: Bool) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			Text(verbatim: SubscriptionsStrings.title)
				.font(.title2.weight(.semibold))
				.lineLimit(1)
				.fixedSize()
				.accessibilityAddTraits(.isHeader)
			if showsCount {
				Text(verbatim: SubscriptionsStrings.feedCount(model.count(for: .all)))
					.foregroundStyle(.secondary)
					.lineLimit(1)
					.fixedSize()
			}
			if model.isLoading {
				ProgressView()
					.controlSize(.small)
			}
		}
	}

	// MARK: Filter

	var segmentedFilter: some View {
		filterPicker
			.pickerStyle(.segmented)
			.labelsHidden()
			.fixedSize()
	}

	var menuFilter: some View {
		filterPicker
			.pickerStyle(.menu)
			.labelsHidden()
			.fixedSize()
	}

	var filterPicker: some View {
		Picker(selection: $model.filter) {
			ForEach(SubscriptionFilter.allCases) { (filter: SubscriptionFilter) in
				Text(verbatim: SubscriptionsStrings.filterName(filter, count: model.count(for: filter)))
					.tag(filter)
			}
		} label: {
			Text(verbatim: SubscriptionsStrings.healthColumnTitle)
		}
	}

	// MARK: Help

	var helpButton: some View {
		HelpLink {
			isShowingHelp = true
		}
		.popover(isPresented: $isShowingHelp, arrowEdge: .bottom) {
			SubscriptionsHelpView()
		}
	}
}

// MARK: - Help

/// The three health levels, a sentence each, and what Reader View "Not tried yet" means.
private struct SubscriptionsHelpView: View {

	private static let width = 300.0
	private static let symbolWidth = 16.0

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			ForEach(FeedHealthLevel.allCases, id: \.self) { (level: FeedHealthLevel) in
				levelRow(level)
			}
			Text(verbatim: SubscriptionsStrings.readerViewNotTriedExplanation)
				.foregroundStyle(.secondary)
				.fixedSize(horizontal: false, vertical: true)
				.padding(.leading, Self.symbolWidth + 7.0)
		}
		.font(.callout)
		.padding(.horizontal, 16.0)
		.padding(.vertical, 14.0)
		.frame(width: Self.width, alignment: .leading)
	}

	private func levelRow(_ level: FeedHealthLevel) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: 7.0) {
			Image(systemName: SubscriptionsMacStyle.healthSymbolName(level))
				.foregroundStyle(SubscriptionsMacStyle.healthColor(level))
				.frame(width: Self.symbolWidth)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 2.0) {
				Text(verbatim: SubscriptionsStrings.healthName(level))
					.fontWeight(.semibold)
				Text(verbatim: SubscriptionsStrings.healthExplanation(level))
					.fixedSize(horizontal: false, vertical: true)
			}
			.accessibilityElement(children: .combine)
		}
	}
}
