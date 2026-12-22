//
//  StoryListVisits.swift
//  Wireloom
//
//  New stories in Stories and Coverage Gaps: the tab and sidebar dot, the
//  rows new since the last visit, the "New since your last visit" line and
//  the count of stories that arrived while the reader was scrolled down.
//  Technotes/ReadingModel.md; the rules are StoryKit's StoryListNewness.
//
//  - Each list keeps when every story first entered it (StoryListEntries),
//    in StoryListEntries.json in the data folder. Stories enters a story when
//    it gains its second source; Coverage Gaps when its gap is first listed.
//  - Each list has a marker in UserDefaults on this device. A story is new
//    when it entered the list after the marker and is not opened.
//  - The marker moves to now while the list is on screen, at its top, with the
//    app active (the screens call `listDidShowTop`), and again when stories
//    arrive while it is there.
//  - A visit starts with `listDidAppear`: the marker then is the visit's
//    baseline, and the rows new since it, and the line, stay for the visit.
//

import Foundation
import Articles
import StoryKit
import StoriesDatabase
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor @Observable final class StoryListVisits {

	static let shared = StoryListVisits()

	/// Goes up whenever `StoryListVisitsDidChange` is posted; SwiftUI views
	/// that read anything here follow it.
	private(set) var changeCount = 0

	/// One visit's state, by list.
	fileprivate struct Visit {
		/// The marker when the visit started: rows newer than this are new for the whole visit.
		var baseline: Date?
		/// Fixed for the visit.
		var boundaryStoryID: String?
		var isAtTop = false
		/// When the list was last at its top during the visit, or the visit's start.
		var pendingSince: Date?
	}

	/// What is worked out from the inputs, by list. Recomputed when an input changes.
	fileprivate struct ListState: Equatable {
		var hasNewStories = false
		var newStoryIDs = Set<String>()
		var boundaryStoryID: String?
		var pendingNewCount = 0
	}

	@ObservationIgnored private var isStarted = false
	@ObservationIgnored private var entriesFile = StoryListEntriesFile()
	@ObservationIgnored private var needsSeeding = false
	@ObservationIgnored private var visitsByListID = [String: Visit]()
	@ObservationIgnored private var statesByListID = [String: ListState]()
	@ObservationIgnored private var postedStatesByListID = [String: ListState]()
	@ObservationIgnored private var inputsRevision = 0
	@ObservationIgnored private var computedRevision = -1
	@ObservationIgnored private var isPostPending = false
	@ObservationIgnored private var isSavePending = false
	@ObservationIgnored private var lastSnapshot = StoriesSnapshot.empty
	@ObservationIgnored private var lastSnapshotVersion = -1
	@ObservationIgnored private var isAppActive = true

	private static let file = StoryReadingFile<StoryListEntriesFile>(fileName: "StoryListEntries.json")
	private static let markerKeyPrefix = "storyListMarker."

	func start() {
		guard !isStarted else {
			return
		}
		isStarted = true
		if let storedFile = Self.file.load() {
			entriesFile = storedFile
		} else {
			// First launch of a version with new stories, or the file was lost:
			// every story already listed counts as seen (`storiesDidChange`).
			needsSeeding = true
		}
		#if os(macOS)
		isAppActive = NSApplication.shared.isActive
		NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive(_:)), name: NSApplication.didBecomeActiveNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(appDidResignActive(_:)), name: NSApplication.didResignActiveNotification, object: nil)
		#else
		isAppActive = UIApplication.shared.applicationState == .active
		NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive(_:)), name: UIApplication.didBecomeActiveNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(appDidResignActive(_:)), name: UIApplication.willResignActiveNotification, object: nil)
		#endif
		NotificationCenter.default.addObserver(self, selector: #selector(listInputsDidChange(_:)), name: .StoriesListFilterDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(listInputsDidChange(_:)), name: .TopicsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(listInputsDidChange(_:)), name: .StoryTopicsDidChange, object: nil)
	}

	// MARK: - Questions

	/// Whether the list's tab (iOS) or sidebar row (Mac) shows its dot: the
	/// list has a story new since its marker, among the stories
	/// `StorySettings.storyDotScope` names.
	func hasNewStories(in kind: StoryFeedKind) -> Bool {
		state(of: kind).hasNewStories
	}

	/// The stories new since the visit's baseline among those the list shows
	/// (its filter applied), opened stories left out. Fixed baseline for the
	/// visit; stories that arrive during it are added.
	func newStoryIDs(in kind: StoryFeedKind) -> Set<String> {
		state(of: kind).newStoryIDs
	}

	/// The story the "New since your last visit" line goes above. Fixed when
	/// the visit starts; nil when the list then had no new story, or nothing
	/// seen below its new stories.
	func boundaryStoryID(in kind: StoryFeedKind) -> String? {
		state(of: kind).boundaryStoryID
	}

	/// Stories that arrived since the list was last at its top during this
	/// visit, for the "N new stories" capsule. 0 while at the top.
	func pendingNewCount(in kind: StoryFeedKind) -> Int {
		state(of: kind).pendingNewCount
	}

	// MARK: - The screens report

	/// A visit starts: the list is shown (the tab chosen, the sidebar row
	/// selected, the app brought back with it showing). Fixes the line for the visit.
	func listDidAppear(_ kind: StoryFeedKind) {
		let listID = kind.readingListID
		let baseline = marker(for: listID)
		let listed = kind.listedStories.map(\.id)
		let entries = entries(for: listID)
		let opened = openedPredicate()
		let newStoryIDs = StoryListNewness.newStoryIDs(orderedStoryIDs: listed, entries: entries, marker: baseline, openedStoryIDs: opened)
		var visit = Visit()
		visit.baseline = baseline
		visit.boundaryStoryID = StoryListNewness.boundaryStoryID(orderedStoryIDs: listed, newStoryIDs: Set(newStoryIDs))
		// The screen reports the top (`listDidShowTop`) once the list is shown.
		visit.pendingSince = Date()
		visitsByListID[listID] = visit
		inputsDidChange(postAtOnce: true)
	}

	/// The list is on screen, scrolled to its top, with the app active: its
	/// marker moves to now and its dot clears.
	func listDidShowTop(_ kind: StoryFeedKind) {
		let listID = kind.readingListID
		var visit = visitsByListID[listID] ?? Visit(baseline: marker(for: listID))
		// Called as often as the screen likes; arrivals while at the top are handled as they come.
		guard !visit.isAtTop else {
			return
		}
		visit.isAtTop = true
		let now = Date()
		visit.pendingSince = now
		visitsByListID[listID] = visit
		if isAppActive {
			setMarker(now, for: listID)
		}
		inputsDidChange(postAtOnce: true)
	}

	/// The reader scrolled away from the top, or left the list.
	func listDidLeaveTop(_ kind: StoryFeedKind) {
		let listID = kind.readingListID
		guard var visit = visitsByListID[listID], visit.isAtTop else {
			return
		}
		visit.isAtTop = false
		visit.pendingSince = Date()
		visitsByListID[listID] = visit
		inputsDidChange(postAtOnce: true)
	}

	// MARK: - Inputs

	/// Called by `StoryCoordinator` when the stories change, before it posts
	/// `StoriesDidChange`: dates the stories that entered each list.
	func storiesDidChange() {
		let coordinator = StoryCoordinator.shared
		guard isStarted, coordinator.hasRestoredSnapshot else {
			return
		}
		let snapshot = coordinator.snapshot
		let snapshotVersion = coordinator.snapshotVersion
		var listedStoryIDsByListID = [String: [String]]()
		for kind in StoryFeedKind.allKinds {
			listedStoryIDsByListID[kind.readingListID] = kind.stories.map(\.id)
		}

		var didChangeEntries = false
		if needsSeeding {
			needsSeeding = false
			entriesFile = StoryListEntriesFile.seeded(listedStoryIDsByList: listedStoryIDsByListID)
			didChangeEntries = true
		} else {
			let now = Date()
			let previousSnapshot = lastSnapshot
			for (listID, storyIDs) in listedStoryIDsByListID {
				var entries = entriesFile.lists[listID] ?? StoryListEntries()
				let addedStoryIDs = entries.record(listedStoryIDs: storyIDs, now: now) { storyID in
					Self.predecessorStoryIDs(of: storyID, in: snapshot, previousSnapshot: previousSnapshot)
				}
				if snapshotVersion != lastSnapshotVersion {
					if entries.removeStories(notIn: { snapshot.story(withID: $0) != nil }) {
						didChangeEntries = true
					}
				}
				if !addedStoryIDs.isEmpty {
					didChangeEntries = true
					// Stories that arrive while the reader is at the top are seen.
					if isAppActive, visitsByListID[listID]?.isAtTop == true {
						setMarker(now, for: listID)
						visitsByListID[listID]?.pendingSince = now
					}
				}
				entriesFile.lists[listID] = entries
			}
		}
		lastSnapshot = snapshot
		lastSnapshotVersion = snapshotVersion

		if didChangeEntries {
			scheduleSave()
		}
		inputsDidChange()
	}

	/// Something the answers depend on changed: stories opened, saves, the
	/// filters, topics. Posts `StoryListVisitsDidChange` soon, if any answer changed.
	func inputsDidChange() {
		inputsDidChange(postAtOnce: false)
	}

	/// `StorySettings.storyDotScope` changed.
	func dotScopeDidChange() {
		inputsDidChange(postAtOnce: true)
	}

	// MARK: - Notifications

	@objc func listInputsDidChange(_ note: Notification) {
		inputsDidChange()
	}

	@objc func appDidBecomeActive(_ note: Notification) {
		isAppActive = true
		// A list showing its top is seen again.
		let now = Date()
		var didMoveMarker = false
		for (listID, visit) in visitsByListID where visit.isAtTop {
			setMarker(now, for: listID)
			visitsByListID[listID]?.pendingSince = now
			didMoveMarker = true
		}
		if didMoveMarker {
			inputsDidChange(postAtOnce: true)
		}
	}

	@objc func appDidResignActive(_ note: Notification) {
		isAppActive = false
	}
}

