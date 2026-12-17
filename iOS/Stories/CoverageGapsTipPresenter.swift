//
//  CoverageGapsTipPresenter.swift
//  Wireloom
//
//  Puts the Coverage Gaps tip (CoverageGapsTipView.swift) above the
//  timeline's rows without touching its data source: the collection view's
//  top content inset grows by the tip's height, and the tip sits in that
//  room as a subview of the collection view, so it scrolls with the rows.
//  Rows, selection, keyboard navigation and the unread count are unchanged.
//

import UIKit
import SwiftUI

@MainActor final class CoverageGapsTipPresenter {

	private var hostingController: UIHostingController<CoverageGapsTipView>?
	/// The room added to the collection view's top content inset.
	private var addedInset: CGFloat = 0.0

	/// Shows the tip in `collectionView`, or takes it away.
	func update(isShown: Bool, in collectionView: UICollectionView, parent: UIViewController, dismiss: @escaping () -> Void) {
		if isShown {
			show(in: collectionView, parent: parent, dismiss: dismiss)
		} else {
			remove(from: collectionView)
		}
	}

	/// Sizes the tip to the list's width (its column's, on a wide window) and text size, and makes room for it.
	func layout(in collectionView: UICollectionView) {
		guard let hostingController else {
			return
		}
		// On a wide window the tip is in the rows' centred column (ListColumnLayout).
		let column = ListColumnLayout.columnFrame(in: collectionView)
		let width = column?.width ?? collectionView.bounds.width
		guard width > 0.0 else {
			return
		}
		let fittingSize = hostingController.sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
		let height = ceil(fittingSize.height)
		let frame = CGRect(x: column?.minX ?? 0.0, y: -height, width: width, height: height)
		if hostingController.view.frame != frame {
			hostingController.view.frame = frame
		}
		setAddedInset(height, in: collectionView)
	}
}

private extension CoverageGapsTipPresenter {

	func show(in collectionView: UICollectionView, parent: UIViewController, dismiss: @escaping () -> Void) {
		guard hostingController == nil else {
			return
		}
		let tipController = UIHostingController(rootView: CoverageGapsTipView(dismiss: dismiss))
		tipController.view.backgroundColor = UIColor.clear
		parent.addChild(tipController)
		collectionView.addSubview(tipController.view)
		tipController.didMove(toParent: parent)
		hostingController = tipController
		layout(in: collectionView)
	}

	func remove(from collectionView: UICollectionView) {
		guard let hostingController else {
			return
		}
		hostingController.willMove(toParent: nil)
		hostingController.view.removeFromSuperview()
		hostingController.removeFromParent()
		self.hostingController = nil
		setAddedInset(0.0, in: collectionView)
	}

	/// Changes the top inset by the difference. When the list is scrolled to its top, it stays
	/// there, so the tip comes into view and leaves with the inset.
	func setAddedInset(_ inset: CGFloat, in collectionView: UICollectionView) {
		let delta = inset - addedInset
		guard abs(delta) > 0.5 else {
			return
		}
		let isAtTop = collectionView.contentOffset.y <= -collectionView.adjustedContentInset.top + 1.0
		var contentInset = collectionView.contentInset
		contentInset.top += delta
		collectionView.contentInset = contentInset
		addedInset = inset
		if isAtTop {
			collectionView.contentOffset = CGPoint(x: collectionView.contentOffset.x, y: -collectionView.adjustedContentInset.top)
		}
	}
}
