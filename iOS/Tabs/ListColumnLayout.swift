//
//  ListColumnLayout.swift
//  Wireloom
//
//  On a wide window (an iPad at full width, mostly) a list's rows sit in a
//  centred column instead of stretching across the window. One place works
//  out the inset; each list's compositional layout section provider uses it.
//  Not the readable content guide, whose width changes with the text size.
//

import UIKit

@MainActor enum ListColumnLayout {

	/// The widest a list's rows get.
	static let maximumWidth: CGFloat = 700

	/// The inset at each side of a list `availableWidth` wide. `standardInset` is the inset the list
	/// has anyway, which stays as it is until the rows would be wider than `maximumWidth`.
	static func horizontalInset(availableWidth: CGFloat, standardInset: CGFloat) -> CGFloat {
		max(standardInset, (availableWidth - maximumWidth) / 2)
	}

	/// Holds a list section to the column. The section's own insets are its standard ones. Its headers
	/// and footers, which a list section lays out apart from its rows, move in by as much as the rows do.
	static func apply(to section: NSCollectionLayoutSection, layoutEnvironment: NSCollectionLayoutEnvironment) {
		// The width inside the safe area, so the column is centred in what can be seen.
		let availableWidth = layoutEnvironment.container.effectiveContentSize.width
		let standardInsets = section.contentInsets
		let leading = horizontalInset(availableWidth: availableWidth, standardInset: standardInsets.leading)
		let trailing = horizontalInset(availableWidth: availableWidth, standardInset: standardInsets.trailing)
		let addedLeading = leading - standardInsets.leading
		let addedTrailing = trailing - standardInsets.trailing
		guard addedLeading > 0 || addedTrailing > 0 else {
			return
		}

		var sectionInsets = standardInsets
		sectionInsets.leading = leading
		sectionInsets.trailing = trailing
		section.contentInsets = sectionInsets

		for boundarySupplementaryItem in section.boundarySupplementaryItems {
			var itemInsets = boundarySupplementaryItem.contentInsets
			itemInsets.leading += addedLeading
			itemInsets.trailing += addedTrailing
			boundarySupplementaryItem.contentInsets = itemInsets
		}
	}

	/// The frame of the column in a list's own coordinates, for a view the list holds that isn't a row
	/// (the Coverage Gaps tip). Nil when the list is no wider than the column, and nothing changes.
	static func columnFrame(in collectionView: UICollectionView) -> (minX: CGFloat, width: CGFloat)? {
		let availableWidth = layoutWidth(of: collectionView)
		let inset = horizontalInset(availableWidth: availableWidth, standardInset: 0)
		guard inset > 0 else {
			return nil
		}
		return (collectionView.safeAreaInsets.left + inset, availableWidth - inset * 2)
	}

	/// The width a list's column depends on. When it changes, the list's layout is invalidated.
	static func layoutWidth(of collectionView: UICollectionView) -> CGFloat {
		let safeAreaInsets = collectionView.safeAreaInsets
		return collectionView.bounds.width - safeAreaInsets.left - safeAreaInsets.right
	}
}
