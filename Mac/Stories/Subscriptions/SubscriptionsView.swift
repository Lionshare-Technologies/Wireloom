//
//  SubscriptionsView.swift
//  Wireloom
//
//  The Mac Subscriptions view: every subscribed feed with its health, in
//  place of the timeline and the article view while Subscriptions is
//  selected in the sidebar (Technotes/PrePublishDesign.md, sections 2.2 and
//  5.1). A strip with the title and the filter, then the table.
//

import SwiftUI

struct SubscriptionsView: View {

	@State private var model: SubscriptionsViewModel
	@State private var actions: SubscriptionsActions
	/// False until the first refresh ends, so the empty state does not flash before the feeds are measured.
	@State private var hasLoaded = false

	init() {
		let model = SubscriptionsViewModel()
		_model = State(initialValue: model)
		_actions = State(initialValue: SubscriptionsActions(model: model))
	}

	var body: some View {
		GeometryReader { (proxy: GeometryProxy) in
			pane(width: proxy.size.width)
		}
		.onAppear(perform: startShowing)
		.onDisappear(perform: stopShowing)
	}
}

// MARK: - Private

private extension SubscriptionsView {

	var hasNoFeeds: Bool {
		hasLoaded && model.count(for: .all) == 0
	}

	/// The words shown over the table when the filter matches no feed.
	var noMatchesMessage: String? {
		guard hasLoaded, !model.isLoading, model.rows.isEmpty else {
			return nil
		}
		return SubscriptionsStrings.noMatchesMessage(model.filter)
	}

	func pane(width: Double) -> some View {
		VStack(spacing: 0.0) {
			SubscriptionsStripView(model: model, showsFilter: !hasNoFeeds, paneWidth: width)
			Divider()
			content(width: width)
		}
	}

	@ViewBuilder func content(width: Double) -> some View {
		if hasNoFeeds {
			SubscriptionsEmptyView()
		} else {
			SubscriptionsTableView(model: model, actions: actions, layout: layout(width: width))
				.overlay {
					noMatchesView
				}
		}
	}

	@ViewBuilder var noMatchesView: some View {
		if let noMatchesMessage {
			Text(verbatim: noMatchesMessage)
				.foregroundStyle(.secondary)
		}
	}

	func layout(width: Double) -> SubscriptionsTableLayout {
		SubscriptionsTableLayout(paneWidth: width, hasSeveralAccounts: model.showAccountColumn)
	}

	func startShowing() {
		model.startObserving()
		Task {
			await model.refresh()
			hasLoaded = true
		}
	}

	func stopShowing() {
		model.stopObserving()
	}
}

// MARK: - Empty

/// Shown when there are no feeds at all.
private struct SubscriptionsEmptyView: View {

	var body: some View {
		ContentUnavailableView {
			Label(SubscriptionsStrings.noFeedsTitle, systemImage: SubscriptionsMacStyle.subscriptionsSymbolName)
		} description: {
			Text(verbatim: SubscriptionsStrings.noFeedsMessage)
		} actions: {
			Button(SourceCatalogStrings.browseSourcesTitle) {
				SubscriptionsHosting.browseSources()
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
	}
}
