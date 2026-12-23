//
//  StoryNotificationEngine.swift
//  StoryKit
//
//  Decides which story notifications to send: which stories qualify for
//  which kind, one story one kind, the cooldowns, the Morning Digest and
//  the bookkeeping that remembers all of it between launches. Pure: the app
//  gathers the stories (StoryNotificationCandidate) and the settings, and
//  sends what comes back. See Technotes/Notifications.md.
//

import Foundation

/// A story as the engine sees it at one moment.
public struct StoryNotificationCandidate: Sendable, Hashable {
	public let storyID: String
	public let headline: String
	/// The story's sources (feeds).
	public let sourceIDs: Set<String>
	/// The story's first article.
	public let startDate: Date
	/// The reader has opened the story.
	public let isOpened: Bool
	/// The story's topics, followed ones first.
	public let topicNames: [String]
	/// The story's followed topics, in name order.
	public let followedTopicNames: [String]
	/// The story's followed topics, in the topic store's order (by name).
	/// The first of those that notify and that the story qualifies for is
	/// the one it notifies under.
	public let followedTopics: [StoryNotificationTopic]
	/// The story's listed coverage gap while Coverage Gaps is unlocked, else nil.
	public let gap: StoryNotificationGap?
	/// Saved, with Notify Me of Updates on.
	public let notifiesOfUpdates: Bool
	/// Names of the story's sources, by source ID, for saved-story updates.
	public let sourceNamesByID: [String: String]

	/// `followedTopics` nil: one for each of `followedTopicNames`, its ID the name.
	public init(storyID: String, headline: String, sourceIDs: Set<String>, startDate: Date, isOpened: Bool = false, topicNames: [String] = [], followedTopicNames: [String] = [], followedTopics: [StoryNotificationTopic]? = nil, gap: StoryNotificationGap? = nil, notifiesOfUpdates: Bool = false, sourceNamesByID: [String: String] = [:]) {
		self.storyID = storyID
		self.headline = headline
		self.sourceIDs = sourceIDs
		self.startDate = startDate
		self.isOpened = isOpened
		self.topicNames = topicNames
		self.followedTopicNames = followedTopicNames
		self.followedTopics = followedTopics ?? followedTopicNames.map { StoryNotificationTopic(id: $0, name: $0) }
		self.gap = gap
		self.notifiesOfUpdates = notifiesOfUpdates
		self.sourceNamesByID = sourceNamesByID
	}

	public var sourceCount: Int {
		sourceIDs.count
	}

	func item(at date: Date, newSources: [StoryNotificationSource] = []) -> StoryNotificationItem {
		StoryNotificationItem(storyID: storyID, headline: headline, sourceCount: sourceCount, topicNames: topicNames, followedTopicNames: followedTopicNames, gap: gap, newSources: newSources, date: date)
	}
}

/// The reader's notification settings.
public struct StoryNotificationSettings: Sendable, Hashable {
	public var enabledKinds: Set<StoryNotificationKind>
	public var cooldowns: [StoryNotificationKind: StoryNotificationCooldown]
	/// Hour and minute of the Morning Digest; nil when it is off.
	public var digestTime: DateComponents?
	/// Followed topics' notification levels, by topic ID. A topic not here is `.none`.
	public var topicLevels: [String: TopicNotificationLevel]

	public init(enabledKinds: Set<StoryNotificationKind> = Set(StoryNotificationKind.allCases.filter(\.isEnabledByDefault)), cooldowns: [StoryNotificationKind: StoryNotificationCooldown] = [:], digestTime: DateComponents? = nil, topicLevels: [String: TopicNotificationLevel] = [:]) {
		self.enabledKinds = enabledKinds
		self.cooldowns = cooldowns
		self.digestTime = digestTime
		self.topicLevels = topicLevels
	}

	public func level(forTopicID topicID: String) -> TopicNotificationLevel {
		topicLevels[topicID] ?? .none
	}

	/// The digest is on exactly when it has a time.
	public func isEnabled(_ kind: StoryNotificationKind) -> Bool {
		if kind == .digest {
			return digestTime != nil
		}
		return enabledKinds.contains(kind)
	}

	public func cooldown(for kind: StoryNotificationKind) -> StoryNotificationCooldown {
		cooldowns[kind] ?? kind.defaultCooldown
	}
}

