//
//  SubscriptionsTableView.swift
//  Wireloom
//
//  The Mac Subscriptions table: one row per feed, sortable by every column,
//  with the commands in a context menu, Delete to unsubscribe and
//  double-click to show the feed in the sidebar
//  (Technotes/PrePublishDesign.md, sections 2.2 and 5.1).
//

import SwiftUI
import StoryKit

// MARK: - Layout

/// Which columns fit the pane. Lean goes first, then Account, then Reader
/// View, whose status moves under Feed Text.
struct SubscriptionsTableLayout: Equatable {

	static let feedMinimumWidth = 220.0
	static let feedIdealWidth = 320.0
	static let healthWidth = 130.0
	static let lastArticleWidth = 130.0
	static let feedTextWidth = 160.0
	static let readerViewWidth = 120.0
	static let leanWidth = 110.0
	static let accountWidth = 120.0

	/// Below this pane width the Lean column hides.
	static let leanMinimumPaneWidth = 900.0
	/// Below this pane width the Account column hides.
	static let accountMinimumPaneWidth = 830.0
	/// Below this pane width Reader View becomes the second line of Feed Text.
	static let readerViewMinimumPaneWidth = 760.0

	let showsLean: Bool
	let showsAccount: Bool
	let showsReaderView: Bool

	/// A width of zero is a pane not laid out yet: every column shows.
	init(paneWidth: Double, hasSeveralAccounts: Bool) {
		let width = paneWidth > 0.0 ? paneWidth : Double.infinity
		self.showsLean = width >= Self.leanMinimumPaneWidth
		self.showsAccount = hasSeveralAccounts && width >= Self.accountMinimumPaneWidth
		self.showsReaderView = width >= Self.readerViewMinimumPaneWidth
	}
}

// MARK: - Sorting

/// Names the column the table is sorted by. The view model does the
/// sorting, so this never compares rows itself.
struct SubscriptionRowComparator: SortComparator {

	let key: SubscriptionSortKey
	var order = SortOrder.forward

	func compare(_ lhs: SubscriptionRow, _ rhs: SubscriptionRow) -> ComparisonResult {
		.orderedSame
	}
}

// MARK: - Table

struct SubscriptionsTableView: View {

	typealias Columns = TableColumnContent<SubscriptionRow, SubscriptionRowComparator>

	let model: SubscriptionsViewModel
	let actions: SubscriptionsActions
	let layout: SubscriptionsTableLayout

	@State private var selection = Set<SubscriptionRow.ID>()
	@State private var iconGeneration = 0

	var body: some View {
		table
			.tableStyle(.inset)
			.alternatingRowBackgrounds(.enabled)
			.contextMenu(forSelectionType: SubscriptionRow.ID.self, menu: menu(for:), primaryAction: showInSidebar(_:))
			.onDeleteCommand(perform: unsubscribeFromSelection)
			.onChange(of: selection) { _, newSelection in
				actions.selectionDidChange(rows(for: newSelection))
			}
			.onReceive(NotificationCenter.default.publisher(for: .feedIconImageDidChange)) { _ in
				iconGeneration += 1
			}
	}
}

// MARK: - Private

private extension SubscriptionsTableView {

	var table: some View {
		Table(model.rows, selection: $selection, sortOrder: sortOrder) {
			feedColumn
			healthColumn
			lastArticleColumn
			feedTextColumn
			if layout.showsReaderView {
				readerViewColumn
			}
			if layout.showsLean {
				leanColumn
			}
			if layout.showsAccount {
				accountColumn
			}
		}
	}

	/// The table's sort order is the view model's: a click on a column title sorts through `sortBy`.
	var sortOrder: Binding<[SubscriptionRowComparator]> {
		Binding<[SubscriptionRowComparator]> {
			[SubscriptionRowComparator(key: model.sortKey, order: model.sortAscending ? .forward : .reverse)]
		} set: { newOrder in
			if let first = newOrder.first {
				model.sortBy(first.key, ascending: first.order == .forward)
			} else {
				model.sortByDefault()
			}
		}
	}

	// MARK: Columns

	var feedColumn: some Columns {
		TableColumn(SubscriptionsStrings.feedColumnTitle, sortUsing: SubscriptionRowComparator(key: .feedName)) { (row: SubscriptionRow) in
			SubscriptionFeedCell(row: row, showsAccount: model.showAccountColumn, iconGeneration: iconGeneration)
		}
		.width(min: SubscriptionsTableLayout.feedMinimumWidth, ideal: SubscriptionsTableLayout.feedIdealWidth)
	}

