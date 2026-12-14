//
//  FeedInspectorViewController+Health.swift
//  Wireloom
//
//  The Health section at the top of the feed inspector (PrePublishDesign.md
//  section 5.3), in the tab layout only. The inspector’s table has static
//  cells, so the section is not a table section: it is drawn in the header
//  of the first section, under the feed’s icon, and the table’s own
//  sections and rows are untouched. Health comes from `FeedHealthStore`,
//  the lookup the Feeds tab’s list uses.
//

import UIKit
import SwiftUI
import Account

extension FeedInspectorViewController {

	static let healthHeaderReuseIdentifier = "HealthSectionHeader"

	/// The classic layout keeps the inspector as it was.
	var showsHealthSection: Bool {
		SceneRouter.isTabLayout
	}

	func configureHealthSection() {
		guard showsHealthSection else {
			return
		}
		tableView.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: Self.healthHeaderReuseIdentifier)
		// The header sizes itself to the Health section.
		tableView.estimatedSectionHeaderHeight = 320
		NotificationCenter.default.addObserver(self, selector: #selector(feedHealthDidChange(_:)), name: .feedHealthDidChange, object: nil)
	}

	/// Health is kept up to date while the inspector is on screen.
	func startShowingHealth() {
		guard showsHealthSection, !isFeedHealthClient else {
			return
		}
		isFeedHealthClient = true
		FeedHealthStore.shared.addClient()
		updateHealthHeader()
	}

	func stopShowingHealth() {
		guard isFeedHealthClient else {
			return
		}
		isFeedHealthClient = false
		FeedHealthStore.shared.removeClient()
	}

	/// The first section’s header: the feed’s icon, then the Health section.
	func dequeueHealthHeader() -> UITableViewHeaderFooterView? {
		guard let header = tableView.dequeueReusableHeaderFooterView(withIdentifier: Self.healthHeaderReuseIdentifier) else {
			return nil
		}
		configureHealthHeader(header)
		healthHeaderView = header
		return header
	}

	/// Shows the feed’s health as it is now, and lets the table give the header its new height.
	func updateHealthHeader() {
		guard let healthHeaderView, viewIfLoaded?.window != nil else {
			return
		}
		configureHealthHeader(healthHeaderView)
		UIView.performWithoutAnimation {
			tableView.beginUpdates()
			tableView.endUpdates()
		}
	}

	@objc func feedHealthDidChange(_ note: Notification) {
		updateHealthHeader()
	}
}

private extension FeedInspectorViewController {

	var healthState: FeedInspectorHealthState {
		let store = FeedHealthStore.shared
		if let row = store.row(for: feed) {
			return .loaded(FeedHealthDetail(row: row))
		}
		return store.hasLoaded ? .unavailable : .loading
	}

	func configureHealthHeader(_ header: UITableViewHeaderFooterView) {
		let iconImage = IconImageCache.shared.imageForFeed(feed)
		let state = healthState
		// The section lines up with the table’s own inset sections.
		let margins = tableView.directionalLayoutMargins
		header.contentConfiguration = UIHostingConfiguration {
			FeedInspectorHealthHeader(iconImage: iconImage, state: state)
		}
		.margins(.leading, margins.leading)
		.margins(.trailing, margins.trailing)
		.margins(.vertical, 0)
	}
}
