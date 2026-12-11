//
//  FeedLeanPickerViewController.swift
//  Wireloom
//
//  The lean picker for one feed: the five positions as a list. A label the
//  user set has a checkmark. A suggestion that is not confirmed yet is
//  marked "Suggested" with a dashed circle. Below are actions to confirm a
//  suggestion and to clear the label.
//

import UIKit
import Account

final class FeedLeanPickerViewController: UITableViewController {

	private let feed: Feed

	enum Section {
		case positions
		case actions
	}

	enum Action {
		case confirmSuggestion
		case clearLabel
	}

	private static let cellReuseIdentifier = "LeanCell"

	init(feed: Feed) {
		self.feed = feed
		super.init(style: .insetGrouped)
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		navigationItem.title = NSLocalizedString("Lean", comment: "Title of the lean picker in the feed inspector")
		tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellReuseIdentifier)
		NotificationCenter.default.addObserver(self, selector: #selector(feedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
	}

	// MARK: - Notifications

	@objc func feedSettingDidChange(_ notification: Notification) {
		guard let changedFeed = notification.object as? Feed, changedFeed === feed else {
			return
		}
		tableView.reloadData()
	}

	// MARK: - Table View

	override func numberOfSections(in tableView: UITableView) -> Int {
		sections.count
	}

	override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
		switch sections[section] {
		case .positions:
			LeanScalePosition.allCases.count
		case .actions:
			actions.count
		}
	}

	override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
		switch sections[section] {
		case .positions:
			feed.leanState.statusText
		case .actions:
			nil
		}
	}

	override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
		let cell = tableView.dequeueReusableCell(withIdentifier: Self.cellReuseIdentifier, for: indexPath)
		switch sections[indexPath.section] {
		case .positions:
			configure(cell, for: LeanScalePosition.allCases[indexPath.row])
		case .actions:
			configure(cell, for: actions[indexPath.row])
		}
		return cell
	}

	override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
		switch sections[indexPath.section] {
		case .positions:
			feed.chooseLean(LeanScalePosition.allCases[indexPath.row])
		case .actions:
			switch actions[indexPath.row] {
			case .confirmSuggestion:
				feed.confirmSuggestedLean()
			case .clearLabel:
				feed.clearLean()
			}
		}
		// The label may not have changed, as when the chosen position is tapped again.
		tableView.reloadData()
	}
}

private extension FeedLeanPickerViewController {

	var sections: [Section] {
		actions.isEmpty ? [.positions] : [.positions, .actions]
	}

	var actions: [Action] {
		switch feed.leanState {
		case .none:
			[]
		case .suggested:
			[.confirmSuggestion, .clearLabel]
		case .chosen:
			[.clearLabel]
		}
	}

	func configure(_ cell: UITableViewCell, for position: LeanScalePosition) {
		let state = feed.leanState

		var content = UIListContentConfiguration.cell()
		content.text = position.name
		content.image = UIImage(systemName: "circle.fill")
		content.imageProperties.tintColor = position.color
		content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .footnote)
		content.textProperties.color = UIColor.label

		cell.accessoryType = .none
		cell.accessoryView = nil
		cell.accessibilityTraits = .button
		if state == .chosen(position) {
			cell.accessoryType = .checkmark
			cell.accessibilityTraits = [.button, .selected]
		} else if state == .suggested(position) {
			content.secondaryText = NSLocalizedString("Suggested", comment: "Marks a lean label that is a suggestion")
			let imageView = UIImageView(image: UIImage(systemName: "circle.dashed"))
			imageView.tintColor = UIColor.secondaryLabel
			imageView.sizeToFit()
			cell.accessoryView = imageView
		}
		cell.contentConfiguration = content
	}

	func configure(_ cell: UITableViewCell, for action: Action) {
		var content = UIListContentConfiguration.cell()
		switch action {
		case .confirmSuggestion:
			content.text = NSLocalizedString("Confirm Suggestion", comment: "Action that confirms a suggested lean label")
			content.textProperties.color = Assets.Colors.primaryAccent
		case .clearLabel:
			content.text = NSLocalizedString("Clear Label", comment: "Menu item that removes a feed’s lean label")
			content.textProperties.color = UIColor.systemRed
		}
		cell.accessoryType = .none
		cell.accessoryView = nil
		cell.accessibilityTraits = .button
		cell.contentConfiguration = content
	}
}
