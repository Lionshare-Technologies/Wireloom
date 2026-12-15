//
//  ShownRowTracker.swift
//  Wireloom
//
//  Mark as Read “When opened or shown in the Timeline”: an unread row is marked
//  read once it has been shown in the list for `MarkReadWhenShown.interval`
//  without a break. The timelines say which rows are shown now; this keeps
//  when each of them started being shown and says which are due.
//

import Foundation
import CoreGraphics

enum MarkReadWhenShown {

	/// How long an unread row must be shown before it is marked read.
	static let interval: TimeInterval = 1.0

	/// How much of a row’s height must be in the visible part of the list for the row to count as shown.
	static let minimumVisibleFraction: CGFloat = 0.5

	/// True when at least `minimumVisibleFraction` of the row’s height is inside `visibleRect`.
	/// Both rects are in the same coordinates. Only the vertical extent matters.
	static func isShown(rowFrame: CGRect, visibleRect: CGRect) -> Bool {
		guard rowFrame.height > 0, visibleRect.height > 0 else {
			return false
		}
		let visibleHeight = min(rowFrame.maxY, visibleRect.maxY) - max(rowFrame.minY, visibleRect.minY)
		return visibleHeight >= rowFrame.height * minimumVisibleFraction
	}
}

/// When each shown row started being shown. Times are seconds on one steady clock,
/// such as `ProcessInfo.systemUptime`.
struct ShownRowTracker<Key: Hashable> {

	private var shownSince = [Key: TimeInterval]()
	private let interval: TimeInterval

	init(interval: TimeInterval = MarkReadWhenShown.interval) {
		self.interval = interval
	}

	var isEmpty: Bool {
		shownSince.isEmpty
	}

	/// Rows in `shownKeys` keep the time they started being shown, or start now.
	/// Rows not in it are no longer shown, so their time is dropped: shown again later, they start over.
	mutating func update(shownKeys: Set<Key>, now: TimeInterval) {
		shownSince = shownSince.filter { shownKeys.contains($0.key) }
		for key in shownKeys where shownSince[key] == nil {
			shownSince[key] = now
		}
	}

	/// When the row that has been shown longest is due. Nil when no row is shown.
	var nextDueTime: TimeInterval? {
		shownSince.values.min().map { $0 + interval }
	}

	/// Removes and returns the rows shown for `interval` or longer by `now`.
	mutating func removeDueKeys(now: TimeInterval) -> Set<Key> {
		let dueKeys = Set(shownSince.filter { $0.value + interval <= now }.keys)
		for key in dueKeys {
			shownSince[key] = nil
		}
		return dueKeys
	}

	mutating func removeAll() {
		shownSince.removeAll()
	}
}
