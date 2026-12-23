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
//  The Filtered-by bar of a filtered story list
//  (TimelineViewController+StoryFilterBar.swift) is put in the same place.
//  This controller owns the scroll view's top inset for both: the bar says
//  how high it is (`setTopOffset`), the tip starts under it, and the inset
//  is the two heights together.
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
	private var topConstraint: NSLayoutConstraint?
	private weak var scrollView: NSScrollView?
	/// The height of the Filtered-by bar above the tip; 0 when there is none.
	private var topOffset: CGFloat = 0.0

	/// The Filtered-by bar above `scrollView` appeared, went away or was looked at again: the tip
	/// starts `offset` points down, and the list's top inset makes room for both.
	func setTopOffset(_ offset: CGFloat, for scrollView: NSScrollView) {
		topOffset = offset
		if let topConstraint, abs(topConstraint.constant - offset) > 0.5 {
			topConstraint.constant = offset
		}
		if hostingController != nil, self.scrollView === scrollView {
			layout()
		} else {
			Self.setTopInset(offset, of: scrollView)
		}
	}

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
		// Under the toolbar's edge, not the scroll view's: the list reaches up behind the toolbar.
		let newTopConstraint = tipView.topAnchor.constraint(equalTo: scrollView.safeAreaLayoutGuide.topAnchor, constant: topOffset)
		NSLayoutConstraint.activate([
			tipView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
			tipView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
			newTopConstraint,
			newHeightConstraint
		])
		hostingController = tipController
		heightConstraint = newHeightConstraint
		topConstraint = newTopConstraint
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
		Self.setTopInset(topOffset + height, of: scrollView)
	}
}

private extension CoverageGapsTipController {

	func remove() {
		hostingController?.view.removeFromSuperview()
		hostingController = nil
		heightConstraint = nil
		topConstraint = nil
		if let scrollView {
			// The Filtered-by bar, when there is one, keeps its room.
			Self.setTopInset(topOffset, of: scrollView)
		}
		scrollView = nil
	}

	/// Makes `height` points of room above the list, under the toolbar, or with 0 gives the inset
	/// back to the system. A list that was at its top stays at its top.
	///
	/// The list reaches up behind the toolbar, and the system's own inset keeps rows clear of it.
	/// Setting the inset by hand replaces the system's, so the toolbar's share
	/// (`safeAreaInsets.top`) is added here. Without it the tip and the first rows sat partly
	/// behind the toolbar.
	static func setTopInset(_ height: CGFloat, of scrollView: NSScrollView) {
		let top = height > 0.5 ? height + scrollView.safeAreaInsets.top : 0.0
		guard top > 0.5 else {
			if !scrollView.automaticallyAdjustsContentInsets {
				scrollView.contentInsets = NSEdgeInsetsZero
				scrollView.automaticallyAdjustsContentInsets = true
			}
			return
		}
		guard scrollView.automaticallyAdjustsContentInsets || abs(scrollView.contentInsets.top - top) > 0.5 else {
			return
		}
		let clipView = scrollView.contentView
		let wasAtTop = clipView.bounds.minY <= 1.0 - scrollView.contentInsets.top
		scrollView.automaticallyAdjustsContentInsets = false
		scrollView.contentInsets = NSEdgeInsets(top: top, left: 0.0, bottom: 0.0, right: 0.0)
		if wasAtTop {
			clipView.scroll(to: NSPoint(x: clipView.bounds.minX, y: -top))
			scrollView.reflectScrolledClipView(clipView)
		}
	}
}
