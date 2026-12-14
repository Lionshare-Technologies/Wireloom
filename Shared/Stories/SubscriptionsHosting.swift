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

	/// The Subscriptions view. On iOS the real view replaces the placeholder here.
	static func makeRootView() -> AnyView {
		#if os(macOS)
		return AnyView(SubscriptionsView())
		#else
		return AnyView(SubscriptionsPlaceholderView())
		#endif
	}

	#if os(macOS)
	/// Hosts `makeRootView()`. The hosting controller does not size the window: the split view does.
	static func makeViewController() -> NSViewController {
		let hostingController = NSHostingController(rootView: makeRootView())
		hostingController.sizingOptions = []
		return hostingController
	}

	/// What Browse Sources does in the Subscriptions view's empty state. For
	/// now it opens the Add Feed sheet; the source picker takes its place here.
	static var browseSources: @MainActor () -> Void = {
		appDelegate.showAddFeedWindow(nil)
	}
	#endif
}
