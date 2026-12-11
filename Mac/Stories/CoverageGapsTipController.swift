//
//  CoverageGapsTipController.swift
//  Wireloom
//
//  Puts the Coverage Gaps tip (CoverageGapsTipView.swift) above the
//  timeline: a view at the top of the scroll view's container, pinned to
//  the scroll view's top edge, with the scroll view's top content inset
//  set to its height so the first row (and, in the column layout, the
//  column headers) start below it. The table and its data are unchanged.
//
//  The height is measured at the list's width, as on iOS
//  (CoverageGapsTipPresenter), and measured again whenever the list is
//  laid out (TimelineViewController.viewDidLayout calls `layout()`).
//  The hosting view's own intrinsic size does not account for
//  the sentence wrapping at that width, which left its last line under
//  the first row.
//

import AppKit
import SwiftUI

@MainActor final class CoverageGapsTipController {

	private var hostingController: NSHostingController<CoverageGapsTipView>?
	private var heightConstraint: NSLayoutConstraint?
	private weak var scrollView: NSScrollView?

	/// Shows the tip above `scrollView`, or takes it away.
	func update(isShown: Bool, above scrollView: NSScrollView?, dismiss: @escaping () -> Void) {
		guard isShown, let scrollView, let container = scrollView.superview else {
			remove()
			return
		}
		// The tip is rebuilt when it is no longer in the list's container: removing the
		// scroll view from the container also removes the constraints that tie the tip to it.
		if let hostingController, self.scrollView === scrollView, hostingController.view.superview === container {
			layout()
			return
		}
		remove()

		let tipController = NSHostingController(rootView: CoverageGapsTipView(dismiss: dismiss))
		tipController.sizingOptions = []
		let tipView = tipController.view
		tipView.translatesAutoresizingMaskIntoConstraints = false
		container.addSubview(tipView, positioned: .above, relativeTo: scrollView)
		let newHeightConstraint = tipView.heightAnchor.constraint(equalToConstant: 0.0)
		NSLayoutConstraint.activate([
			tipView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
			tipView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
			tipView.topAnchor.constraint(equalTo: scrollView.topAnchor),
			newHeightConstraint
		])
		hostingController = tipController
		heightConstraint = newHeightConstraint
		self.scrollView = scrollView
		layout()
	}

	/// Measures the tip at the list's width and makes room for it. Does nothing while no tip shows.
	func layout() {
		guard let hostingController, let heightConstraint, let scrollView else {
			return
		}
		let width = scrollView.bounds.width
		guard width > 0.0 else {
			return
		}
		let fittingSize = hostingController.sizeThatFits(in: NSSize(width: width, height: CGFloat.greatestFiniteMagnitude))
		let height = ceil(fittingSize.height)
		if abs(heightConstraint.constant - height) > 0.5 {
			heightConstraint.constant = height
		}
		setTopInset(height)
	}
}

private extension CoverageGapsTipController {

	func remove() {
		hostingController?.view.removeFromSuperview()
		hostingController = nil
		heightConstraint = nil
		if let scrollView {
			scrollView.contentInsets = NSEdgeInsetsZero
			scrollView.automaticallyAdjustsContentInsets = true
		}
		scrollView = nil
	}

	func setTopInset(_ top: CGFloat) {
		guard let scrollView else {
			return
		}
		guard abs(scrollView.contentInsets.top - top) > 0.5 else {
			return
		}
		scrollView.automaticallyAdjustsContentInsets = false
		scrollView.contentInsets = NSEdgeInsets(top: top, left: 0.0, bottom: 0.0, right: 0.0)
	}
}
