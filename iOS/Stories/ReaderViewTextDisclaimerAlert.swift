//
//  ReaderViewTextDisclaimerAlert.swift
//  Wireloom
//
//  The disclaimer shown before Use Reader View Text is turned on
//  (Technotes/PrePublishDesign.md 1.2), as a system alert over the AI
//  Summary or Coverage Gap panel. Cancel is the default action and changes
//  nothing; I Understand, Turn On records the agreement and turns the
//  setting on. Settings > Stories shows the same alert from its switch.
//

import UIKit

@MainActor enum ReaderViewTextDisclaimerAlert {

	/// Shows the disclaimer over `viewController`.
	static func present(from viewController: UIViewController) {
		let alertController = UIAlertController(title: StorySummaryStrings.readerViewTextDisclaimerTitle, message: StorySummaryStrings.readerViewTextDisclaimerMessage, preferredStyle: .alert)
		let cancelAction = UIAlertAction(title: StorySummaryStrings.readerViewTextDisclaimerCancelTitle, style: .cancel)
		let acceptAction = UIAlertAction(title: StorySummaryStrings.readerViewTextDisclaimerAcceptTitle, style: .default) { _ in
			StorySummarySettings.acceptReaderViewTextDisclaimer()
		}
		alertController.addAction(acceptAction)
		alertController.addAction(cancelAction)
		alertController.preferredAction = cancelAction
		viewController.present(alertController, animated: true)
	}
}