	var healthColumn: some Columns {
		TableColumn(SubscriptionsStrings.healthColumnTitle, sortUsing: SubscriptionRowComparator(key: .health)) { (row: SubscriptionRow) in
			SubscriptionHealthCell(health: row.health)
		}
		.width(SubscriptionsTableLayout.healthWidth)
	}

	var lastArticleColumn: some Columns {
		TableColumn(SubscriptionsStrings.lastArticleColumnTitle, sortUsing: SubscriptionRowComparator(key: .newestArticleDate)) { (row: SubscriptionRow) in
			SubscriptionLastArticleCell(row: row)
		}
		.width(SubscriptionsTableLayout.lastArticleWidth)
	}

	var feedTextColumn: some Columns {
		let showsReaderView = !layout.showsReaderView
		return TableColumn(SubscriptionsStrings.feedTextColumnTitle, sortUsing: SubscriptionRowComparator(key: .feedText)) { (row: SubscriptionRow) in
			SubscriptionFeedTextCell(row: row, showsReaderView: showsReaderView)
		}
		.width(SubscriptionsTableLayout.feedTextWidth)
	}

	var readerViewColumn: some Columns {
		TableColumn(SubscriptionsStrings.readerView, sortUsing: SubscriptionRowComparator(key: .readerView)) { (row: SubscriptionRow) in
			SubscriptionReaderViewCell(status: row.readerViewStatus)
		}
		.width(SubscriptionsTableLayout.readerViewWidth)
	}

	var leanColumn: some Columns {
		TableColumn(SubscriptionsStrings.leanColumnTitle, sortUsing: SubscriptionRowComparator(key: .lean)) { (row: SubscriptionRow) in
			SubscriptionLeanCell(state: row.leanState)
		}
		.width(SubscriptionsTableLayout.leanWidth)
	}

	var accountColumn: some Columns {
		TableColumn(SubscriptionsStrings.accountColumnTitle, sortUsing: SubscriptionRowComparator(key: .accountName)) { (row: SubscriptionRow) in
			SubscriptionAccountCell(name: row.accountName)
		}
		.width(SubscriptionsTableLayout.accountWidth)
	}

	// MARK: Commands

	func rows(for ids: Set<SubscriptionRow.ID>) -> [SubscriptionRow] {
		model.rows.filter { ids.contains($0.id) }
	}

	/// The menu for the rows clicked. No menu below the last row.
	@ViewBuilder func menu(for ids: Set<SubscriptionRow.ID>) -> some View {
		let clickedRows = rows(for: ids)
		if !clickedRows.isEmpty {
			SubscriptionsRowMenu(rows: clickedRows, actions: actions)
		}
	}

	/// Double-click, or Return.
	func showInSidebar(_ ids: Set<SubscriptionRow.ID>) {
		let clickedRows = rows(for: ids)
		if clickedRows.count == 1, let row = clickedRows.first {
			actions.showInSidebar(row)
		}
	}

	func unsubscribeFromSelection() {
		actions.confirmUnsubscribe(rows(for: selection))
	}
}

// MARK: - Menu

/// Get Info, Open Home Page, Copy Feed URL, Show in Sidebar and Unsubscribe.
/// Get Info and Show in Sidebar are for one feed.
private struct SubscriptionsRowMenu: View {

	let rows: [SubscriptionRow]
	let actions: SubscriptionsActions

	var body: some View {
		Button(SubscriptionsStrings.getInfo, action: getInfo)
			.disabled(rows.count != 1)
		Button(SubscriptionsStrings.openHomePage, action: openHomePages)
		Button(SubscriptionsStrings.copyFeedURL, action: copyFeedURLs)
		Button(SubscriptionsStrings.showInSidebar, action: showInSidebar)
			.disabled(rows.count != 1)
		Divider()
		Button(SubscriptionsStrings.unsubscribe, action: unsubscribe)
	}

	private func getInfo() {
		if let row = rows.first {
			actions.getInfo(row)
		}
	}

	private func openHomePages() {
		actions.openHomePages(rows)
	}

	private func copyFeedURLs() {
		actions.copyFeedURLs(rows)
	}

	private func showInSidebar() {
		if let row = rows.first {
			actions.showInSidebar(row)
		}
	}

	private func unsubscribe() {
		actions.confirmUnsubscribe(rows)
	}
}
