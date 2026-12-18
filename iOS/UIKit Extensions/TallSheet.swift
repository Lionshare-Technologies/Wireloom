//
//  TallSheet.swift
//  Wireloom
//
//  The tall form sheet on iPad, for screens that are a long list or form:
//  the introduction, Add Feed, Feed Lean Labels, Settings. It is about
//  620 pt wide and as tall as its window allows, up to 900 pt. On iPhone
//  these screens are the system's usual sheet.
//

import UIKit
import SwiftUI

@MainActor enum TallSheet {

	private static let width: CGFloat = 620.0
	private static let maxHeight: CGFloat = 900.0
	/// The dimmed background left above and below the sheet.
	private static let verticalMargin: CGFloat = 40.0

	static func size(forWindowSize windowSize: CGSize) -> CGSize {
		let availableHeight = windowSize.height - (verticalMargin * 2.0)
		let height = min(maxHeight, max(UIViewController.formSheetSize.height, availableHeight))
		return CGSize(width: width, height: height)
	}

	/// A form sheet that hosts `rootView`, ready to present. On iPad it is the tall sheet, sized to the
	/// window of `presenter` (the controller it will be presented over, or any in the same window).
	/// On iPhone it is a plain hosting controller with `phoneContentSize`, when given, as its preferred size.
	static func hostingController<Content: View>(rootView: Content, presenter: UIViewController?, phoneContentSize: CGSize?) -> UIHostingController<Content> {
		guard UIDevice.current.userInterfaceIdiom == .pad else {
			let hostingController = UIHostingController(rootView: rootView)
			hostingController.modalPresentationStyle = .formSheet
			if let phoneContentSize {
				hostingController.preferredContentSize = phoneContentSize
			}
			return hostingController
		}
		// At compact width the system shows its usual sheet.
		let hostingController = TallSheetHostingController(rootView: rootView)
		hostingController.modalPresentationStyle = .formSheet
		if let presenter {
			let windowSize = presenter.view.window?.bounds.size ?? presenter.view.bounds.size
			hostingController.preferredContentSize = size(forWindowSize: windowSize)
		}
		return hostingController
	}
}

/// A tall sheet's controller. The size follows the window when it rotates or is resized. A size the
/// window can't fit is cut down by the system, and at compact width (Split View, Stage Manager) the
/// system shows its usual sheet and ignores the size.
final class TallSheetHostingController<Content: View>: UIHostingController<Content> {

	override func viewIsAppearing(_ animated: Bool) {
		super.viewIsAppearing(animated)
		updateSheetSize()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updateSheetSize()
	}

	override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
		super.viewWillTransition(to: size, with: coordinator)
		coordinator.animate(alongsideTransition: nil) { [weak self] _ in
			Task { @MainActor [weak self] in
				self?.updateSheetSize()
			}
		}
	}

	/// Depends only on the window's size, so setting it from layout settles at once.
	private func updateSheetSize() {
		guard let windowSize = view.window?.bounds.size else {
			return
		}
		let sheetSize = TallSheet.size(forWindowSize: windowSize)
		guard preferredContentSize != sheetSize else {
			return
		}
		preferredContentSize = sheetSize
	}
}