private extension StoryListVisits {

	func state(of kind: StoryFeedKind) -> ListState {
		_ = changeCount
		computeIfNeeded()
		return statesByListID[kind.readingListID] ?? ListState()
	}

	func entries(for listID: String) -> StoryListEntries {
		entriesFile.lists[listID] ?? StoryListEntries()
	}

	func inputsDidChange(postAtOnce: Bool) {
		inputsRevision += 1
		guard isStarted else {
			return
		}
		if postAtOnce {
			postIfChanged(force: true)
		} else {
			schedulePost()
		}
	}

	func computeIfNeeded() {
		guard computedRevision != inputsRevision else {
			return
		}
		computedRevision = inputsRevision
		let scope = StorySettings.storyDotScope
		let opened = openedPredicate()
		let topicStore = TopicStore.shared
		let followedTopicIDs = topicStore.followedTopicIDs
		let topicIDsByStoryID = topicStore.storyTopicIDsByStoryID
		let hasFollowedTopic: (String) -> Bool = { storyID in
			guard let topicIDs = topicIDsByStoryID[storyID] else {
				return false
			}
			return !topicIDs.isDisjoint(with: followedTopicIDs)
		}

		for kind in StoryFeedKind.allKinds {
			let listID = kind.readingListID
			let entries = entries(for: listID)
			let liveMarker = marker(for: listID)
			let visit = visitsByListID[listID]
			let allStoryIDs = kind.stories.map(\.id)
			let listedStoryIDs = kind.listFilter.isEmpty ? allStoryIDs : kind.listedStories.map(\.id)

			var state = ListState()
			state.hasNewStories = StoryListNewness.hasNewStories(scope: scope, listedStoryIDs: listedStoryIDs, allStoryIDs: allStoryIDs, entries: entries, marker: liveMarker, openedStoryIDs: opened, hasFollowedTopic: hasFollowedTopic)
			let baseline = visit.map { $0.baseline } ?? liveMarker
			state.newStoryIDs = Set(StoryListNewness.newStoryIDs(orderedStoryIDs: listedStoryIDs, entries: entries, marker: baseline, openedStoryIDs: opened))
			state.boundaryStoryID = visit?.boundaryStoryID
			if let visit {
				state.pendingNewCount = StoryListNewness.pendingCount(orderedStoryIDs: listedStoryIDs, entries: entries, since: visit.pendingSince, isAtTop: visit.isAtTop, openedStoryIDs: opened)
			}
			statesByListID[listID] = state
		}
	}

