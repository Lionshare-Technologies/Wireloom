//
//  SavedStorySyncTests.swift
//  StoryKitTests
//
//  Saved stories across devices: records, matching, merging and the
//  key-value store plan (Technotes/ReadingModel.md, Sync).
//

import Foundation
import Testing
@testable import StoryKit

private let day: TimeInterval = 24 * 60 * 60

private func at(_ minutes: Double) -> Date {
	referenceDate.addingTimeInterval(minutes * 60)
}

private func json(_ text: String) -> [String: TopicSyncJSON] {
	TopicSyncJSON.decodeObject(from: Data(text.utf8)) ?? [:]
}

/// A story on one device: `account` and `storyID` differ between devices,
/// feed URLs and article IDs do not.
private func deviceStory(_ storyID: String, account: String, articles: [(id: String, feed: String)], title: String = "Storm floods the eastern coast overnight", hours: Double = 0) -> Story? {
	let members = articles.enumerated().map { index, article in
		makeMember(article.id, feed: article.feed, title: title, hours: hours + Double(index) * 0.1, account: account)
	}
	return Story(id: storyID, members: members)
}

private struct SeededGenerator: RandomNumberGenerator {
	var state: UInt64
	mutating func next() -> UInt64 {
		state &+= 0x9E37_79B9_7F4A_7C15
		var z = state
		z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
		z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
		return z ^ (z >> 31)
	}
}

/// Two devices sharing one store.
private struct Devices {
	var store = [String: Data]()

	mutating func push(_ state: SavedStoriesState, at minutes: Double, otherKeyCount: Int = 0, otherByteCount: Int = 0) -> SavedStoryKeyValuePlan {
		let plan = SavedStoryKeyValueFormat.plan(pushing: state.pushableSyncRecords, remote: store, otherKeyCount: otherKeyCount, otherByteCount: otherByteCount, now: at(minutes))
		for key in plan.removals {
			store[key] = nil
		}
		for (key, data) in plan.writes {
			store[key] = data
		}
		return plan
	}

	func pull(into state: inout SavedStoriesState, stories: [Story], at minutes: Double) {
		state.mergeSyncRecords(SavedStoryKeyValueFormat.decode(store), now: at(minutes))
		state.update(lookup: SavedStoryLookup(stories: stories), now: at(minutes))
	}
}

@Suite struct SavedStorySyncTests {

	// Device A: account "icloud-a", story "a1". Device B: account "icloud-b", story "b7".
	private let storyOnA = deviceStory("a1", account: "icloud-a", articles: [("x1", "https://one.example/feed"), ("x2", "https://two.example/feed")])
	private let storyOnB = deviceStory("b7", account: "icloud-b", articles: [("x2", "https://two.example/feed"), ("x3", "https://three.example/feed")])

	@Test func aSaveReachesAnotherDeviceByItsArticles() throws {
		let storyOnA = try #require(storyOnA)
		let storyOnB = try #require(storyOnB)
		var devices = Devices()
		var phone = SavedStoriesState()
		phone.save(storyOnA, now: at(0))
		phone.setNotifiesOfUpdates(true, storyID: "a1")
		let plan = devices.push(phone, at: 0)
		#expect(plan.writes.keys.allSatisfy { $0.hasPrefix("saved.") })
		#expect(plan.writes.count == 1)

		var mac = SavedStoriesState()
		devices.pull(into: &mac, stories: [storyOnB], at: 1)
		let record = try #require(mac.record(forStoryID: "b7"))
		#expect(!record.notifiesOfUpdates)
		#expect(record.saveIDs == phone.record(forStoryID: "a1")?.saveIDs)
		#expect(!record.hasUpdate(storyOnB))
	}

	@Test func aSaveWaitsForItsArticlesAndPassesThroughUntouched() throws {
		let storyOnA = try #require(storyOnA)
		var devices = Devices()
		var phone = SavedStoriesState()
		phone.save(storyOnA, now: at(0))
		_ = devices.push(phone, at: 0)

		var mac = SavedStoriesState()
		let unrelated = try #require(deviceStory("b1", account: "local", articles: [("y1", "https://other.example/feed")], title: "Something else entirely happened"))
		devices.pull(into: &mac, stories: [unrelated], at: 1)
		#expect(mac.savedStoryIDs.isEmpty)
		#expect(mac.pendingSaveIDs.count == 1)
		// Sending back changes nothing in the store.
		let nothingToSend = devices.push(mac, at: 2).isEmpty
		#expect(nothingToSend)
		// Its article arrives later.
		let arrived = try #require(deviceStory("b9", account: "local", articles: [("x1", "https://one.example/feed")]))
		let changed = mac.update(lookup: SavedStoryLookup(stories: [unrelated, arrived]), now: at(3))
		#expect(changed)
		#expect(mac.savedStoryIDs == ["b9"])
		#expect(mac.pendingSaveIDs.isEmpty)
	}

