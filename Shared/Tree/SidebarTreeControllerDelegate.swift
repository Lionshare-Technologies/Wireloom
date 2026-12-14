//
//  SidebarTreeControllerDelegate.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 7/24/16.
//  Copyright © 2016 Ranchero Software, LLC. All rights reserved.
//

import Foundation
import RSTree
import Articles
import Account

@MainActor final class SidebarTreeControllerDelegate: TreeControllerDelegate {
	private var filterExceptions = Set<SidebarItemIdentifier>()
	var isReadFiltered = false

	/// Wireloom: smart feeds left out of the tree. The iOS tab layout’s Feeds tab leaves out Stories and
	/// Coverage Gaps, which have their own tabs. Empty on Mac and in the iOS classic layout.
	var excludedSmartFeedIDs = Set<SidebarItemIdentifier>()

	/// Wireloom: when set, the tree is this one smart feed and no accounts: the list behind an iOS
	/// Stories or Coverage Gaps tab. It is in the tree whether or not the sidebar shows it.
	var onlySmartFeed: SidebarItem?

	/// Wireloom: true for an empty tree: the list behind the iOS Search tab.
	var isTreeEmpty = false

	func addFilterException(_ feedID: SidebarItemIdentifier) {
		filterExceptions.insert(feedID)
	}

	func resetFilterExceptions() {
		filterExceptions = Set<SidebarItemIdentifier>()
	}

	func treeController(treeController: TreeController, childNodesFor node: Node) -> [Node]? {
		if node.isRoot {
			return childNodesForRootNode(node)
		}
		if node.representedObject is Container {
			return childNodesForContainerNode(node)
		}
		if node.representedObject is SmartFeedsController {
			return childNodesForSmartFeeds(node)
		}

		return nil
	}
}

private extension SidebarTreeControllerDelegate {

	func childNodesForRootNode(_ rootNode: Node) -> [Node]? {
		var topLevelNodes = [Node]()

		if isTreeEmpty {
			return topLevelNodes
		}

		if !smartFeedsInTree().isEmpty {
			let smartFeedsNode = rootNode.existingOrNewChildNode(with: SmartFeedsController.shared)
			smartFeedsNode.canHaveChildNodes = true
			smartFeedsNode.isGroupItem = true
			topLevelNodes.append(smartFeedsNode)
		}

		if onlySmartFeed == nil {
			topLevelNodes.append(contentsOf: sortedAccountNodes(rootNode))
		}

		return topLevelNodes
	}

	/// Wireloom: the shown smart feeds, less the excluded ones; or only `onlySmartFeed`.
	func smartFeedsInTree() -> [SidebarItem] {
		if let onlySmartFeed {
			return [onlySmartFeed]
		}
		let shownSmartFeeds = SmartFeedsController.shared.shownSmartFeeds
		guard !excludedSmartFeedIDs.isEmpty else {
			return shownSmartFeeds
		}
		return shownSmartFeeds.filter { smartFeed in
			guard let sidebarItemID = smartFeed.sidebarItemID else {
				return true
			}
			return !excludedSmartFeedIDs.contains(sidebarItemID)
		}
	}

	func childNodesForSmartFeeds(_ parentNode: Node) -> [Node] {
		return smartFeedsInTree().compactMap { (feed) -> Node? in
			// All Smart Feeds should remain visible despite the Hide Read Feeds setting
			return parentNode.existingOrNewChildNode(with: feed as AnyObject)
		}
	}

	func childNodesForContainerNode(_ containerNode: Node) -> [Node]? {
		let container = containerNode.representedObject as! Container

		var children = [AnyObject]()

		for feed in container.topLevelFeeds {
			if let sidebarItemID = feed.sidebarItemID, !(!filterExceptions.contains(sidebarItemID) && isReadFiltered && feed.unreadCount == 0) {
				children.append(feed)
			}
		}

		if let folders = container.folders {
			for folder in folders {
				if let sidebarItemID = folder.sidebarItemID, !(!filterExceptions.contains(sidebarItemID) && isReadFiltered && folder.unreadCount == 0) {
					children.append(folder)
				}
			}
		}

		var updatedChildNodes = [Node]()

		for representedObject in children {

			if let existingNode = containerNode.childNodeRepresentingObject(representedObject) {
				if !updatedChildNodes.contains(existingNode) {
					updatedChildNodes += [existingNode]
					continue
				}
			}

			if let newNode = self.createNode(representedObject: representedObject, parent: containerNode) {
				updatedChildNodes += [newNode]
			}
		}

		return updatedChildNodes.sortedAlphabeticallyWithFoldersAtEnd()
	}

	func createNode(representedObject: Any, parent: Node) -> Node? {
		if let feed = representedObject as? Feed {
			return createNode(feed: feed, parent: parent)
		}

		if let folder = representedObject as? Folder {
			return createNode(folder: folder, parent: parent)
		}

		if let account = representedObject as? Account {
			return createNode(account: account, parent: parent)
		}

		return nil
	}

	func createNode(feed: Feed, parent: Node) -> Node {
		return parent.createChildNode(feed)
	}

	func createNode(folder: Folder, parent: Node) -> Node {
		let node = parent.createChildNode(folder)
		node.canHaveChildNodes = true
		return node
	}

	func createNode(account: Account, parent: Node) -> Node {
		let node = parent.createChildNode(account)
		node.canHaveChildNodes = true
		node.isGroupItem = true
		return node
	}

	func sortedAccountNodes(_ parent: Node) -> [Node] {
		let nodes = AccountManager.shared.sortedActiveAccounts.compactMap { (account) -> Node? in
			let accountNode = parent.existingOrNewChildNode(with: account)
			accountNode.canHaveChildNodes = true
			accountNode.isGroupItem = true
			return accountNode
		}
		return nodes
	}

	func nodeInArrayRepresentingObject(_ nodes: [Node], _ representedObject: AnyObject) -> Node? {
		for oneNode in nodes {
			if oneNode.representedObject === representedObject {
				return oneNode
			}
		}
		return nil
	}
}