/// Everything one evaluation looks at.
public struct StoryNotificationContext: Sendable {
	public var now: Date
	/// Multi-source stories and saved stories, each once.
	public var candidates: [StoryNotificationCandidate]
	public var settings: StoryNotificationSettings
	/// The reader's feeds (sources) that published in the last 7 days.
	public var recentlyActiveSourceCount: Int
	public var isCoverageGapsUnlocked: Bool
	/// False until the story pipeline has restored its stories: then only
	/// cooldowns end and the digest is delivered; nothing qualifies, and no
	/// bookkeeping about stories is changed.
	public var storiesAreAvailable: Bool
	/// True while the story pipeline restores or backfills stories: what
	/// qualifies is recorded, and nothing is sent.
	public var isQuiet: Bool
	/// Kinds whose qualifying stories are recorded without notifying this
	/// time: Followed Topics after the reader follows a topic.
	public var baselineKinds: Set<StoryNotificationKind>
	/// Topics whose qualifying stories are recorded without notifying this
	/// time: those whose notification level changed.
	public var baselineTopicIDs: Set<String>
	public var calendar: Calendar

	public init(now: Date, candidates: [StoryNotificationCandidate], settings: StoryNotificationSettings, recentlyActiveSourceCount: Int, isCoverageGapsUnlocked: Bool, storiesAreAvailable: Bool = true, isQuiet: Bool = false, baselineKinds: Set<StoryNotificationKind> = [], baselineTopicIDs: Set<String> = [], calendar: Calendar = .current) {
		self.now = now
		self.candidates = candidates
		self.settings = settings
		self.recentlyActiveSourceCount = recentlyActiveSourceCount
		self.isCoverageGapsUnlocked = isCoverageGapsUnlocked
		self.storiesAreAvailable = storiesAreAvailable
		self.isQuiet = isQuiet
		self.baselineKinds = baselineKinds
		self.baselineTopicIDs = baselineTopicIDs
		self.calendar = calendar
	}
}

/// The bookkeeping kept between evaluations, and between launches.
public struct StoryNotificationState: Codable, Sendable, Hashable {

	/// The kind a story notified under, and when.
	public struct Claim: Codable, Sendable, Hashable {
		public let kind: StoryNotificationKind
		public let date: Date
	}

	/// The sources a saved story with updates on is known to have.
	public struct SavedBaseline: Codable, Sendable, Hashable {
		public var sourceIDs: Set<String>
		public var date: Date
	}

	/// The Morning Digest scheduled for its next time.
	public struct PendingDigest: Codable, Sendable, Hashable {
		public let id: String
		public let date: Date
		public let storyCount: Int
		public let items: [StoryNotificationItem]

		public var draft: StoryNotificationDraft {
			StoryNotificationDraft(id: id, kind: .digest, date: date, items: items, digestStoryCount: storyCount)
		}
	}

	/// False until the first evaluation after the stories were restored:
	/// what qualifies then is recorded without notifying, so a first launch
	/// after updating sends nothing about stories that already exist.
	public var isSeeded = false
	/// Story ID to the kind it notified under. Saved-story updates are not here.
	public var claims = [String: Claim]()
	/// Kind (raw value) to the stories seen qualifying for it, notified or
	/// not, with when they were first seen. A story notifies only when it
	/// newly qualifies. Followed Topics are kept per topic
	/// (`observedKey(forTopicID:)`); 1.2 kept them under the kind.
	public var observed = [String: [String: Date]]()
	/// Saved stories with updates on, by story ID.
	public var savedBaselines = [String: SavedBaseline]()
	public var cooldowns = [StoryNotificationCooldownState]()
	public var pendingDigest: PendingDigest?
	/// When the last digest was delivered.
	public var lastDigestDate: Date?
	public var wasCoverageGapsUnlocked = false

