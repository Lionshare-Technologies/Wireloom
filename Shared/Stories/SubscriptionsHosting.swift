//
//  SubscriptionsHosting.swift
//  Wireloom
//
//  The view shown when the Subscriptions sidebar entry is selected. On Mac it
//  takes the place of the timeline and the article view together.
//

#if os(macOS)
import AppKit
#endif
import SwiftUI

@MainActor enum SubscriptionsHosting {

	/// The Subscriptions view. The real view replaces the placeholder here.
	static func makeRootView() -> AnyView {
		AnyView(SubscriptionsPlaceholderView())
	}

	#if os(macOS)
	/// Hosts `makeRootView()`. The hosting controller does not size the window: the split view does.
	static func makeViewController() -> NSViewController {
		let hostingController = NSHostingController(rootView: makeRootView())
		hostingController.sizingOptions = []
		return hostingController
	}
	#endif
}
