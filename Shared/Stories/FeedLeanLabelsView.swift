//
//  FeedLeanLabelsView.swift
//  Wireloom
//
//  The "label my feeds" screen: every feed with its lean label, grouped
//  into suggestions waiting to be confirmed, feeds with no label, and
//  labels the user set. Each row has a menu of the five positions, and
//  suggestions can be confirmed one at a time or all at once. Used by both
//  apps.
//

import SwiftUI
import RSCore
import Account

// MARK: - Model

/// One feed in the list.
struct FeedLeanRow: Identifiable, Hashable, Sendable {
	let accountID: String
	let feedID: String
	let name: String
	let accountName: String
	let state: FeedLeanState

	var id: String {
		accountID + "\n" + feedID
	}
}

@MainActor @Observable final class FeedLeanLabelsModel {

	/// Feeds whose label is a suggestion the user has not confirmed.
	private(set) var suggestedRows = [FeedLeanRow]()
	private(set) var unlabelledRows = [FeedLeanRow]()
	/// Feeds whose label the user chose or confirmed.
	private(set) var chosenRows = [FeedLeanRow]()

	@ObservationIgnored private var isUpdateScheduled = false

	var isEmpty: Bool {
		suggestedRows.isEmpty && unlabelledRows.isEmpty && chosenRows.isEmpty
	}

	init() {
		update()
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .ChildrenDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .AccountStateDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .DisplayNameDidChange, object: nil)
	}

	// MARK: Actions

	func choose(_ position: LeanScalePosition, for row: FeedLeanRow) {
		feed(for: row)?.chooseLean(position)
	}

	func confirm(_ row: FeedLeanRow) {
		feed(for: row)?.confirmSuggestedLean()
	}

	func clear(_ row: FeedLeanRow) {
		feed(for: row)?.clearLean()
	}

	func confirmAllSuggestions() {
		for row in suggestedRows {
			feed(for: row)?.confirmSuggestedLean()
		}
	}

	// MARK: Notifications

	@objc func handleFeedSettingDidChange(_ notification: Notification) {
		guard let key = notification.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey, key == .leanLabel else {
			return
		}
		scheduleUpdate()
	}

	@objc func handleFeedsDidChange(_ notification: Notification) {
		scheduleUpdate()
	}
}

private extension FeedLeanLabelsModel {

	func feed(for row: FeedLeanRow) -> Feed? {
		AccountManager.shared.existingAccount(accountID: row.accountID)?.existingFeed(withFeedID: row.feedID)
	}

	/// Confirming every suggestion changes many feeds at once; they become one update.
	func scheduleUpdate() {
		guard !isUpdateScheduled else {
			return
		}
		isUpdateScheduled = true
		Task { @MainActor in
			self.isUpdateScheduled = false
			self.update()
		}
	}

	func update() {
		var updatedSuggestedRows = [FeedLeanRow]()
		var updatedUnlabelledRows = [FeedLeanRow]()
		var updatedChosenRows = [FeedLeanRow]()

		for account in AccountManager.shared.sortedActiveAccounts {
			let accountName = account.nameForDisplay
			for feed in account.flattenedFeeds() {
				let state = feed.leanState
				let row = FeedLeanRow(accountID: feed.accountID, feedID: feed.feedID, name: feed.nameForDisplay, accountName: accountName, state: state)
				switch state {
				case .suggested:
					updatedSuggestedRows.append(row)
				case .none:
					updatedUnlabelledRows.append(row)
				case .chosen:
					updatedChosenRows.append(row)
				}
			}
		}

		suggestedRows = Self.sorted(updatedSuggestedRows)
		unlabelledRows = Self.sorted(updatedUnlabelledRows)
		chosenRows = Self.sorted(updatedChosenRows)
	}

	static func sorted(_ rows: [FeedLeanRow]) -> [FeedLeanRow] {
		rows.sorted { lhs, rhs in
			let comparison = lhs.name.localizedStandardCompare(rhs.name)
			if comparison != .orderedSame {
				return comparison == .orderedAscending
			}
			return lhs.id < rhs.id
		}
	}
}

// MARK: - Views

struct FeedLeanLabelsView: View {

	@State private var model = FeedLeanLabelsModel()
	/// Coverage Gaps' Label Feeds… shows only the feeds with no label, while there are any.
	private let showsOnlyUnlabelled: Bool

	init(showsOnlyUnlabelled: Bool = false) {
		self.showsOnlyUnlabelled = showsOnlyUnlabelled
	}