	public init() {}

	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		isSeeded = try container.decodeIfPresent(Bool.self, forKey: .isSeeded) ?? false
		claims = try container.decodeIfPresent([String: Claim].self, forKey: .claims) ?? [:]
		observed = try container.decodeIfPresent([String: [String: Date]].self, forKey: .observed) ?? [:]
		savedBaselines = try container.decodeIfPresent([String: SavedBaseline].self, forKey: .savedBaselines) ?? [:]
		cooldowns = try container.decodeIfPresent([StoryNotificationCooldownState].self, forKey: .cooldowns) ?? []
		pendingDigest = try container.decodeIfPresent(PendingDigest.self, forKey: .pendingDigest)
		lastDigestDate = try container.decodeIfPresent(Date.self, forKey: .lastDigestDate)
		wasCoverageGapsUnlocked = try container.decodeIfPresent(Bool.self, forKey: .wasCoverageGapsUnlocked) ?? false
	}

	/// Every notification waiting for its time: combined ones at their
	/// cooldown's end, and the digest. Soonest first.
	public var pendingDrafts: [StoryNotificationDraft] {
		var drafts = cooldowns.compactMap(\.pendingDraft)
		if let pendingDigest {
			drafts.append(pendingDigest.draft)
		}
		return drafts.sorted { lhs, rhs in
			if lhs.date != rhs.date {
				return lhs.date < rhs.date
			}
			return lhs.id < rhs.id
		}
	}

	/// The key in `observed` of the stories seen qualifying for a followed topic.
	public static func observedKey(forTopicID topicID: String) -> String {
		StoryNotificationKind.followedTopics.rawValue + ":" + topicID
	}

	/// The state of the cooldown of `kind`, of `storyID` for saved stories, of `topicID` for followed topics.
	func cooldownIndex(kind: StoryNotificationKind, storyID: String?, topicID: String? = nil) -> Int? {
		cooldowns.firstIndex { $0.kind == kind && $0.storyID == storyID && $0.topicID == topicID }
	}
}

public enum StoryNotificationEngine {

	/// A story qualifies for Followed Topics at this many sources.
	public static let followedTopicMinimumSourceCount = 3
	/// A big story has at least this many sources…
	public static let bigStoryMinimumSourceCount = 5
	/// …and is covered by at least this share of the reader's recently active feeds.
	public static let bigStoryMinimumShare = 0.5
	/// Feeds that published within this long count as recently active.
	public static let recentActivityInterval: TimeInterval = 7 * 24 * 60 * 60
	/// The digest counts stories that began within this long before its time.
	public static let digestPeriod: TimeInterval = 24 * 60 * 60
	/// A digest story has at least this many sources.
	public static let digestMinimumSourceCount = 2
	/// Most stories a digest lists.
	public static let maximumDigestStoryCount = 10
	/// Bookkeeping about a story is forgotten this long after it was made,
	/// once the story is gone.
	public static let bookkeepingRetention: TimeInterval = 30 * 24 * 60 * 60

	public struct Outcome: Sendable {
		public var state: StoryNotificationState
		/// To send now and list.
		public var immediate: [StoryNotificationDraft]
		/// Sent by the system at their time while the app was not running
		/// (combined notifications and the digest), to list now.
		public var delivered: [StoryNotificationDraft]
		/// Waiting for their time; each is a pending system notification.
		public var pending: [StoryNotificationDraft]
	}

	// MARK: Qualification

	/// The story's followed topics it qualifies for at their notification
	/// level, in the candidate's order: All Stories at 3 sources, Big
	/// Stories when it is a big story. The story notifies under the first.
	public static func qualifyingTopics(_ candidate: StoryNotificationCandidate, settings: StoryNotificationSettings, recentlyActiveSourceCount: Int) -> [StoryNotificationTopic] {
		candidate.followedTopics.filter { topic in
			switch settings.level(forTopicID: topic.id) {
			case .none:
				false
			case .allStories:
				candidate.sourceCount >= followedTopicMinimumSourceCount
			case .bigStories:
				qualifiesAsBigStory(candidate, recentlyActiveSourceCount: recentlyActiveSourceCount)
			}
		}
	}

	public static func qualifiesForFollowedTopics(_ candidate: StoryNotificationCandidate, settings: StoryNotificationSettings, recentlyActiveSourceCount: Int) -> Bool {
		!qualifyingTopics(candidate, settings: settings, recentlyActiveSourceCount: recentlyActiveSourceCount).isEmpty
	}

	public static func qualifiesForCoverageGap(_ candidate: StoryNotificationCandidate, isCoverageGapsUnlocked: Bool) -> Bool {
		guard isCoverageGapsUnlocked, let gap = candidate.gap else {
			return false
		}
		return gap.isOpenAndStrong
	}

