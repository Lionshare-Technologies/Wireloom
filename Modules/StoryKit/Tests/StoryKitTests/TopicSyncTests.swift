//
//  TopicSyncTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

private let day: TimeInterval = 24 * 60 * 60
private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func at(_ seconds: TimeInterval) -> Date {
	start.addingTimeInterval(seconds)
}

private func custom(_ id: String, _ name: String, _ keywords: [String] = ["alpha", "beta"], minimum: Int = 1) -> Topic {
	Topic(id: "user.\(id)", name: name, keywords: keywords, minimumMatches: minimum, isBuiltIn: false)
}

private func json(_ text: String) -> [String: TopicSyncJSON] {
	TopicSyncJSON.decodeObject(from: Data(text.utf8)) ?? [:]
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

/// A random state over a few IDs and times, with ties, tombstones,
/// newer-version records and unknown fields.
private func randomState(_ generator: inout SeededGenerator) -> TopicSyncState {
	var state = TopicSyncState.empty
	let ids = ["wl.a", "wl.b", "user.c", "user.d", "user.e"]
	for id in ids where Bool.random(using: &generator) {
		let time = Double(Int.random(in: 0...3, using: &generator))
		switch Int.random(in: 0...3, using: &generator) {
		case 0:
			state.follows[id] = TopicFollowRecord(fields: json(#"{"version":2,"modified":\#(time),"mode":"x"}"#))
		case 1:
			state.follows[id] = TopicFollowRecord(fields: json(#"{"version":1,"modified":\#(time),"followed":true,"extra":\#(Int.random(in: 0...1, using: &generator))}"#))
		default:
			state.follows[id] = TopicFollowRecord(isFollowed: Bool.random(using: &generator), modifiedTime: time)
		}
	}
	for id in ids.filter({ $0.hasPrefix("user.") }) where Bool.random(using: &generator) {
		let time = Double(Int.random(in: 0...3, using: &generator))
		switch Int.random(in: 0...3, using: &generator) {
		case 0:
			state.customTopics[id] = .tombstone(modifiedTime: time)
		case 1:
			state.customTopics[id] = CustomTopicRecord(fields: json(#"{"version":5,"modified":\#(time),"whatever":[1,2]}"#))
		default:
			let name = ["One", "Two", "Three"].randomElement(using: &generator) ?? "One"
			state.customTopics[id] = CustomTopicRecord(topic: Topic(id: id, name: name, keywords: ["k\(Int.random(in: 0...2, using: &generator))"], minimumMatches: 1, isBuiltIn: false), modifiedTime: time)
		}
	}
	return state
}

@Suite struct TopicSyncMergeTests {

	@Test func mergeIsCommutativeAssociativeAndIdempotent() {
		var generator = SeededGenerator(state: 42)
		for _ in 0..<2_000 {
			let a = randomState(&generator)
			let b = randomState(&generator)
			let c = randomState(&generator)
			#expect(a.merged(with: b) == b.merged(with: a))
			#expect(a.merged(with: b).merged(with: c) == a.merged(with: b.merged(with: c)))
			#expect(a.merged(with: a) == a)
			#expect(a.merged(with: b).merged(with: b) == a.merged(with: b))
		}
	}

	@Test func followsMadeOfflineOnTwoDevicesAreBothKept() {
		var phone = TopicSyncState.empty
		var mac = TopicSyncState.empty
		phone.setFollowed(true, topicID: "wl.economy", now: at(10))
		mac.setFollowed(true, topicID: "wl.science", now: at(20))
		#expect(phone.merged(with: mac).followedTopicIDs == ["wl.economy", "wl.science"])
	}

	@Test func unfollowIsNotUndoneByStaleState() {
		var phone = TopicSyncState.empty
		phone.setFollowed(true, topicID: "wl.economy", now: at(0))
		let stale = phone
		phone.setFollowed(false, topicID: "wl.economy", now: at(60))
		#expect(phone.merged(with: stale).followedTopicIDs.isEmpty)
		#expect(stale.merged(with: phone).followedTopicIDs.isEmpty)
	}

	@Test func unfollowingSomethingNeverFollowedWritesNothing() {
		var state = TopicSyncState.empty
		state.setFollowed(false, topicID: "wl.economy", now: at(0))
		#expect(state == .empty)
	}

	@Test func latestEditOfACustomTopicWins() {
		var base = TopicSyncState.empty
		base.saveCustomTopic(custom("x", "Climate"), now: at(0))
		var phone = base
		var mac = base
		phone.saveCustomTopic(custom("x", "Climate", ["heat"]), now: at(100))
		mac.saveCustomTopic(custom("x", "Weather", ["rain"]), now: at(200))
		let merged = phone.merged(with: mac)
		#expect(merged.liveCustomTopics.map(\.name) == ["Weather"])
		#expect(merged.liveCustomTopics.first?.keywords == ["rain"])
	}

	@Test func deleteBeatsAnOlderEditAndIsNotResurrected() {
		var base = TopicSyncState.empty
		base.saveCustomTopic(custom("x", "Climate"), now: at(0))
		base.setFollowed(true, topicID: "user.x", now: at(0))
		var phone = base
		var mac = base
		mac.saveCustomTopic(custom("x", "Climate", ["heat"]), now: at(50))
		phone.deleteCustomTopic(id: "user.x", now: at(100))
		let merged = phone.merged(with: mac)
		#expect(merged.liveCustomTopics.isEmpty)
		#expect(merged.followedTopicIDs.isEmpty)
		// A device that never saw the delete merges in its old copy later.
		#expect(merged.merged(with: base).liveCustomTopics.isEmpty)
		#expect(base.merged(with: merged).followedTopicIDs.isEmpty)
	}

	@Test func anEditAfterADeleteBringsTheTopicBack() {
		var phone = TopicSyncState.empty
		phone.saveCustomTopic(custom("x", "Climate"), now: at(0))
		var mac = phone
		phone.deleteCustomTopic(id: "user.x", now: at(10))
		mac.saveCustomTopic(custom("x", "Climate 2"), now: at(20))
		#expect(phone.merged(with: mac).liveCustomTopics.map(\.name) == ["Climate 2"])
	}

	@Test func changeAfterSeeingANewerRecordWinsDespiteASlowClock() {
		var mac = TopicSyncState.empty
		mac.setFollowed(true, topicID: "wl.economy", now: at(3_600))
		// The phone's clock is an hour behind. It receives the Mac's record,
		// then unfollows.
		var phone = TopicSyncState.empty.merged(with: mac)
		phone.setFollowed(false, topicID: "wl.economy", now: at(0))
		#expect(phone.follows["wl.economy"]?.modifiedTime ?? 0 > mac.follows["wl.economy"]?.modifiedTime ?? 0)
		#expect(mac.merged(with: phone).followedTopicIDs.isEmpty)
	}

	@Test func editsOfOneTopicInTheSameMillisecondStillMove() {
		var state = TopicSyncState.empty
		state.setFollowed(true, topicID: "wl.a", now: at(0))
		let first = state.follows["wl.a"]?.modifiedTime ?? 0
		state.setFollowed(false, topicID: "wl.a", now: at(0))
		#expect(state.follows["wl.a"]?.modifiedTime ?? 0 > first)
	}

	@Test func tiesAreBrokenTheSameWayOnEveryDevice() {
		let followed = TopicFollowRecord(isFollowed: true, modifiedTime: 5)
		let unfollowed = TopicFollowRecord(isFollowed: false, modifiedTime: 5)
		#expect(unfollowed.wins(over: followed))
		#expect(!followed.wins(over: unfollowed))

		let one = CustomTopicRecord(topic: custom("x", "One"), modifiedTime: 5)
		let two = CustomTopicRecord(topic: custom("x", "Two"), modifiedTime: 5)
		#expect(one.wins(over: two) != two.wins(over: one))
		let a = TopicSyncState(follows: [:], customTopics: ["user.x": one])
		let b = TopicSyncState(follows: [:], customTopics: ["user.x": two])
		#expect(a.merged(with: b) == b.merged(with: a))

		let tombstone = CustomTopicRecord.tombstone(modifiedTime: 5)
		#expect(tombstone.wins(over: one))
	}

	@Test func oldTombstonesArePrunedOthersKept() {
		var state = TopicSyncState.empty
		state.saveCustomTopic(custom("old", "Old"), now: at(0))
		state.saveCustomTopic(custom("gone", "Gone"), now: at(0))
		state.deleteCustomTopic(id: "user.gone", now: at(1))
		state.saveCustomTopic(custom("recent", "Recent"), now: at(0))
		state.setFollowed(true, topicID: "user.recent", now: at(0))
		state.deleteCustomTopic(id: "user.recent", now: at(80 * day))
		state.setFollowed(true, topicID: "wl.kept", now: at(0))
		state.setFollowed(true, topicID: "wl.dropped", now: at(0))
		state.setFollowed(false, topicID: "wl.dropped", now: at(1))
		state.follows["wl.future"] = TopicFollowRecord(fields: json(#"{"version":9,"modified":1}"#))

		let pruned = state.pruned(now: at(100 * day))
		#expect(Set(pruned.customTopics.keys) == ["user.old", "user.recent"])
		#expect(Set(pruned.follows.keys) == ["wl.kept", "user.recent", "wl.future"])
	}

	@Test func followsOfUnknownTopicsAreKept() {
		var phone = TopicSyncState.empty
		phone.setFollowed(true, topicID: "wl.from-a-newer-catalog", now: at(0))
		phone.setFollowed(true, topicID: "user.not-arrived-yet", now: at(0))
		let merged = TopicSyncState.empty.merged(with: phone)
		#expect(merged.followedTopicIDs == ["wl.from-a-newer-catalog", "user.not-arrived-yet"])
	}

	@Test func builtInIDsAreNeverCustomTopics() {
		var state = TopicSyncState.empty
		state.saveCustomTopic(Topic(id: "wl.economy", name: "Mine", keywords: ["a"], minimumMatches: 1, isBuiltIn: false), now: at(0))
		state.deleteCustomTopic(id: "wl.economy", now: at(0))
		#expect(state.customTopics.isEmpty)
	}
}

@Suite struct TopicSyncRecordTests {

	@Test func jsonKeepsBooleansAndNumbersApart() {
		let object = json(#"{"a":true,"b":1,"c":0,"d":"s","e":null,"f":[false,2.5],"g":{"h":"i"}}"#)
		#expect(object["a"] == .bool(true))
		#expect(object["b"] == .number(1))
		#expect(object["c"] == .number(0))
		#expect(object["d"] == .string("s"))
		#expect(object["e"] == .null)
		#expect(object["f"] == .array([.bool(false), .number(2.5)]))
		#expect(object["g"] == .object(["h": .string("i")]))
	}

	@Test func unknownFieldsSurviveAReadAndWrite() throws {
		let text = #"{"version":1,"modified":12.5,"name":"Climate","keywords":["heat"],"minimumMatches":1,"colour":"green","rules":{"exclude":["sport"]}}"#
		let record = try #require(CustomTopicRecord(fields: json(text)))
		#expect(record.topic(id: "user.x")?.name == "Climate")
		let decoded = TopicKeyValueFormat.decode(["topics.custom.user.x": TopicKeyValueFormat.encodedRecord(record)])
		#expect(decoded.customTopics["user.x"] == record)
	}

	@Test func anEditKeepsFieldsFromANewerVersion() throws {
		let record = try #require(CustomTopicRecord(fields: json(#"{"version":1,"modified":1,"name":"A","keywords":["a"],"colour":"green"}"#)))
		var state = TopicSyncState(follows: [:], customTopics: ["user.x": record])
		state.saveCustomTopic(custom("x", "B"), now: at(0))
		#expect(state.customTopics["user.x"]?.fields["colour"] == .string("green"))
		#expect(state.liveCustomTopics.first?.name == "B")
	}

	@Test func recordsFromANewerFormatAreKeptButNotShown() throws {
		let follow = try #require(TopicFollowRecord(fields: json(#"{"version":2,"modified":1,"state":"muted"}"#)))
		#expect(!follow.isFollowed)
		#expect(!follow.isTombstone)
		let topic = try #require(CustomTopicRecord(fields: json(#"{"version":2,"modified":1,"title":{"en":"X"}}"#)))
		#expect(topic.topic(id: "user.x") == nil)
		#expect(!topic.isTombstone)

		var state = TopicSyncState(follows: ["wl.a": follow], customTopics: ["user.x": topic])
		#expect(state.followedTopicIDs.isEmpty)
		#expect(state.liveCustomTopics.isEmpty)
		// An older local record does not replace it.
		let older = TopicSyncState(follows: ["wl.a": TopicFollowRecord(isFollowed: true, modifiedTime: 0)], customTopics: [:])
		state = state.merged(with: older)
		#expect(state.follows["wl.a"] == follow)
	}

	@Test func malformedRecordsAreRejected() {
		#expect(TopicFollowRecord(fields: json(#"{"followed":true}"#)) == nil)
		#expect(TopicFollowRecord(fields: json(#"{"modified":"yesterday","followed":true}"#)) == nil)
		#expect(TopicFollowRecord(fields: json(#"{"modified":1,"followed":"yes"}"#)) == nil)
		#expect(TopicFollowRecord(fields: json(#"{"modified":1}"#)) == nil)
		#expect(TopicFollowRecord(fields: json(#"{"version":0,"modified":1,"followed":true}"#)) == nil)
		#expect(TopicFollowRecord(fields: json(#"{"version":1.5,"modified":1,"followed":true}"#)) == nil)
		#expect(CustomTopicRecord(fields: json(#"{"modified":1,"name":"  ","keywords":["a"]}"#)) == nil)
		#expect(CustomTopicRecord(fields: json(#"{"modified":1,"name":"A","keywords":[1]}"#)) == nil)
		#expect(CustomTopicRecord(fields: json(#"{"modified":1,"name":"A"}"#)) == nil)
		#expect(CustomTopicRecord(fields: json(#"{"modified":1,"name":"A","keywords":["a"],"minimumMatches":"two"}"#)) == nil)
		#expect(CustomTopicRecord(fields: json(#"{"modified":1,"deleted":"yes"}"#)) == nil)
		#expect(CustomTopicRecord(fields: json(#"{"modified":1,"deleted":true}"#))?.isDeleted == true)
		// Without a version the record is version 1.
		#expect(TopicFollowRecord(fields: json(#"{"modified":1,"followed":true}"#))?.isFollowed == true)
	}

	@Test func malformedStoreValuesAreIgnored() {
		let good = TopicKeyValueFormat.encodedRecord(CustomTopicRecord(topic: custom("good", "Good"), modifiedTime: 1))
		let values: [String: Data] = [
			"topics.follows": Data(#"{"wl.a":{"modified":1,"followed":true},"wl.b":"nonsense","wl.c":{"followed":true},"":{"modified":1,"followed":true}}"#.utf8),
			"topics.custom.user.good": good,
			"topics.custom.user.bad": Data("not json".utf8),
			"topics.custom.user.list": Data("[1,2]".utf8),
			"topics.custom.wl.economy": good,
			"topics.custom.user.": good,
			"something.else": good
		]
		let state = TopicKeyValueFormat.decode(values)
		#expect(Set(state.follows.keys) == ["wl.a"])
		#expect(Set(state.customTopics.keys) == ["user.good"])
		#expect(TopicKeyValueFormat.decode(["topics.follows": Data("{".utf8)]) == .empty)
	}

	@Test func customTopicIDsMustFitTheKey() {
		#expect(TopicSyncState.isValidCustomTopicID("user." + UUID().uuidString))
		#expect(!TopicSyncState.isValidCustomTopicID("user." + String(repeating: "x", count: 60)))
		#expect(!TopicSyncState.isValidCustomTopicID("wl.economy"))
		#expect(TopicKeyValueFormat.key(forCustomTopicID: "user." + UUID().uuidString)?.utf8.count ?? 99 <= 64)
	}
}

@Suite struct TopicUserDataTests {

	@Test func version1IsConvertedWithEverythingDatedNow() throws {
		let text = """
		{
		  "version": 1,
		  "customTopics": [
		    { "id": "user.A", "name": "Climate", "keywords": ["heat", "drought"], "minimumMatches": 2, "isBuiltIn": false },
		    { "id": "wl.economy", "name": "Economy", "keywords": ["x"], "minimumMatches": 1, "isBuiltIn": true },
		    { "id": "user.B", "name": "Broken" }
		  ],
		  "followedTopicIDs": ["user.A", "wl.economy", "wl.gone"]
		}
		"""
		let (userData, wasConverted) = try TopicUserData.read(Data(text.utf8), now: at(0))
		#expect(wasConverted)
		#expect(userData.state.liveCustomTopics.map(\.name) == ["Climate"])
		#expect(userData.state.liveCustomTopics.first?.minimumMatches == 2)
		#expect(userData.state.followedTopicIDs == ["user.A", "wl.economy", "wl.gone"])
		#expect(userData.state.follows.values.allSatisfy { $0.modified == at(0) })
		#expect(userData.state.customTopics["user.A"]?.modified == at(0))
		#expect(userData.accountChangeCutoff == nil)
		#expect(!userData.hasSyncedWithAccount)
	}

	@Test func aFileWithoutVersionIsVersion1() throws {
		let (userData, wasConverted) = try TopicUserData.read(Data(#"{"followedTopicIDs":["wl.a"]}"#.utf8), now: at(0))
		#expect(wasConverted)
		#expect(userData.state.followedTopicIDs == ["wl.a"])
	}

	@Test func version2RoundTrips() throws {
		var userData = TopicUserData.empty
		userData.state.saveCustomTopic(custom("x", "Climate"), now: at(0))
		userData.state.setFollowed(true, topicID: "user.x", now: at(0))
		userData.state.setFollowed(true, topicID: "wl.a", now: at(1))
		userData.state.deleteCustomTopic(id: "user.x", now: at(2))
		userData.state.customTopics["user.future"] = CustomTopicRecord(fields: json(#"{"version":3,"modified":4,"x":1}"#))
		userData.hasSyncedWithAccount = true
		userData.accountChangeCutoff = 123.456
		let (read, wasConverted) = try TopicUserData.read(userData.encoded(), now: at(99))
		#expect(!wasConverted)
		#expect(read == userData)
	}

	@Test func unreadableFileThrows() {
		#expect(throws: (any Error).self) {
			try TopicUserData.read(Data("not json".utf8), now: at(0))
		}
		#expect(throws: (any Error).self) {
			try TopicUserData.read(Data("[1]".utf8), now: at(0))
		}
	}

	@Test func afterAnAccountChangeOnlyLaterChangesArePushed() {
		var userData = TopicUserData.empty
		userData.state.setFollowed(true, topicID: "wl.a", now: at(0))
		userData.hasSyncedWithAccount = true
		userData.accountDidChange(now: at(10))
		#expect(userData.accountChangeCutoff != nil)
		#expect(!userData.hasSyncedWithAccount)
		#expect(userData.state.followedTopicIDs == ["wl.a"])
		#expect(userData.pushableState.follows.isEmpty)
		userData.state.setFollowed(true, topicID: "wl.b", now: at(20))
		#expect(Set(userData.pushableState.follows.keys) == ["wl.b"])

		// Signing in to an account again keeps the cutoff, so what was made
		// while signed out still goes up.
		let cutoff = userData.accountChangeCutoff
		userData.accountDidChange(now: at(30))
		#expect(userData.accountChangeCutoff == cutoff)
	}

	@Test func firstSignInPushesEverything() {
		var userData = TopicUserData.empty
		userData.state.setFollowed(true, topicID: "wl.a", now: at(0))
		userData.accountDidChange(now: at(10))
		#expect(userData.accountChangeCutoff == nil)
		#expect(userData.pushableState == userData.state)
	}
}

@Suite struct TopicKeyValuePlanTests {

	@Test func nothingToWriteWhenTheStoreIsCurrent() {
		var state = TopicSyncState.empty
		state.setFollowed(true, topicID: "wl.a", now: at(0))
		state.saveCustomTopic(custom("x", "X"), now: at(0))
		let first = TopicKeyValueFormat.plan(pushing: state, remote: [:], now: at(1))
		#expect(Set(first.writes.keys) == ["topics.follows", "topics.custom.user.x"])
		let second = TopicKeyValueFormat.plan(pushing: state, remote: first.writes, now: at(1))
		#expect(second.isEmpty)
		#expect(TopicKeyValueFormat.plan(pushing: .empty, remote: [:], now: at(1)).isEmpty)
	}

	@Test func writesKeepWhatOtherDevicesPutThere() {
		var mac = TopicSyncState.empty
		mac.setFollowed(true, topicID: "wl.mac", now: at(0))
		let remote = TopicKeyValueFormat.plan(pushing: mac, remote: [:], now: at(0)).writes

		var phone = TopicSyncState.empty
		phone.setFollowed(true, topicID: "wl.phone", now: at(5))
		let plan = TopicKeyValueFormat.plan(pushing: phone, remote: remote, now: at(5))
		let written = TopicKeyValueFormat.decode(plan.writes)
		#expect(written.followedTopicIDs == ["wl.mac", "wl.phone"])
	}

	@Test func onlyChangedTopicsAreWritten() {
		var state = TopicSyncState.empty
		state.saveCustomTopic(custom("x", "X"), now: at(0))
		state.saveCustomTopic(custom("y", "Y"), now: at(0))
		let remote = TopicKeyValueFormat.plan(pushing: state, remote: [:], now: at(0)).writes
		state.saveCustomTopic(custom("y", "Y2"), now: at(10))
		let plan = TopicKeyValueFormat.plan(pushing: state, remote: remote, now: at(10))
		#expect(Set(plan.writes.keys) == ["topics.custom.user.y"])
	}

	@Test func oldTombstonesAreRemovedFromTheStore() {
		var state = TopicSyncState.empty
		state.saveCustomTopic(custom("x", "X"), now: at(0))
		state.deleteCustomTopic(id: "user.x", now: at(1))
		let remote = TopicKeyValueFormat.plan(pushing: state, remote: [:], now: at(1)).writes
		#expect(remote["topics.custom.user.x"] != nil)
		let later = TopicKeyValueFormat.plan(pushing: state.pruned(now: at(200 * day)), remote: remote, now: at(200 * day))
		#expect(later.removals == ["topics.custom.user.x"])
		#expect(later.writes.isEmpty)
	}

	@Test func hundredsOfFullTopicsFit() {
		var state = TopicSyncState.empty
		for index in 0..<400 {
			let keywords = (0..<100).map { "keyword \(index)-\($0)" }
			let topic = Topic(id: "user." + UUID().uuidString, name: "Topic \(index)", keywords: keywords, minimumMatches: 2, isBuiltIn: false)
			state.saveCustomTopic(topic, now: at(Double(index)))
			state.setFollowed(true, topicID: topic.id, now: at(Double(index)))
		}
		let plan = TopicKeyValueFormat.plan(pushing: state, remote: [:], now: at(1_000))
		#expect(plan.skippedKeys.isEmpty)
		#expect(plan.writes.count == 401)
		let total = plan.writes.reduce(0) { $0 + $1.key.utf8.count + $1.value.count }
		#expect(total < TopicKeyValueFormat.maximumTotalBytes)
	}

	@Test func writesBeyondTheLimitsAreSkippedNewestFirstInLine() {
		var state = TopicSyncState.empty
		for index in 0..<5 {
			state.saveCustomTopic(custom("t\(index)", "T\(index)"), now: at(Double(index)))
		}
		state.setFollowed(true, topicID: "wl.a", now: at(0))
		let plan = TopicKeyValueFormat.plan(pushing: state, remote: [:], otherKeyCount: TopicKeyValueFormat.maximumKeyCount - 3, now: at(10))
		#expect(Set(plan.writes.keys) == ["topics.follows", "topics.custom.user.t4", "topics.custom.user.t3"])
		#expect(Set(plan.skippedKeys) == ["topics.custom.user.t0", "topics.custom.user.t1", "topics.custom.user.t2"])

		let full = TopicKeyValueFormat.plan(pushing: state, remote: [:], otherByteCount: TopicKeyValueFormat.maximumTotalBytes, now: at(10))
		#expect(full.writes.isEmpty)
		#expect(full.skippedKeys.count == 6)
	}

	@Test func storeThatConvergesFromTwoDevices() {
		// Each device merges the store into its own records, then plans its
		// writes; whichever order, both end with the same records.
		var phone = TopicSyncState.empty
		phone.setFollowed(true, topicID: "wl.a", now: at(0))
		phone.saveCustomTopic(custom("p", "Phone"), now: at(1))
		var mac = TopicSyncState.empty
		mac.setFollowed(true, topicID: "wl.b", now: at(2))
		mac.saveCustomTopic(custom("m", "Mac"), now: at(3))

		var store = [String: Data]()
		for device in [phone, mac, phone] {
			let plan = TopicKeyValueFormat.plan(pushing: device, remote: store, now: at(10))
			store.merge(plan.writes) { _, new in new }
		}
		let final = TopicKeyValueFormat.decode(store)
		#expect(final == phone.merged(with: mac))
	}
}