	var body: some View {
		List {
			if model.isEmpty {
				Text("You have no feeds to label yet.", comment: "Shown on the Feed Lean Labels screen when there are no feeds")
					.foregroundStyle(.secondary)
			}
			if !isFilteredToUnlabelled {
				suggestedSection
			}
			unlabelledSection
			if !isFilteredToUnlabelled {
				chosenSection
			}
		}
		.navigationTitle(Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label"))
	}

	private var isFilteredToUnlabelled: Bool {
		showsOnlyUnlabelled && !model.unlabelledRows.isEmpty
	}

	@ViewBuilder private var suggestedSection: some View {
		if !model.suggestedRows.isEmpty {
			Section {
				ForEach(model.suggestedRows) { row in
					FeedLeanRowView(row: row, model: model)
				}
				Button {
					model.confirmAllSuggestions()
				} label: {
					Text("Confirm All Suggestions", comment: "Button that confirms every suggested lean label")
				}
			} header: {
				Text("Suggested", comment: "Marks a lean label that is a suggestion")
			} footer: {
				Text("Wireloom suggested these labels from its starter list. Confirm the ones you agree with, and change or clear the others.", comment: "Explains the Suggested section of the Feed Lean Labels screen")
			}
		}
	}

	@ViewBuilder private var unlabelledSection: some View {
		if !model.unlabelledRows.isEmpty {
			Section {
				ForEach(model.unlabelledRows) { row in
					FeedLeanRowView(row: row, model: model)
				}
			} header: {
				Text("No Label", comment: "Shown where a feed or a story’s source has no lean label")
			} footer: {
				Text("Feeds with no label still count as sources of a story. They are drawn as the hollow part of the coverage bar.", comment: "Explains the No Label section of the Feed Lean Labels screen")
			}
		}
	}

	@ViewBuilder private var chosenSection: some View {
		if !model.chosenRows.isEmpty {
			Section {
				ForEach(model.chosenRows) { row in
					FeedLeanRowView(row: row, model: model)
				}
			} header: {
				Text("Set by You", comment: "Section of feeds whose lean label the user chose")
			}
		}
	}
}

/// A feed's name and account, a Confirm button when its label is a
/// suggestion, and a menu to choose or clear the label.
private struct FeedLeanRowView: View {

	let row: FeedLeanRow
	let model: FeedLeanLabelsModel

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		if dynamicTypeSize.isAccessibilitySize {
			// At the largest text sizes the controls go under the names, so the names keep the row's width.
			VStack(alignment: .leading, spacing: 8.0) {
				names
				HStack(spacing: 8.0) {
					if row.state.isSuggested {
						confirmButton
					}
					leanMenu
				}
			}
		} else {
			HStack(spacing: 8.0) {
				names
				Spacer(minLength: 8.0)
				if row.state.isSuggested {
					confirmButton
				}
				leanMenu
			}
		}
	}

	/// "Confirm lean label for BBC News". A list of buttons that all say "Confirm" tells VoiceOver users nothing.
	private var confirmAccessibilityLabel: String {
		let format = NSLocalizedString("Confirm lean label for %@", comment: "Accessibility: the button that confirms one feed’s suggested lean label; %@ is the feed’s name")
		return String.localizedStringWithFormat(format, row.name)
	}

	/// "Lean label for BBC News".
	private var leanMenuAccessibilityLabel: String {
		let format = NSLocalizedString("Lean label for %@", comment: "Accessibility: the menu that sets one feed’s lean label; %@ is the feed’s name")
		return String.localizedStringWithFormat(format, row.name)
	}

	private var names: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			Text(verbatim: row.name)
				.lineLimit(2)
			Text(verbatim: row.accountName)
				.font(.caption)
				.foregroundStyle(.secondary)
				.lineLimit(1)
		}
	}

	private var confirmButton: some View {
		Button {
			model.confirm(row)
		} label: {
			Text("Confirm", comment: "Button that confirms a suggested lean label")
		}
		.buttonStyle(.bordered)
		.accessibilityLabel(Text(verbatim: confirmAccessibilityLabel))
	}

	private var leanMenu: some View {
		Menu {
			ForEach(LeanScalePosition.allCases, id: \.self) { position in
				positionButton(position)
			}
			Divider()
			Button(role: .destructive) {
				model.clear(row)
			} label: {
				Text("Clear Label", comment: "Menu item that removes a feed’s lean label")
			}
			.disabled(row.state.position == nil)
		} label: {
			LeanStateBadge(state: row.state)
		}
		.fixedSize()
		.accessibilityLabel(Text(verbatim: leanMenuAccessibilityLabel))
		.accessibilityValue(Text(verbatim: row.state.summaryText))
	}

	@ViewBuilder private func positionButton(_ position: LeanScalePosition) -> some View {
		// A suggested position has no checkmark: choosing it is how it gets confirmed.
		if row.state == .chosen(position) {
			Button {
				model.choose(position, for: row)
			} label: {
				Label(position.name, systemImage: "checkmark")
			}
		} else {
			Button(position.name) {
				model.choose(position, for: row)
			}
		}
	}
}

/// A colour swatch and the label's name. The swatch is filled for a label
/// the user set and has a dashed outline for a suggestion.
struct LeanStateBadge: View {

	let state: FeedLeanState

	private static let swatchSize = CGSize(width: 14.0, height: 10.0)
	private static let swatchCornerRadius = 3.0

	var body: some View {
		HStack(spacing: 6.0) {
			swatch
			Text(verbatim: state.summaryText)
				.foregroundStyle(state.position == nil ? Color.secondary : Color.primary)
		}
	}

	@ViewBuilder private var swatch: some View {
		switch state {
		case .none:
			EmptyView()
		case .suggested(let position):
			RoundedRectangle(cornerRadius: Self.swatchCornerRadius)
				.strokeBorder(position.swiftUIColor, style: StrokeStyle(lineWidth: 1.5, dash: [3.0, 2.0]))
				.frame(width: Self.swatchSize.width, height: Self.swatchSize.height)
		case .chosen(let position):
			RoundedRectangle(cornerRadius: Self.swatchCornerRadius)
				.fill(position.swiftUIColor)
				.frame(width: Self.swatchSize.width, height: Self.swatchSize.height)
		}
	}
}

extension LeanScalePosition {

	var swiftUIColor: Color {
		#if os(macOS)
		return Color(nsColor: color)
		#else
		return Color(uiColor: color)
		#endif
	}
}