	public static func qualifiesAsBigStory(_ candidate: StoryNotificationCandidate, recentlyActiveSourceCount: Int) -> Bool {
		guard candidate.sourceCount >= bigStoryMinimumSourceCount else {
			return false
		}
		return Double(candidate.sourceCount) >= bigStoryMinimumShare * Double(recentlyActiveSourceCount)
	}

	/// The claiming kinds `candidate` qualifies for now, in claiming order.
	public static func qualifyingKinds(_ candidate: StoryNotificationCandidate, context: StoryNotificationContext) -> [StoryNotificationKind] {
		StoryNotificationKind.claimingKinds.filter { kind in
			switch kind {
			case .followedTopics:
				qualifiesForFollowedTopics(candidate, settings: context.settings, recentlyActiveSourceCount: context.recentlyActiveSourceCount)
			case .coverageGap:
				qualifiesForCoverageGap(candidate, isCoverageGapsUnlocked: context.isCoverageGapsUnlocked)
			case .bigStory:
				qualifiesAsBigStory(candidate, recentlyActiveSourceCount: context.recentlyActiveSourceCount)
			case .savedStoryUpdate, .digest:
				false
			}
		}
	}

	// MARK: Evaluation

	public static func evaluate(_ state: StoryNotificationState, context: StoryNotificationContext, makeID: () -> String = { UUID().uuidString }) -> Outcome {
		var state = state
		let now = context.now
		let settings = context.settings
		var delivered = [StoryNotificationDraft]()

		// Cooldowns that have ended deliver what they held; the digest whose time has come is delivered.
		// 1.2's one Followed Topics cooldown delivers what it held and starts no next one.
		for index in state.cooldowns.indices {
			let cooldown = state.cooldowns[index]
			let interval = cooldown.isSharedTopicCooldown ? 0 : settings.cooldown(for: cooldown.kind).timeInterval
			if let draft = state.cooldowns[index].advance(to: now, interval: interval) {
				delivered.append(draft)
			}
		}
		if let pendingDigest = state.pendingDigest, pendingDigest.date <= now {
			delivered.append(pendingDigest.draft)
			state.lastDigestDate = pendingDigest.date
			state.pendingDigest = nil
		}

		// A kind turned off drops what it held, and its cooldown; so does a topic that no longer notifies.
		state.cooldowns.removeAll { cooldown in
			guard settings.isEnabled(cooldown.kind) else {
				return true
			}
			if cooldown.isSharedTopicCooldown {
				return cooldown.held.isEmpty
			}
			if cooldown.kind == .followedTopics, let topicID = cooldown.topicID {
				return settings.level(forTopicID: topicID) == .none
			}
			return false
		}
		if !settings.isEnabled(.digest) {
			state.pendingDigest = nil
		}

		guard context.storiesAreAvailable else {
			state.cooldowns.removeAll { $0.isFinished(at: now) }
			return Outcome(state: state, immediate: [], delivered: delivered, pending: state.pendingDrafts)
		}

		let isQuiet = context.isQuiet || !state.isSeeded
		var baselineKinds = context.baselineKinds
		if context.isCoverageGapsUnlocked && !state.wasCoverageGapsUnlocked {
			// Unlocking finds every gap at once; none of them is news.
			baselineKinds.insert(.coverageGap)
		}
		state.wasCoverageGapsUnlocked = context.isCoverageGapsUnlocked

		// Stories opened since they were held are not sent. Saved-story updates are about stories the reader has read.
		let openedStoryIDs = Set(context.candidates.filter(\.isOpened).map(\.storyID))
		for index in state.cooldowns.indices where state.cooldowns[index].kind != .savedStoryUpdate {
			state.cooldowns[index].dropHeld(storyIDs: openedStoryIDs)
		}

		var newItemsByKind = [StoryNotificationKind: [StoryNotificationItem]]()
		var newTopicItems = [(topic: StoryNotificationTopic, items: [StoryNotificationItem])]()
		var savedItems = [StoryNotificationItem]()
		var notifyingSavedStoryIDs = Set<String>()

		for candidate in context.candidates {
			let storyID = candidate.storyID

			// Saved-story updates: new sources since the story was saved, or since the last update.
			if candidate.notifiesOfUpdates {
				notifyingSavedStoryIDs.insert(storyID)
				if let baseline = state.savedBaselines[storyID] {
					let newSourceIDs = candidate.sourceIDs.subtracting(baseline.sourceIDs)
					if !newSourceIDs.isEmpty {
						state.savedBaselines[storyID] = StoryNotificationState.SavedBaseline(sourceIDs: baseline.sourceIDs.union(candidate.sourceIDs), date: now)
						if !isQuiet && settings.isEnabled(.savedStoryUpdate) {
							let newSources = newSourceIDs.sorted().map { StoryNotificationSource(id: $0, name: candidate.sourceNamesByID[$0]) }
							savedItems.append(candidate.item(at: now, newSources: newSources))
						}
					}
				} else {
					state.savedBaselines[storyID] = StoryNotificationState.SavedBaseline(sourceIDs: candidate.sourceIDs, date: now)
				}
			}

			// The other kinds: the first one the story newly qualifies for, once.
			// Followed Topics: each topic by itself; the first topic the story newly qualifies for.
			var newKind: StoryNotificationKind?
			var newTopic: StoryNotificationTopic?
			for kind in qualifyingKinds(candidate, context: context) {
				if kind == .followedTopics {
					for topic in qualifyingTopics(candidate, settings: settings, recentlyActiveSourceCount: context.recentlyActiveSourceCount) {
						let key = StoryNotificationState.observedKey(forTopicID: topic.id)
						guard state.observed[key]?[storyID] == nil else {
							continue
						}
						state.observed[key, default: [:]][storyID] = now
						if newKind == nil && settings.isEnabled(kind) && !baselineKinds.contains(kind) && !context.baselineTopicIDs.contains(topic.id) {
							newKind = kind
							newTopic = topic
						}
					}
					continue
				}
				guard state.observed[kind.rawValue]?[storyID] == nil else {
					continue
				}
				state.observed[kind.rawValue, default: [:]][storyID] = now
				if newKind == nil && settings.isEnabled(kind) && !baselineKinds.contains(kind) {
					newKind = kind
				}
			}
			guard let newKind, !isQuiet, !candidate.isOpened, state.claims[storyID] == nil else {
				continue
			}
			state.claims[storyID] = StoryNotificationState.Claim(kind: newKind, date: now)
			if let newTopic {
				if let index = newTopicItems.firstIndex(where: { $0.topic.id == newTopic.id }) {
					newTopicItems[index].items.append(candidate.item(at: now))
				} else {
					newTopicItems.append((topic: newTopic, items: [candidate.item(at: now)]))
				}
			} else {
				newItemsByKind[newKind, default: []].append(candidate.item(at: now))
			}
		}

		// Turning updates off, or unsaving, forgets the story's sources; turning them on again starts afresh.
		state.savedBaselines = state.savedBaselines.filter { notifyingSavedStoryIDs.contains($0.key) }

		var immediate = [StoryNotificationDraft]()
		let topicInterval = settings.cooldown(for: .followedTopics).timeInterval
		for (topic, items) in newTopicItems {
			let index = cooldownIndex(in: &state, kind: .followedTopics, storyID: nil, topicID: topic.id)
			state.cooldowns[index].topicName = topic.name
			if let draft = state.cooldowns[index].add(items, now: now, interval: topicInterval, makeID: makeID) {
				immediate.append(draft)
			}
		}
		for kind in StoryNotificationKind.claimingKinds {
			guard let items = newItemsByKind[kind] else {
				continue
			}
			let index = cooldownIndex(in: &state, kind: kind, storyID: nil)
			if let draft = state.cooldowns[index].add(items, now: now, interval: settings.cooldown(for: kind).timeInterval, makeID: makeID) {
				immediate.append(draft)
			}
		}
		for item in savedItems {
			let index = cooldownIndex(in: &state, kind: .savedStoryUpdate, storyID: item.storyID)
			if let draft = state.cooldowns[index].add([item], now: now, interval: settings.cooldown(for: .savedStoryUpdate).timeInterval, makeID: makeID) {
				immediate.append(draft)
			}
		}
		state.cooldowns.removeAll { $0.isFinished(at: now) }

		scheduleDigest(&state, context: context, makeID: makeID)
		prune(&state, presentStoryIDs: Set(context.candidates.map(\.storyID)), now: now)

		if !context.isQuiet {
			state.isSeeded = true
		}
		return Outcome(state: state, immediate: immediate, delivered: delivered, pending: state.pendingDrafts)
	}

