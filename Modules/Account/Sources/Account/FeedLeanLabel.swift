//
//  FeedLeanLabel.swift
//  Account
//
//  Wireloom: a feed's lean label (for example Lean Left on the political
//  axis), stored as three columns in the feedSettings table.
//

import Foundation
import RSCore
import RSParser

/// Who set a feed's lean label.
public enum FeedLeanSource: String, Sendable, Hashable, CaseIterable {
	/// The user chose it.
	case user
	/// It came from the bundled starter table. The app may replace it with a
	/// newer suggestion; it never replaces a `user` label.
	case suggested
}

/// A feed's lean: an axis ID and a position ID on that axis (StoryKit's
/// `LeanLabel` format, such as "political-5" and "lean-left"), plus who set it.
///
/// Lean labels are local metadata. They are stored in each account's
/// FeedSettings.db on this device only: they are not sent to sync services
/// (Feedbin, Feedly and the others) or to iCloud, so other devices do not see
/// them. If a sync service removes a feed and adds it back, its settings are
/// cleared and the label goes with them. OPML export and import carry the
/// labels between devices and accounts.
public struct FeedLeanLabel: Sendable, Hashable {

	public let axisID: String
	public let positionID: String
	public let source: FeedLeanSource

	public init(axisID: String, positionID: String, source: FeedLeanSource) {
		self.axisID = axisID
		self.positionID = positionID
		self.source = source
	}
}

// MARK: - Feed

public extension Feed {

	/// The feed's lean label, or nil when it has none. Setting nil also
	/// forgets that the user removed a label, so suggestions can fill it again;
	/// use `removeLeanLabelByUser()` when the user removes it.
	var leanLabel: FeedLeanLabel? {
		get {
			guard let axisID = settings.leanAxisID, let positionID = settings.leanPositionID, !axisID.isEmpty, !positionID.isEmpty else {
				return nil
			}
			let source = settings.leanSource.flatMap(FeedLeanSource.init(rawValue:)) ?? .user
			return FeedLeanLabel(axisID: axisID, positionID: positionID, source: source)
		}
		set {
			settings.setLean(axisID: newValue?.axisID, positionID: newValue?.positionID, source: newValue?.source.rawValue)
		}
	}

	/// Records that the user removed the label, so a suggestion does not put one back.
	func removeLeanLabelByUser() {
		settings.setLean(axisID: nil, positionID: nil, source: FeedLeanSource.user.rawValue)
	}

	/// True when the user removed this feed's label on purpose.
	var isLeanLabelRemovedByUser: Bool {
		leanLabel == nil && settings.leanSource == FeedLeanSource.user.rawValue
	}

	/// True when a suggested label may be written: the feed has no label and
	/// the user did not remove one, or its label is itself a suggestion.
	var acceptsSuggestedLeanLabel: Bool {
		guard let currentLabel = leanLabel else {
			return !isLeanLabelRemovedByUser
		}
		return currentLabel.source == .suggested
	}
}

// MARK: - OPML

/// Custom OPML outline attributes that carry a feed's lean label through
/// export and import. Other OPML readers ignore attributes they do not know.
public enum FeedLeanOPMLAttribute {

	public static let axisID = "wireloom_leanAxis"
	public static let positionID = "wireloom_leanPosition"
	public static let source = "wireloom_leanSource"

	/// The attributes for `label`, each with a leading space, ready to go
	/// inside an `<outline>` tag. Empty when `label` is nil.
	public static func attributesString(for label: FeedLeanLabel?) -> String {
		guard let label else {
			return ""
		}
		let escapedAxisID = label.axisID.escapingSpecialXMLCharacters
		let escapedPositionID = label.positionID.escapingSpecialXMLCharacters
		return " \(Self.axisID)=\"\(escapedAxisID)\" \(Self.positionID)=\"\(escapedPositionID)\" \(Self.source)=\"\(label.source.rawValue)\""
	}

