//
//  SceneRouter.swift
//  Wireloom
//
//  The tab layout (Technotes/iOSTabBarWiring.md). The router owns the tab bar
//  controller and a SceneCoordinator for each article tab, creates tabs the
//  first time they are needed, and sends URLs, shortcuts, notifications and
//  Handoff to the right tab.
//
//  The kill switch: the user default `WireloomClassicLayout` (or the scheme
//  launch argument `-WireloomClassicLayout YES`) runs the classic layout, one
//  split view with Stories and Coverage Gaps in the feeds list, and no router.
//

import UIKit

@MainActor final class SceneRouter: NSObject {

	/// Read once, at launch, so the layout never changes while the app runs.
	static let isClassicLayout = UserDefaults.standard.bool(forKey: "WireloomClassicLayout")

	static var isTabLayout: Bool {
		!isClassicLayout
	}
}