	@Test func unsavingOnOneDeviceUnsavesOnTheOther() throws {
		let storyOnA = try #require(storyOnA)
		let storyOnB = try #require(storyOnB)
		var devices = Devices()
		var phone = SavedStoriesState()
		phone.save(storyOnA, now: at(0))
		_ = devices.push(phone, at: 0)
		var mac = SavedStoriesState()
		devices.pull(into: &mac, stories: [storyOnB], at: 1)
		#expect(mac.isSaved(storyID: "b7"))

		mac.unsave(storyID: "b7", lookup: SavedStoryLookup(stories: [storyOnB]), now: at(2))
		_ = devices.push(mac, at: 2)
		devices.pull(into: &phone, stories: [storyOnA], at: 3)
		#expect(!phone.isSaved(storyID: "a1"))
		// An older copy of the save does not bring it back.
		var stale = SavedStoriesState()
		stale.save(storyOnA, now: at(0))
		phone.mergeSyncRecords(stale.syncRecords, now: at(4))
		phone.update(lookup: SavedStoryLookup(stories: [storyOnA]), now: at(4))
		#expect(!phone.isSaved(storyID: "a1"))
	}

	@Test func unsavingRemovesEverySaveOfTheStory() throws {
		// Each device saved the story before seeing the other's save, with different leads.
		let storyOnA = try #require(storyOnA)
		let storyOnB = try #require(deviceStory("b7", account: "b", articles: [("x1", "https://one.example/feed"), ("x2", "https://two.example/feed"), ("x3", "https://three.example/feed")]))
		var devices = Devices()
		var phone = SavedStoriesState()
		phone.save(storyOnA, now: at(0))
		var mac = SavedStoriesState()
		mac.save(storyOnB, now: at(0))
		_ = devices.push(phone, at: 0)
		_ = devices.push(mac, at: 0)
		devices.pull(into: &phone, stories: [storyOnA], at: 1)
		devices.pull(into: &mac, stories: [storyOnB], at: 1)
		#expect(mac.record(forStoryID: "b7")?.saveIDs.count == 2)

		phone.unsave(storyID: "a1", lookup: SavedStoryLookup(stories: [storyOnA]), now: at(2))
		_ = devices.push(phone, at: 2)
		devices.pull(into: &mac, stories: [storyOnB], at: 3)
		#expect(!mac.isSaved(storyID: "b7"))
	}

	@Test func anchorsInTwoStoriesSaveBoth() throws {
		let storyOnA = try #require(storyOnA)
		var devices = Devices()
		var phone = SavedStoriesState()
		phone.save(storyOnA, now: at(0))
		_ = devices.push(phone, at: 0)

		// The Mac grouped the two articles apart.
		let first = try #require(deviceStory("m1", account: "m", articles: [("x1", "https://one.example/feed")]))
		let second = try #require(deviceStory("m2", account: "m", articles: [("x2", "https://two.example/feed")]))
		var mac = SavedStoriesState()
		devices.pull(into: &mac, stories: [first, second], at: 1)
		#expect(mac.savedStoryIDs == ["m1", "m2"])

		// Unsaving one keeps the other, under a record of its own.
		mac.unsave(storyID: "m1", lookup: SavedStoryLookup(stories: [first, second]), now: at(2))
		mac.update(lookup: SavedStoryLookup(stories: [first, second]), now: at(2))
		#expect(mac.savedStoryIDs == ["m2"])
		let remaining = try #require(mac.record(forStoryID: "m2")?.saveIDs.first)
		#expect(mac.syncRecords[remaining]?.isLive == true)
		#expect(mac.syncRecords[remaining]?.anchors.map(\.articleID) == ["x2"])

		// The phone keeps its story saved, through the Mac's remaining save.
		_ = devices.push(mac, at: 2)
		devices.pull(into: &phone, stories: [storyOnA], at: 3)
		#expect(phone.isSaved(storyID: "a1"))
	}

