//
//  AdvancedPreferencesViewController.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 1/11/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import AppKit
import RSCore

final class AdvancedPreferencesViewController: NSViewController {

	@IBOutlet var releaseBuildsButton: NSButton!
	@IBOutlet var testBuildsButton: NSButton!

	let releaseBuildsURL = Bundle.main.infoDictionary!["SUFeedURL"]! as! String
	let testBuildsURL = Bundle.main.infoDictionary!["FeedURLForTestBuilds"]! as! String
	let appcastDefaultsKey = "SUFeedURL"

	var didRegisterForNotification = false
	var wantsTestBuilds: Bool {
		get {
			return !testBuildsURL.isEmpty && currentAppcastURL() == testBuildsURL
		}
		set {
			UserDefaults.standard.set(newValue ? testBuildsURL : releaseBuildsURL, forKey: appcastDefaultsKey)
		}
	}

	convenience init() {
		self.init(nibName: "AdvancedPreferencesView", bundle: nil)
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		view.sizeToFittingSize()
		if releaseBuildsURL.isEmpty {
			disableAppUpdateControls(in: view)
		}
	}

	override func viewWillAppear() {
		super.viewWillAppear()
		updateUI()
		if !didRegisterForNotification {
			NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
				Task { @MainActor in
					self?.userDefaultsDidChange()
				}
			}
			didRegisterForNotification = true
		}
	}

	@IBAction func updateTypeButtonClicked(_ sender: Any?) {
		guard let button = sender as? NSButton else {
			return
		}
		wantsTestBuilds = (button === testBuildsButton)
	}

	func userDefaultsDidChange() {
		updateUI()
	}
}

private extension AdvancedPreferencesViewController {

	func updateUI() {
		if wantsTestBuilds {
			testBuildsButton.state = .on
		} else {
			releaseBuildsButton.state = .on
		}
	}

	func currentAppcastURL() -> String {
		return UserDefaults.standard.string(forKey: appcastDefaultsKey) ?? ""
	}

	/// Wireloom: with no update feed, the App Updates controls would do nothing, so disable them.
	func disableAppUpdateControls(in view: NSView) {
		for subview in view.subviews {
			if let button = subview as? NSButton, isAppUpdateControl(button) {
				button.isEnabled = false
			}
			disableAppUpdateControls(in: subview)
		}
	}

	func isAppUpdateControl(_ button: NSButton) -> Bool {
		if button === releaseBuildsButton || button === testBuildsButton {
			return true
		}
		if button.action == #selector(AppDelegate.checkForUpdates(_:)) {
			return true
		}
		let keyPath = button.infoForBinding(.value)?[NSBindingInfoKey.observedKeyPath] as? String
		return keyPath == "values.SUEnableAutomaticChecks"
	}
}