	// MARK: Digest

	/// The next digest time after `date`.
	public static func nextDigestDate(after date: Date, time: DateComponents, calendar: Calendar) -> Date? {
		var components = DateComponents()
		components.hour = time.hour ?? 0
		components.minute = time.minute ?? 0
		components.second = 0
		return calendar.nextDate(after: date, matching: components, matchingPolicy: .nextTime)
	}

	/// The digest for `digestDate`: multi-source stories not opened that
	/// began within the day before it, most sources first. Nil when there are none.
	public static func digest(for digestDate: Date, candidates: [StoryNotificationCandidate], id: String, now: Date) -> StoryNotificationState.PendingDigest? {
		let periodStart = digestDate.addingTimeInterval(-digestPeriod)
		let stories = candidates.filter { candidate in
			candidate.sourceCount >= digestMinimumSourceCount && !candidate.isOpened && candidate.startDate >= periodStart && candidate.startDate <= digestDate
		}
		guard !stories.isEmpty else {
			return nil
		}
		let items = stories.map { $0.item(at: now) }.sorted { lhs, rhs in
			StoryNotificationItem.isOrderedBefore(lhs, rhs)
		}
		return StoryNotificationState.PendingDigest(id: id, date: digestDate, storyCount: stories.count, items: Array(items.prefix(maximumDigestStoryCount)))
	}

