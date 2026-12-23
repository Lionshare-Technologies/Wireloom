//
//  StoryListNewness.swift
//  StoryKit
//
//  What is new in the Stories and Coverage Gaps lists (Technotes/ReadingModel.md).
//  A story is new for a list when it first entered that list after the list's
//  marker, and the reader has not opened it. The app keeps, per list, when each
//  story entered it (`StoryListEntries`) and the marker; this file holds the
//  rules, so they can be tested without the app.
//

import Foundation

/// Which new stories make a list's tab or sidebar row show its dot.
public enum StoryDotScope: String, CaseIterable, Sendable {
	/// Only new stories that pass the list's own filter.
	case currentFilter
	/// New stories with a topic the reader follows, whatever the list's filter.
	case followedTopics
	/// Every new story in the list, whatever its filter.
	case allStories

	public static let standard = StoryDotScope.currentFilter
}

/// When each story first entered one list. A story keeps its time for as long
/// as it exists, whether or not it is still listed, so a story that leaves a
/// list and comes back (a coverage gap that closes and opens again) is not new
/// again.
public struct StoryListEntries: Sendable, Hashable, Codable {

	public private(set) var enteredAtByStoryID: [String: Date]

	public init(enteredAtByStoryID: [String: Date] = [:]) {
		self.enteredAtByStoryID = enteredAtByStoryID
	}

	public var count: Int {
		enteredAtByStoryID.count
	}

	public func enteredAt(_ storyID: String) -> Date? {
		enteredAtByStoryID[storyID]
	}

	/// Records `now` for every listed story that has no time yet. A story that
	/// took over stories that were already in the list (stories merge as they
	/// converge) takes the earliest of their times instead: it is not new.
	/// `predecessorStoryIDs` is asked only about stories without a time, and
	/// names the stories the story's articles belonged to before.
	///
	/// Returns the IDs that were added.
	@discardableResult
	public mutating func record(listedStoryIDs: some Sequence<String>, now: Date, predecessorStoryIDs: (String) -> Set<String> = { _ in [] }) -> Set<String> {
		var addedStoryIDs = Set<String>()
		for storyID in listedStoryIDs where enteredAtByStoryID[storyID] == nil {
			let inheritedDate = predecessorStoryIDs(storyID).compactMap { enteredAtByStoryID[$0] }.min()
			enteredAtByStoryID[storyID] = inheritedDate ?? now
			addedStoryIDs.insert(storyID)
		}
		return addedStoryIDs
	}

	/// Forgets stories that no longer exist. Returns true when any was forgotten.
	@discardableResult
	public mutating func removeStories(notIn existingStoryIDs: (String) -> Bool) -> Bool {
		let countBefore = enteredAtByStoryID.count
		enteredAtByStoryID = enteredAtByStoryID.filter { existingStoryIDs($0.key) }
		return enteredAtByStoryID.count != countBefore
	}
}

/// The stored entry times of every list, by list identifier, as the app saves
/// them. Version 1.
public struct StoryListEntriesFile: Sendable, Hashable, Codable {

	public static let currentVersion = 1

	public var version: Int
	public var lists: [String: StoryListEntries]

	public init(lists: [String: StoryListEntries] = [:]) {
		self.version = Self.currentVersion
		self.lists = lists
	}

	/// The first launch after updating from a version without entry times:
	/// every story listed now counts as entered long ago, so nothing is new
	/// and no dot or line shows until stories arrive.
	public static func seeded(listedStoryIDsByList: [String: [String]]) -> StoryListEntriesFile {
		var lists = [String: StoryListEntries]()
		for (listID, storyIDs) in listedStoryIDsByList {
			var entries = StoryListEntries()
			entries.record(listedStoryIDs: storyIDs, now: .distantPast)
			lists[listID] = entries
		}
		return StoryListEntriesFile(lists: lists)
	}
}

/// The rules for new stories, the line above the first seen story and the
/// count of stories that arrived while the reader was scrolled down.
public enum StoryListNewness {

	/// True when the story entered the list after `marker`. With no marker
	/// (the list was never visited), every story with a time counts, except
	/// those seeded as entered long ago.
	public static func isNew(enteredAt: Date?, marker: Date?) -> Bool {
		guard let enteredAt else {
			return false
		}
		return enteredAt > (marker ?? .distantPast)
	}

	/// The listed stories that are new since `marker` and not opened, in the
	/// list's order.
	public static func newStoryIDs(orderedStoryIDs: [String], entries: StoryListEntries, marker: Date?, openedStoryIDs: (String) -> Bool) -> [String] {
		orderedStoryIDs.filter { storyID in
			isNew(enteredAt: entries.enteredAt(storyID), marker: marker) && !openedStoryIDs(storyID)
		}
	}

	/// The story the "New since your last visit" line goes above: the first
	/// seen story after the last new one, so that every new story is above the
	/// line and only seen stories are below it. Nil when the list has no new
	/// story, or no seen story below the new ones.
	///
	/// A seen story that gained an article can sort above new stories; it
	/// stays above the line.
	public static func boundaryStoryID(orderedStoryIDs: [String], newStoryIDs: Set<String>) -> String? {
		guard !newStoryIDs.isEmpty, let lastNewIndex = orderedStoryIDs.lastIndex(where: { newStoryIDs.contains($0) }) else {
			return nil
		}
		let nextIndex = orderedStoryIDs.index(after: lastNewIndex)
		guard nextIndex < orderedStoryIDs.endIndex else {
			return nil
		}
		return orderedStoryIDs[nextIndex]
	}

	/// How many listed stories arrived after `since` and are not opened: the
	/// "N new stories" capsule. Zero while the list is at its top.
	public static func pendingCount(orderedStoryIDs: [String], entries: StoryListEntries, since: Date?, isAtTop: Bool, openedStoryIDs: (String) -> Bool) -> Int {
		guard !isAtTop else {
			return 0
		}
		return orderedStoryIDs.count(where: { storyID in
			isNew(enteredAt: entries.enteredAt(storyID), marker: since) && !openedStoryIDs(storyID)
		})
	}

	/// Whether the dot shows. `listedStoryIDs` are the stories the list shows
	/// with its filter; `allStoryIDs` every story of the list.
	public static func hasNewStories(scope: StoryDotScope, listedStoryIDs: [String], allStoryIDs: [String], entries: StoryListEntries, marker: Date?, openedStoryIDs: (String) -> Bool, hasFollowedTopic: (String) -> Bool) -> Bool {
		let candidates: [String]
		switch scope {
		case .currentFilter:
			candidates = listedStoryIDs
		case .followedTopics, .allStories:
			candidates = allStoryIDs
		}
		return candidates.contains { storyID in
			guard isNew(enteredAt: entries.enteredAt(storyID), marker: marker), !openedStoryIDs(storyID) else {
				return false
			}
			return scope != .followedTopics || hasFollowedTopic(storyID)
		}
	}
}

/// Stories older than the retention are kept only while saved. Lists other
/// than Saved leave them out.
public enum StoryRetention {

	/// `stories`, newest activity first, without those whose newest article is
	/// before `cutoff`. Only the tail is examined.
	public static func storiesEndingOnOrAfter(_ cutoff: Date, in stories: [Story]) -> [Story] {
		var endIndex = stories.endIndex
		while endIndex > stories.startIndex && stories[stories.index(before: endIndex)].endDate < cutoff {
			endIndex = stories.index(before: endIndex)
		}
		if endIndex == stories.endIndex {
			return stories
		}
		return Array(stories[stories.startIndex..<endIndex])
	}
}
