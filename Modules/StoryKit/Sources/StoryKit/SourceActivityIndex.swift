//
//  SourceActivityIndex.swift
//  StoryKit
//

import Foundation

/// When each source published, for telling which of the user's sources
/// were publishing at the time of a story (Technotes/CoverageGapsDesign.md
/// 3.1 and 3.7).
///
/// Built from every story the pipeline keeps, single-source stories
/// included, so every article of every feed that reached the pipeline counts.
public struct SourceActivityIndex: Sendable, Hashable {

	/// Article dates by source ID, sorted from earliest to latest.
	private let datesBySourceID: [String: [Date]]

	public static let empty = SourceActivityIndex(datesBySourceID: [:])

	/// `datesBySourceID` may be in any order; it is sorted here.
	public init(datesBySourceID: [String: [Date]]) {
		var sorted = [String: [Date]]()
		sorted.reserveCapacity(datesBySourceID.count)
		for (sourceID, dates) in datesBySourceID where !dates.isEmpty {
			sorted[sourceID] = dates.sorted()
		}
		self.datesBySourceID = sorted
	}

	/// Every member of every story, by its `feedID`.
	public init(stories: [Story]) {
		var dates = [String: [Date]]()
		for story in stories {
			for member in story.members {
				dates[member.feedID, default: []].append(member.date)
			}
		}
		self.init(datesBySourceID: dates)
	}

	/// The earliest date the source published on or after `start` and on or
	/// before `end`, or nil when it published nothing in that span.
	public func firstDate(of sourceID: String, onOrAfter start: Date, onOrBefore end: Date) -> Date? {
		guard let dates = datesBySourceID[sourceID], start <= end else {
			return nil
		}
		let index = Self.firstIndex(in: dates, notBefore: start)
		guard index < dates.count else {
			return nil
		}
		let date = dates[index]
		return date <= end ? date : nil
	}

	/// Whether the source published anything from `start` through `end`.
	public func didPublish(_ sourceID: String, from start: Date, through end: Date) -> Bool {
		firstDate(of: sourceID, onOrAfter: start, onOrBefore: end) != nil
	}

	/// The source's most recent article on or before `date`, or nil when
	/// none is known.
	public func latestDate(of sourceID: String, onOrBefore date: Date) -> Date? {
		guard let dates = datesBySourceID[sourceID] else {
			return nil
		}
		let index = Self.firstIndex(in: dates, after: date)
		guard index > 0 else {
			return nil
		}
		return dates[index - 1]
	}

	/// The number of sources with at least one date.
	public var sourceCount: Int {
		datesBySourceID.count
	}
}

private extension SourceActivityIndex {

	/// The index of the first date that is not before `date`.
	static func firstIndex(in dates: [Date], notBefore date: Date) -> Int {
		var low = 0
		var high = dates.count
		while low < high {
			let middle = (low + high) / 2
			if dates[middle] < date {
				low = middle + 1
			} else {
				high = middle
			}
		}
		return low
	}

	/// The index of the first date that is after `date`.
	static func firstIndex(in dates: [Date], after date: Date) -> Int {
		var low = 0
		var high = dates.count
		while low < high {
			let middle = (low + high) / 2
			if dates[middle] <= date {
				low = middle + 1
			} else {
				high = middle
			}
		}
		return low
	}
}
