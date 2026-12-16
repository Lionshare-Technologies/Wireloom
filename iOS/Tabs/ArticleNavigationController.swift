//
//  ArticleNavigationController.swift
//  Wireloom
//
//  The article cover (Technotes/PrePublishDesign.md 7.1, iOSNavigation.md):
//  a coordinator’s one article view controller as the root of its own
//  navigation controller, presented full screen over the tab bar controller
//  with the zoom transition. It has its own navigation bar (the close button
//  at the leading edge) and its own toolbar (the article’s items).
//
//  Its SceneCoordinator presents and dismisses it (SceneCoordinator+Stack.swift).
//  Closing is noticed here, whoever closed it (the close button, Escape, the
//  system’s gestures, or the coordinator): `viewDidDisappear` while being
//  dismissed calls `SceneCoordinator.articleWasClosed()` once per real close.
//  A dismissal the reader lets go of never reaches `viewDidDisappear`.
//

import UIKit
import RSCore

final class ArticleNavigationController: CoordinatedNavigationController {

	/// How the dismissal in progress was asked for, for the diagnostics. Nil: by the system’s gestures.
	var dismissalDescription: String?

	/// True from `viewWillDisappear` while being dismissed until the dismissal ends or is let go.
	private var isDismissing = false

	override var keyCommands: [UIKeyCommand]? {
		// Escape belongs to a text field (the find bar) while it has the keyboard, and to a sheet over the article.
		guard !UIResponder.isFirstResponderTextField, presentedViewController == nil else {
			return nil
		}
		let title = NSLocalizedString("Close Article", comment: "Command")
		let keyCommand = UIKeyCommand(title: title, action: #selector(closeArticleFromKeyboard(_:)), input: UIKeyCommand.inputEscape, modifierFlags: [], discoverabilityTitle: title)
		keyCommand.wantsPriorityOverSystemBehavior = true
		return [keyCommand]
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		// The article’s toolbar is this navigation controller’s own.
		isToolbarHidden = false
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		guard isBeingDismissed else {
			return
		}
		isDismissing = true
		NavigationLog.log("\(coordinator?.role.logName ?? "?"): article cover dismissing, by \(dismissalDescription ?? "gesture"), animated \(animated)")
		coordinator?.articleWillClose()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		if isDismissing {
			// An interactive dismissal let go: the article stays.
			isDismissing = false
			dismissalDescription = nil
			NavigationLog.log("\(coordinator?.role.logName ?? "?"): article cover dismissal cancelled")
			coordinator?.articleCloseWasCancelled()
		} else {
			NavigationLog.log("\(coordinator?.role.logName ?? "?"): article cover appeared")
		}
		coordinator?.articleViewController?.focus()
	}

	override func viewDidDisappear(_ animated: Bool) {
		super.viewDidDisappear(animated)
		// Something presented full screen over the cover (an image, Safari) also makes it disappear: that is not a close.
		guard isDismissing || isBeingDismissed || presentingViewController == nil else {
			return
		}
		if !isDismissing {
			// Dismissed with a presenter below it, without `viewWillDisappear` seeing it: what it shows now.
			coordinator?.articleWillClose()
		}
		isDismissing = false
		dismissalDescription = nil
		NavigationLog.log("\(coordinator?.role.logName ?? "?"): article cover dismissed")
		coordinator?.articleWasClosed()
	}

	@objc func closeArticleFromKeyboard(_ sender: Any?) {
		coordinator?.closeArticle(by: "Escape")
	}
}