	@Test func anotherKindOfAccountMatchesByTitleAndDate() throws {
		let storyOnA = try #require(storyOnA)
		var devices = Devices()
		var phone = SavedStoriesState()
		phone.save(storyOnA, now: at(0))
		_ = devices.push(phone, at: 0)

		// A sync service gives the same articles its own IDs.
		let sameDay = try #require(deviceStory("f1", account: "feedbin", articles: [("88121", "https://one.example/feed")], title: "Storm Floods the Eastern  Coast overnight", hours: 2))
		var mac = SavedStoriesState()
		devices.pull(into: &mac, stories: [sameDay], at: 1)
		#expect(mac.isSaved(storyID: "f1"))

		let weekLater = try #require(deviceStory("f2", account: "feedbin", articles: [("99000", "https://one.example/feed")], hours: 24 * 7))
		var other = SavedStoriesState()
		devices.pull(into: &other, stories: [weekLater], at: 1)
		#expect(other.savedStoryIDs.isEmpty)
	}

	@Test func shortTitlesAreNotMatched() throws {
		let short = try #require(deviceStory("s", account: "a", articles: [("1", "https://one.example/feed")], title: "Briefing"))
		var phone = SavedStoriesState()
		phone.save(short, now: at(0))
		let otherID = try #require(deviceStory("t", account: "b", articles: [("2", "https://one.example/feed")], title: "Briefing"))
		phone.mergeSyncRecords([:], now: at(0))
		let index = SavedStoryIndex(stories: [otherID])
		let record = try #require(phone.syncRecords.values.first)
		#expect(index.storyIDs(matching: record).isEmpty)
	}

	@Test func aMergeHereKeepsOneConsistentSave() throws {
		let first = try #require(deviceStory("a", account: "l", articles: [("x1", "https://one.example/feed")]))
		var state = SavedStoriesState()
		state.save(first, now: at(0))
		let records = state.syncRecords
		let merged = try #require(deviceStory("z", account: "l", articles: [("x1", "https://one.example/feed"), ("x9", "https://nine.example/feed")]))
		state.update(lookup: SavedStoryLookup(stories: [merged]), now: at(1))
		#expect(state.savedStoryIDs == ["z"])
		// The synced record is unchanged: nothing to send.
		#expect(state.syncRecords == records)
	}

	// MARK: - Records

	@Test func anchorsAreCappedAndTheLeadComesFirst() throws {
		let story = try #require(deviceStory("s", account: "l", articles: [("1", "f1"), ("2", "f1"), ("3", "f2"), ("4", "f3"), ("5", "f4")]))
		let lead = try #require(story.members.first { $0.articleID == "2" })
		let anchors = SavedStoryAnchor.anchors(for: story, lead: lead)
		#expect(anchors.count == SavedStorySyncRecord.maximumAnchorCount)
		#expect(anchors.first?.articleID == "2")
		#expect(Set(anchors.map(\.sourceID)).count == anchors.count)
		let withoutLead = SavedStoryAnchor.anchors(for: story)
		#expect(withoutLead.first?.articleID == "5")
	}

	@Test func titlesAreCut() throws {
		let longTitle = String(repeating: "word ", count: 100)
		let anchor = try #require(SavedStoryAnchor(sourceID: "f", articleID: "1", title: longTitle, date: at(0)))
		#expect(anchor.title.count <= SavedStoryAnchor.maximumTitleLength)
		#expect(SavedStoryAnchor(sourceID: String(repeating: "u", count: 1_000), articleID: "1", title: "", date: nil) == nil)
	}

	@Test func saveIDsAreStableAndFitTheKey() throws {
		let anchor = try #require(SavedStoryAnchor(sourceID: "https://one.example/feed", articleID: "x1", title: "", date: nil))
		let saveID = SavedStorySyncRecord.saveID(for: anchor)
		#expect(saveID.count == 32)
		#expect(saveID == SavedStorySyncRecord.saveID(for: anchor))
		#expect(SavedStoryKeyValueFormat.key(forSaveID: saveID) == "saved." + saveID)
		let other = try #require(SavedStoryAnchor(sourceID: "https://one.example/feed", articleID: "x2", title: "", date: nil))
		#expect(SavedStorySyncRecord.saveID(for: other) != saveID)
		#expect(SavedStoryKeyValueFormat.key(forSaveID: "bad id") == nil)
		#expect(!SavedStoryKeyValueFormat.isSavedStoryKey("topics.follows"))
		#expect(!TopicKeyValueFormat.isTopicKey("saved." + saveID))
	}

