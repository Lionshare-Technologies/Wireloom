//
//  SourcePickerPresenter.swift
//  Wireloom
//
//  The one way for the rest of the iOS app to show the source picker
//  (Technotes/PrePublishDesign.md 3.2): as Add Feed opened on Browse
//  Sources, or as the introduction's Choose Your Sources step by itself.
//  The introduction shows the step in its own flow; see StoryIntroductionScreen.swift.
//

import UIKit
import SwiftUI

@MainActor enum SourcePickerPresenter {

	/// Shows the picker as a form sheet over `viewController`.
	///
	/// - `.addFeed`: the Add Feed screen with its switch on Browse Sources,
	///   whatever is on the pasteboard. This is what a Browse Sources command
	///   or an empty state's Browse Sources button calls.
	/// - `.onboarding`: Choose Your Sources by itself, with its header and Skip for Now.
	static func present(from viewController: UIViewController, mode: SourcePickerMode) {
		switch mode {
		case .addFeed:
			let addFeedView = AddFeedView(initialFeed: nil, initialFeedName: nil, initialMode: .browseSources)
			let hostingController = UIHostingController(rootView: addFeedView)
			hostingController.modalPresentationStyle = .formSheet
			viewController.present(hostingController, animated: true)
		case .onboarding:
			StoryIntroductionPresenter.present(from: viewController, firstPage: .sources)
		}
	}
}
