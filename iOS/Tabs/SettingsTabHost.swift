//
//  SettingsTabHost.swift
//  Wireloom
//
//  What Settings needs when it is the Settings tab’s root rather than a
//  presented sheet: a view controller on screen to anchor sign-in and theme
//  alerts, and the router for what Settings hands off to. Weak, since the
//  hosting controller holds the view that holds this.
//

import UIKit

@MainActor final class SettingsTabHost {
	weak var hostingController: UIViewController?
	weak var router: SceneRouter?
}
