//
//  ShownRowTrackerTests.swift
//  NetNewsWireTests
//
//  Tests for Mark as Read “When opened or shown in the Timeline”: which rows
//  count as shown, and which are due to be marked read.
//

import Foundation
import CoreGraphics
import Testing

@testable import NetNewsWire

struct ShownRowTrackerTests {

	private static let visibleRect = CGRect(x: 0, y: 100, width: 320, height: 400)

	// MARK: - Shown

	@Test func rowWhollyInsideIsShown() {
		let row = CGRect(x: 0, y: 200, width: 320, height: 80)
		#expect(MarkReadWhenShown.isShown(rowFrame: row, visibleRect: Self.visibleRect))
	}

	@Test func rowExactlyHalfVisibleIsShown() {
		// Half under the top of the visible area.
		let underTop = CGRect(x: 0, y: 60, width: 320, height: 80)
		#expect(MarkReadWhenShown.isShown(rowFrame: underTop, visibleRect: Self.visibleRect))
		// Half below the bottom of it.
		let belowBottom = CGRect(x: 0, y: 460, width: 320, height: 80)
		#expect(MarkReadWhenShown.isShown(rowFrame: belowBottom, visibleRect: Self.visibleRect))
	}

	@Test func rowLessThanHalfVisibleIsNotShown() {
		let underTop = CGRect(x: 0, y: 59, width: 320, height: 80)
		#expect(!MarkReadWhenShown.isShown(rowFrame: underTop, visibleRect: Self.visibleRect))
		let belowBottom = CGRect(x: 0, y: 461, width: 320, height: 80)
		#expect(!MarkReadWhenShown.isShown(rowFrame: belowBottom, visibleRect: Self.visibleRect))
	}

	@Test func rowOutsideIsNotShown() {
		let above = CGRect(x: 0, y: 0, width: 320, height: 80)
		#expect(!MarkReadWhenShown.isShown(rowFrame: above, visibleRect: Self.visibleRect))
		let below = CGRect(x: 0, y: 600, width: 320, height: 80)
		#expect(!MarkReadWhenShown.isShown(rowFrame: below, visibleRect: Self.visibleRect))
	}

	@Test func rowTallerThanTheVisibleAreaIsShownWhenHalfOfItIsIn() {
		// 400 of 1,000 points in.
		let tallRow = CGRect(x: 0, y: 0, width: 320, height: 1000)
		#expect(!MarkReadWhenShown.isShown(rowFrame: tallRow, visibleRect: Self.visibleRect))
		// 400 of 800 points in.
		let rowHalfIn = CGRect(x: 0, y: 100, width: 320, height: 800)
		#expect(MarkReadWhenShown.isShown(rowFrame: rowHalfIn, visibleRect: Self.visibleRect))
	}

	@Test func emptyRowOrEmptyVisibleAreaIsNotShown() {
		#expect(!MarkReadWhenShown.isShown(rowFrame: CGRect(x: 0, y: 200, width: 320, height: 0), visibleRect: Self.visibleRect))
		#expect(!MarkReadWhenShown.isShown(rowFrame: CGRect(x: 0, y: 200, width: 320, height: 80), visibleRect: CGRect(x: 0, y: 200, width: 320, height: 0)))
	}

	// MARK: - Due

	@Test func rowIsDueAfterTheInterval() {
		var tracker = ShownRowTracker<String>(interval: 1.0)
		tracker.update(shownKeys: ["a"], now: 10.0)
		#expect(tracker.nextDueTime == 11.0)

		tracker.update(shownKeys: ["a"], now: 10.5)
		#expect(tracker.removeDueKeys(now: 10.5).isEmpty)

		tracker.update(shownKeys: ["a"], now: 11.0)
		#expect(tracker.removeDueKeys(now: 11.0) == ["a"])
		#expect(tracker.isEmpty)
		#expect(tracker.nextDueTime == nil)
	}

	@Test func rowThatLeavesStartsOver() {
		var tracker = ShownRowTracker<String>(interval: 1.0)
		tracker.update(shownKeys: ["a"], now: 10.0)
		tracker.update(shownKeys: [], now: 10.5)
		tracker.update(shownKeys: ["a"], now: 10.75)

		#expect(tracker.removeDueKeys(now: 11.0).isEmpty)
		#expect(tracker.nextDueTime == 11.75)
		#expect(tracker.removeDueKeys(now: 11.75) == ["a"])
	}

	@Test func onlyRowsShownLongEnoughAreDue() {
		var tracker = ShownRowTracker<String>(interval: 1.0)
		tracker.update(shownKeys: ["a", "b"], now: 10.0)
		tracker.update(shownKeys: ["a", "b", "c"], now: 10.5)
		#expect(tracker.nextDueTime == 11.0)

		#expect(tracker.removeDueKeys(now: 11.0) == ["a", "b"])
		#expect(tracker.nextDueTime == 11.5)
		#expect(tracker.removeDueKeys(now: 11.5) == ["c"])
	}

	@Test func removeAllForgetsEveryRow() {
		var tracker = ShownRowTracker<String>(interval: 1.0)
		tracker.update(shownKeys: ["a", "b"], now: 10.0)
		tracker.removeAll()

		#expect(tracker.isEmpty)
		#expect(tracker.removeDueKeys(now: 20.0).isEmpty)
	}

	@Test func defaultIntervalIsOneSecond() {
		#expect(MarkReadWhenShown.interval == 1.0)
		var tracker = ShownRowTracker<String>()
		tracker.update(shownKeys: ["a"], now: 10.0)
		#expect(tracker.nextDueTime == 11.0)
	}
}
