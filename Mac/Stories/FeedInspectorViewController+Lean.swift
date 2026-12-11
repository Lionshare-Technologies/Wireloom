//
//  FeedInspectorViewController+Lean.swift
//  Wireloom
//
//  Adds the lean picker to the feed inspector in code, so the inspector's
//  xib stays as it is upstream.
//

import AppKit

extension FeedInspectorViewController {

	private static let leanPickerMargin: CGFloat = 20.0

	/// Puts the lean picker between the checkboxes and the Home Page section.
	/// The xib spaces those two with one constraint, which is replaced by
	/// constraints to the picker's top and bottom.
	func installLeanPicker() {
		guard leanPickerView.superview == nil, let readerViewAlwaysEnabledCheckBox else {
			return
		}
		let spacingConstraint = view.constraints.first { constraint in
			constraint.firstAttribute == .top && constraint.secondAttribute == .bottom && constraint.secondItem === readerViewAlwaysEnabledCheckBox
		}
		guard let spacingConstraint, let viewBelow = spacingConstraint.firstItem as? NSView else {
			return
		}
		spacingConstraint.isActive = false

		leanPickerView.translatesAutoresizingMaskIntoConstraints = false
		view.addSubview(leanPickerView)
		NSLayoutConstraint.activate([
			leanPickerView.topAnchor.constraint(equalTo: readerViewAlwaysEnabledCheckBox.bottomAnchor, constant: Self.leanPickerMargin),
			leanPickerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Self.leanPickerMargin),
			view.trailingAnchor.constraint(equalTo: leanPickerView.trailingAnchor, constant: Self.leanPickerMargin),
			viewBelow.topAnchor.constraint(equalTo: leanPickerView.bottomAnchor, constant: Self.leanPickerMargin)
		])
	}
}
