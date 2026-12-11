//
//  StorySidebarSettings.swift
//  Wireloom
//
//  Whether the Stories and Coverage Gaps smart feeds are in the sidebar.
//  Both are shown unless the user hides them. Hiding one only takes it out
//  of the sidebar: stories are still grouped, and coverage still shows on
//  articles.
//

import Foundation

extension StorySettings {

	private static let showStoriesFeedKey = "showStoriesFeed"
	private static let showCoverageGapsFeedKey = "showCoverageGapsFeed"

	static var showStoriesFeed: Bool {
		get {
			storedBool(forKey: showStoriesFeedKey, defaultValue: true)
		}
		set {
			guard newValue != showStoriesFeed else {
				return
			}
			UserDefaults.standard.set(newValue, forKey: showStoriesFeedKey)
			NotificationCenter.default.post(name: .sidebarSmartFeedsVisibilityDidChange, object: nil)
		}
	}

	static var showCoverageGapsFeed: Bool {
		get {
			storedBool(forKey: showCoverageGapsFeedKey, defaultValue: true)
		}
		set {
			guard newValue != showCoverageGapsFeed else {
				return
			}
			UserDefaults.standard.set(newValue, forKey: showCoverageGapsFeedKey)
			NotificationCenter.default.post(name: .sidebarSmartFeedsVisibilityDidChange, object: nil)
		}
	}

	/// The stored value, or `defaultValue` when nothing has been stored.
	private static func storedBool(forKey key: String, defaultValue: Bool) -> Bool {
		guard let storedValue = UserDefaults.standard.object(forKey: key) as? Bool else {
			return defaultValue
		}
		return storedValue
	}
}