	func openedPredicate() -> (String) -> Bool {
		let coordinator = StoryCoordinator.shared
		return { storyID in
			guard let story = coordinator.story(withID: storyID) else {
				return false
			}
			return coordinator.isOpened(story)
		}
	}

	/// Coalesces bursts of input changes into one check.
	func schedulePost() {
		guard !isPostPending else {
			return
		}
		isPostPending = true
		Task {
			self.isPostPending = false
			self.postIfChanged(force: false)
		}
	}

	func postIfChanged(force: Bool) {
		computeIfNeeded()
		guard force || statesByListID != postedStatesByListID else {
			return
		}
		postedStatesByListID = statesByListID
		changeCount += 1
		NotificationCenter.default.post(name: .StoryListVisitsDidChange, object: self)
	}

	func scheduleSave() {
		guard !isSavePending else {
			return
		}
		isSavePending = true
		Task {
			try? await Task.sleep(for: .seconds(2))
			self.isSavePending = false
			Self.file.save(self.entriesFile)
		}
	}

	// MARK: Markers

	func marker(for listID: String) -> Date? {
		let key = Self.markerKeyPrefix + listID
		guard UserDefaults.standard.object(forKey: key) != nil else {
			return nil
		}
		return Date(timeIntervalSinceReferenceDate: UserDefaults.standard.double(forKey: key))
	}

	func setMarker(_ date: Date, for listID: String) {
		UserDefaults.standard.set(date.timeIntervalSinceReferenceDate, forKey: Self.markerKeyPrefix + listID)
	}

	/// The stories `storyID`'s articles were in before this change: a story
	/// that took over listed stories inherits their entry times.
	static func predecessorStoryIDs(of storyID: String, in snapshot: StoriesSnapshot, previousSnapshot: StoriesSnapshot) -> Set<String> {
		guard let story = snapshot.story(withID: storyID) else {
			return []
		}
		var storyIDs = Set<String>()
		for member in story.members {
			if let previousStory = previousSnapshot.story(containing: member.id), previousStory.id != storyID {
				storyIDs.insert(previousStory.id)
			}
		}
		return storyIDs
	}
}
