//
//  FeedInspectorViewController+Lean.swift
//  Wireloom
//
//  Adds a Lean row to the feed inspector in code, so the inspector's
//  storyboard stays as it is upstream. The row is the last one in the first
//  section, after the storyboard's own rows, and opens the lean picker.
//
//  The inspector's table has static cells. UITableViewController answers
//  for the storyboard's rows itself, from an array of those rows, and
//  raises an exception when asked about a row that is not in it. So the
//  Lean row must never reach UITableViewController:
//
//  1. Every table view method that takes an index path and that
//     UITableViewController is known to implement is overridden, here or in
//     FeedInspectorViewController.swift, and answers for the Lean row itself.
//  2. At run time, `LeanRowSafety` lists the index path methods this
//     version of UIKit really implements in UITableViewController. If one
//     of them is not overridden, the Lean row is left out, so the table has
//     only the storyboard's rows and nothing can go wrong. The label can
//     still be set in Settings > Stories > Feed Lean Labels.
//

import UIKit
import os
import ObjectiveC
import RSCore
import Account

extension FeedInspectorViewController {

	/// The Lean row is in the section with the name and the switches.
	static let leanRowSection = 0

	/// False when UIKit could ask UITableViewController about the Lean row. See the top of this file.
	static let showsLeanRow: Bool = {
		let uncoveredSelectorNames = LeanRowSafety.uncoveredSelectorNames(in: FeedInspectorViewController.self)
		if uncoveredSelectorNames.isEmpty {
			return true
		}
		let names = uncoveredSelectorNames.joined(separator: ", ")
		LeanRowSafety.logger.error("FeedInspector: Lean row left out because these methods are not overridden: \(names, privacy: .public)")
		return false
	}()

	/// 1 when the Lean row is shown, otherwise 0.
	var leanRowCount: Int {
		Self.showsLeanRow ? 1 : 0
	}

	/// The Lean row comes right after the storyboard's rows. Nil when the row is not shown.
	var leanRowIndexPath: IndexPath? {
		guard Self.showsLeanRow else {
			return nil
		}
		let staticRowCount = super.tableView(tableView, numberOfRowsInSection: Self.leanRowSection)
		return IndexPath(row: staticRowCount, section: Self.leanRowSection)
	}

	func leanCell() -> UITableViewCell {
		let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
		var content = UIListContentConfiguration.valueCell()
		content.text = NSLocalizedString("Lean", comment: "Title of the lean picker in the feed inspector")
		content.secondaryText = feed.leanState.summaryText
		cell.contentConfiguration = content
		cell.accessoryType = .disclosureIndicator
		cell.accessibilityTraits = .button
		return cell
	}

	func showLeanPicker() {
		let leanPickerViewController = FeedLeanPickerViewController(feed: feed)
		navigationController?.pushViewController(leanPickerViewController, animated: true)
	}

