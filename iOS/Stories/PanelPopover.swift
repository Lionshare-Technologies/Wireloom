//
//  PanelPopover.swift
//  Wireloom
//
//  What the AI Summary and Coverage Gap panels share as popovers on iPad:
//  an opaque background, so the article does not show through the panel's
//  text, and a height limit that leaves the window some margin.
//

import UIKit

@MainActor enum PanelPopover {

	/// Room left in the window for the popover's arrow, what it points at and the bars.
	private static let windowMargin: CGFloat = 160.0

	/// The tallest the popover may be in a window of `windowHeight`.
	static func maximumHeight(forWindowHeight windowHeight: CGFloat?) -> CGFloat {
		guard let windowHeight else {
			return SummaryPanelMetrics.popoverMaximumHeight
		}
		let availableHeight = max(SummaryPanelMetrics.popoverMinimumHeight, windowHeight - windowMargin)
		return min(SummaryPanelMetrics.popoverMaximumHeight, availableHeight)
	}

	/// The background of the panel's controller: opaque in a popover. In a sheet it is clear on
	/// iOS 26, where the system's glass sheet shows through; before that it stays as it is,
	/// the hosting controller's own opaque background.
	static func applyBackground(to viewController: UIViewController, isPopover: Bool) {
		if isPopover {
			viewController.view.backgroundColor = UIColor.systemBackground
			viewController.popoverPresentationController?.backgroundColor = UIColor.systemBackground
		} else if #available(iOS 26, *) {
			viewController.view.backgroundColor = UIColor.clear
		}
	}
}