	static func scheduleDigest(_ state: inout StoryNotificationState, context: StoryNotificationContext, makeID: () -> String) {
		guard let time = context.settings.digestTime else {
			state.pendingDigest = nil
			return
		}
		let after = max(context.now, state.lastDigestDate ?? .distantPast)
		guard let digestDate = nextDigestDate(after: after, time: time, calendar: context.calendar) else {
			state.pendingDigest = nil
			return
		}
		let id = state.pendingDigest?.date == digestDate ? (state.pendingDigest?.id ?? makeID()) : makeID()
		state.pendingDigest = digest(for: digestDate, candidates: context.candidates, id: id, now: context.now)
	}

	// MARK: Bookkeeping

	static func cooldownIndex(in state: inout StoryNotificationState, kind: StoryNotificationKind, storyID: String?, topicID: String? = nil) -> Int {
		if let index = state.cooldownIndex(kind: kind, storyID: storyID, topicID: topicID) {
			return index
		}
		state.cooldowns.append(StoryNotificationCooldownState(kind: kind, storyID: storyID, topicID: topicID))
		return state.cooldowns.count - 1
	}

	/// Forgets claims and observations of stories that are gone, once they are old.
	static func prune(_ state: inout StoryNotificationState, presentStoryIDs: Set<String>, now: Date) {
		let cutoff = now.addingTimeInterval(-bookkeepingRetention)
		state.claims = state.claims.filter { storyID, claim in
			presentStoryIDs.contains(storyID) || claim.date >= cutoff
		}
		for (kind, datesByStoryID) in state.observed {
			let kept = datesByStoryID.filter { storyID, date in
				presentStoryIDs.contains(storyID) || date >= cutoff
			}
			state.observed[kind] = kept.isEmpty ? nil : kept
		}
	}
}

/// The file the app keeps the records and the bookkeeping in.
public struct StoryNotificationArchive: Codable, Sendable, Hashable {

	public static let currentVersion = 1

	public var version: Int
	/// Newest first.
	public var records: [StoryNotificationRecord]
	public var state: StoryNotificationState

	public init(records: [StoryNotificationRecord] = [], state: StoryNotificationState = StoryNotificationState()) {
		self.version = Self.currentVersion
		self.records = records
		self.state = state
	}

	public static let empty = StoryNotificationArchive()

	/// Throws when the data is not an archive. Records that are too old are left out.
	public static func decoded(from data: Data, now: Date) throws -> StoryNotificationArchive {
		var archive = try JSONDecoder().decode(StoryNotificationArchive.self, from: data)
		archive.records = StoryNotificationRecords.pruned(archive.records, now: now)
		return archive
	}

	public func encoded() throws -> Data {
		let encoder = JSONEncoder()
		encoder.outputFormatting = [.sortedKeys]
		encoder.dateEncodingStrategy = .deferredToDate
		return try encoder.encode(self)
	}
}