	@Test func malformedRecordsAreIgnored() {
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5}"#)) == nil)
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5,"anchors":[]}"#)) == nil)
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5,"anchors":[{"source":"f"}]}"#)) == nil)
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"anchors":[{"source":"f","article":"1"}]}"#)) == nil)
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5,"deleted":"yes"}"#)) == nil)
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5,"anchors":[{"source":"f","article":"1"}]}"#)) != nil)
		#expect(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5,"deleted":true}"#))?.isTombstone == true)
		let values = ["saved.abc": Data("not json".utf8), "saved.bad id": Data(#"{"version":1,"modified":5,"deleted":true}"#.utf8), "topics.follows": Data("{}".utf8)]
		#expect(SavedStoryKeyValueFormat.decode(values).isEmpty)
	}

	@Test func newerFormatsAndUnknownFieldsArePreserved() throws {
		let newer = try #require(SavedStorySyncRecord(fields: json(#"{"version":3,"modified":5,"shape":"x"}"#)))
		#expect(!newer.isLive)
		#expect(newer.anchors.isEmpty)
		var state = SavedStoriesState()
		state.mergeSyncRecords(["n1": newer], now: at(0))
		let story = try #require(deviceStory("s", account: "l", articles: [("1", "f")]))
		state.update(lookup: SavedStoryLookup(stories: [story]), now: at(0))
		#expect(state.savedStoryIDs.isEmpty)
		#expect(state.syncRecords["n1"] == newer)
		#expect(state.pushableSyncRecords["n1"] == newer)

		let extra = try #require(SavedStorySyncRecord(fields: json(#"{"version":1,"modified":5,"anchors":[{"source":"f","article":"1"}],"color":"red"}"#)))
		let anchor = try #require(extra.anchors.first)
		let rewritten = SavedStorySyncRecord(anchors: [anchor], savedAt: at(0), modifiedTime: 10, keeping: extra)
		#expect(rewritten.fields["color"] == .string("red"))
		// A tie on the time: the newer format, then the tombstone, wins.
		#expect(SavedStorySyncRecord.tombstone(modifiedTime: 5).wins(over: extra))
		#expect(newer.wins(over: SavedStorySyncRecord.tombstone(modifiedTime: 5)))
	}

	@Test func mergingIsCommutativeAssociativeAndIdempotent() {
		var generator = SeededGenerator(state: 7)
		func randomRecords() -> [String: SavedStorySyncRecord] {
			var records = [String: SavedStorySyncRecord]()
			for id in ["a", "b", "c", "d"] where Bool.random(using: &generator) {
				let time = Double(Int.random(in: 0...3, using: &generator))
				switch Int.random(in: 0...3, using: &generator) {
				case 0:
					records[id] = .tombstone(modifiedTime: time)
				case 1:
					records[id] = SavedStorySyncRecord(fields: json(#"{"version":2,"modified":\#(time),"x":\#(Int.random(in: 0...1, using: &generator))}"#))
				default:
					let article = ["1", "2"].randomElement(using: &generator) ?? "1"
					records[id] = SavedStorySyncRecord(fields: json(#"{"version":1,"modified":\#(time),"anchors":[{"source":"f","article":"\#(article)"}]}"#))
				}
			}
			return records
		}
		for _ in 0..<300 {
			let x = randomRecords()
			let y = randomRecords()
			let z = randomRecords()
			let merge = SavedStoriesState.mergedSyncRecords
			#expect(merge(x, y) == merge(y, x))
			#expect(merge(merge(x, y), z) == merge(x, merge(y, z)))
			#expect(merge(x, x) == x)
		}
	}

	@Test func oldTombstonesArePruned() throws {
		let story = try #require(storyOnA)
		var state = SavedStoriesState()
		state.save(story, now: at(0))
		state.unsave(storyID: "a1", lookup: SavedStoryLookup(stories: [story]), now: at(1))
		#expect(state.syncRecords.count == 1)
		state.mergeSyncRecords([:], now: at(1 + 91 * 24 * 60))
		#expect(state.syncRecords.isEmpty)
	}

	// MARK: - Account change

	@Test func recordsFromTheLastAccountAreNotSentToTheNext() throws {
		let story = try #require(storyOnA)
		var state = SavedStoriesState()
		state.save(story, now: at(0))
		state.hasSyncedWithAccount = true
		state.accountDidChange(now: at(1))
		#expect(state.pushableSyncRecords.isEmpty)
		#expect(state.isSaved(storyID: "a1"))
		let later = try #require(deviceStory("n", account: "l", articles: [("q", "https://q.example/feed")]))
		state.save(later, now: at(2))
		#expect(state.pushableSyncRecords.count == 1)

		// A device that never synced sends everything.
		var fresh = SavedStoriesState()
		fresh.save(story, now: at(0))
		fresh.accountDidChange(now: at(1))
		#expect(fresh.pushableSyncRecords.count == 1)
	}

	// MARK: - The store

	@Test func aTombstoneIsNotWrittenForASaveTheStoreNeverHad() throws {
		let story = try #require(storyOnA)
		var state = SavedStoriesState()
		state.save(story, now: at(0))
		state.unsave(storyID: "a1", lookup: SavedStoryLookup(stories: [story]), now: at(1))
		var devices = Devices()
		let nothingToWrite = devices.push(state, at: 1).isEmpty
		#expect(nothingToWrite)
	}

	@Test func theOldestSavesStayLocalBeyondTheShare() throws {
		var state = SavedStoriesState()
		let count = 600
		for index in 0..<count {
			let story = try #require(deviceStory("s\(index)", account: "l", articles: [("a\(index)", "https://feed\(index).example/rss")]))
			state.save(story, now: at(Double(index)))
		}
		var devices = Devices()
		let plan = devices.push(state, at: Double(count))
		#expect(plan.writes.count == SavedStoryKeyValueFormat.shareLimits.keyCount)
		#expect(plan.skippedKeys.count == count - SavedStoryKeyValueFormat.shareLimits.keyCount)
		// The newest went first.
		let newestKey = try #require(state.record(forStoryID: "s\(count - 1)")?.saveIDs.first.flatMap { SavedStoryKeyValueFormat.key(forSaveID: $0) })
		let oldestKey = try #require(state.record(forStoryID: "s0")?.saveIDs.first.flatMap { SavedStoryKeyValueFormat.key(forSaveID: $0) })
		#expect(plan.writes[newestKey] != nil)
		#expect(plan.skippedKeys.contains(oldestKey))
		#expect(state.isSaved(storyID: "s0"))
	}

	@Test func savesLeaveRoomForTopicsAndNeverRemoveOthersRecords() throws {
		let story = try #require(storyOnA)
		var state = SavedStoriesState()
		state.save(story, now: at(0))
		var devices = Devices()
		// The store is nearly full of topics.
		let full = devices.push(state, at: 1, otherKeyCount: 1_024, otherByteCount: 900_000)
		#expect(full.writes.isEmpty)
		#expect(full.skippedKeys.count == 1)

		// Another device's record already in the store is kept.
		let other = try #require(deviceStory("o", account: "x", articles: [("o1", "https://o.example/feed")]))
		var otherDevice = SavedStoriesState()
		otherDevice.save(other, now: at(0))
		_ = devices.push(otherDevice, at: 0)
		let plan = devices.push(state, at: 2)
		#expect(plan.removals.isEmpty)
		#expect(devices.store.count == 2)
	}

	@Test func theTopicPlannerCountsSavedStories() {
		var budget = KeyValueStoreBudget(ownValues: [:], otherKeyCount: KeyValueStoreBudget.storeLimits.keyCount, otherByteCount: 0)
		let admitted = budget.admit(key: "topics.follows", data: Data("{}".utf8), existing: nil)
		#expect(!admitted)
		let plan = TopicKeyValueFormat.plan(pushing: TopicSyncState(follows: ["wl.a": TopicFollowRecord(isFollowed: true, modifiedTime: 1)], customTopics: [:]), remote: [:], otherKeyCount: KeyValueStoreBudget.storeLimits.keyCount, otherByteCount: 0, now: at(0))
		#expect(plan.writes.isEmpty)
		#expect(plan.skippedKeys == [TopicKeyValueFormat.followsKey])
		// A write that grows nothing is always allowed.
		var full = KeyValueStoreBudget(ownValues: ["k": Data("12345".utf8)], otherKeyCount: 1_023, otherByteCount: 1_000_000)
		let shrinkAdmitted = full.admit(key: "k", data: Data("123".utf8), existing: Data("12345".utf8))
		#expect(shrinkAdmitted)
	}
}