	// MARK: - UIViewController

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		// Coming back from the lean picker, the row shows the new label.
		guard let indexPath = leanRowIndexPath else {
			return
		}
		if tableView.numberOfSections > indexPath.section, tableView.numberOfRows(inSection: indexPath.section) > indexPath.row {
			tableView.reloadRows(at: [indexPath], with: .none)
		}
	}

	// MARK: - Table View: methods UITableViewController implements for static cells

	override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
		if indexPath == leanRowIndexPath {
			return UITableView.automaticDimension
		}
		return super.tableView(tableView, heightForRowAt: indexPath)
	}

	override func tableView(_ tableView: UITableView, indentationLevelForRowAt indexPath: IndexPath) -> Int {
		if indexPath == leanRowIndexPath {
			return 0
		}
		return super.tableView(tableView, indentationLevelForRowAt: indexPath)
	}

	// MARK: - Table View: methods UITableViewController may implement
	//
	// Each answers for the Lean row itself. For the storyboard's rows it
	// passes the question on when UITableViewController implements the
	// method, and otherwise gives the answer UIKit uses when the method is
	// not implemented at all, so the storyboard's rows behave as before.

	override func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:estimatedHeightForRowAt:))) {
			return super.tableView(tableView, estimatedHeightForRowAt: indexPath)
		}
		return UITableView.automaticDimension
	}

	override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
		if indexPath == leanRowIndexPath {
			return false
		}
		if LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDataSource.tableView(_:canEditRowAt:))) {
			return super.tableView(tableView, canEditRowAt: indexPath)
		}
		return true
	}

	override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDataSource.tableView(_:canMoveRowAt:))) {
			return super.tableView(tableView, canMoveRowAt: indexPath)
		}
		return false
	}

	override func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:shouldHighlightRowAt:))) {
			return super.tableView(tableView, shouldHighlightRowAt: indexPath)
		}
		return true
	}

	override func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:willSelectRowAt:))) {
			return super.tableView(tableView, willSelectRowAt: indexPath)
		}
		return indexPath
	}

	override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:willDisplay:forRowAt:))) {
			super.tableView(tableView, willDisplay: cell, forRowAt: indexPath)
		}
	}

	override func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt indexPath: IndexPath) {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:didEndDisplaying:forRowAt:))) {
			super.tableView(tableView, didEndDisplaying: cell, forRowAt: indexPath)
		}
	}

	override func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:accessoryButtonTappedForRowWith:))) {
			super.tableView(tableView, accessoryButtonTappedForRowWith: indexPath)
		}
	}

	override func tableView(_ tableView: UITableView, willBeginEditingRowAt indexPath: IndexPath) {
		if indexPath != leanRowIndexPath, LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:willBeginEditingRowAt:))) {
			super.tableView(tableView, willBeginEditingRowAt: indexPath)
		}
	}

	override func tableView(_ tableView: UITableView, didEndEditingRowAt indexPath: IndexPath?) {
		if let indexPath, indexPath == leanRowIndexPath {
			return
		}
		if LeanRowSafety.tableViewControllerImplements(#selector(UITableViewDelegate.tableView(_:didEndEditingRowAt:))) {
			super.tableView(tableView, didEndEditingRowAt: indexPath)
		}
	}
}

// MARK: - LeanRowSafety

/// Checks that UIKit cannot ask UITableViewController about a row the storyboard does not have.
private enum LeanRowSafety {

	static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "FeedInspector")

	/// True when UITableViewController itself implements the method, so calling it on `super` is safe.
	static func tableViewControllerImplements(_ selector: Selector) -> Bool {
		UITableViewController.instancesRespond(to: selector)
	}

	/// The table view methods that take an index path, that UITableViewController
	/// implements itself, and that `inspectorClass` does not override.
	/// UIKit would call UITableViewController's own version of each of these.
	static func uncoveredSelectorNames(in inspectorClass: AnyClass) -> [String] {
		var methodCount: UInt32 = 0
		guard let methods = class_copyMethodList(UITableViewController.self, &methodCount) else {
			return []
		}
		defer {
			free(methods)
		}

		var selectorNames = [String]()
		for index in 0..<Int(methodCount) {
			let method = methods[index]
			let selector = method_getName(method)
			let selectorName = NSStringFromSelector(selector)
			guard selectorName.hasPrefix("tableView:"), selectorName.contains("IndexPath") else {
				continue
			}
			guard let inspectorMethod = class_getInstanceMethod(inspectorClass, selector) else {
				continue
			}
			// Compared as addresses, which works however the SDK declares IMP.
			let inspectorImplementation = unsafeBitCast(method_getImplementation(inspectorMethod), to: Int.self)
			let tableViewControllerImplementation = unsafeBitCast(method_getImplementation(method), to: Int.self)
			if inspectorImplementation == tableViewControllerImplementation {
				selectorNames.append(selectorName)
			}
		}
		return selectorNames
	}
}