	/// The label carried by an outline's attributes, or nil when it has none.
	/// A missing or unknown source is read as `user`: a label someone wrote
	/// into an OPML file by hand is their own choice.
	public static func label(from attributes: [String: String]?) -> FeedLeanLabel? {
		guard let attributes,
			  let labelAxisID = value(forKey: Self.axisID, in: attributes),
			  let labelPositionID = value(forKey: Self.positionID, in: attributes) else {
			return nil
		}
		let labelSource = value(forKey: Self.source, in: attributes).flatMap(FeedLeanSource.init(rawValue:)) ?? .user
		return FeedLeanLabel(axisID: labelAxisID, positionID: labelPositionID, source: labelSource)
	}

	/// The lean labels in a tree of OPML items, by feed URL, including feeds inside folders.
	public static func labelsByFeedURL(in items: [OPMLItem]) -> [String: FeedLeanLabel] {
		var labels = [String: FeedLeanLabel]()
		addLabels(in: items, to: &labels)
		return labels
	}

	/// A form of a feed URL for matching an imported feed with the feed a sync
	/// service created for it, which may differ in scheme, a leading "www."
	/// or a trailing slash.
	public static func matchingKey(forFeedURL feedURL: String) -> String {
		var key = feedURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		if key.hasPrefix("https://") {
			key.removeFirst(8)
		} else if key.hasPrefix("http://") {
			key.removeFirst(7)
		}
		if key.hasPrefix("www.") {
			key.removeFirst(4)
		}
		while key.hasSuffix("/") {
			key.removeLast()
		}
		return key
	}

	private static func addLabels(in items: [OPMLItem], to labels: inout [String: FeedLeanLabel]) {
		for item in items {
			if let feedURL = item.feedSpecifier?.feedURL, let outlineLabel = Self.label(from: item.attributes) {
				labels[feedURL] = outlineLabel
			}
			if let children = item.children {
				addLabels(in: children, to: &labels)
			}
		}
	}

	private static func value(forKey key: String, in attributes: [String: String]) -> String? {
		var foundValue = attributes[key]
		if foundValue == nil {
			for (candidateKey, candidateValue) in attributes where candidateKey.caseInsensitiveCompare(key) == .orderedSame {
				foundValue = candidateValue
				break
			}
		}
		guard let trimmed = foundValue?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
			return nil
		}
		return trimmed
	}
}

// MARK: - Account

extension Account {

	/// Lean labels in an OPML file the user is importing, by feed URL. Empty
	/// when the file cannot be read or carries no labels.
	static func leanLabelsByFeedURL(inOPMLFileAt fileURL: URL) -> [String: FeedLeanLabel] {
		guard let data = try? Data(contentsOf: fileURL) else {
			return [:]
		}
		let parserData = ParserData(url: fileURL.absoluteString, data: data)
		guard let document = try? OPMLParser.parseOPML(with: parserData), let items = document.children else {
			return [:]
		}
		return FeedLeanOPMLAttribute.labelsByFeedURL(in: items)
	}

	/// Gives imported lean labels to this account's feeds with matching URLs.
	/// An imported suggestion never replaces a label the user chose, or
	/// brings back one the user removed.
	func applyImportedLeanLabels(_ labelsByFeedURL: [String: FeedLeanLabel]) {
		guard !labelsByFeedURL.isEmpty else {
			return
		}
		var labelsByMatchingKey = [String: FeedLeanLabel]()
		for (feedURL, label) in labelsByFeedURL {
			labelsByMatchingKey[FeedLeanOPMLAttribute.matchingKey(forFeedURL: feedURL)] = label
		}

		for feed in flattenedFeeds() {
			guard let label = labelsByFeedURL[feed.url] ?? labelsByMatchingKey[FeedLeanOPMLAttribute.matchingKey(forFeedURL: feed.url)] else {
				continue
			}
			if label.source == .suggested && !feed.acceptsSuggestedLeanLabel {
				continue
			}
			feed.leanLabel = label
		}
	}
}
