//
//  StoryNotificationDraft.swift
//  StoryKit
//
//  What a notification is about, before the app words it: the stories in
//  it and the facts its wording needs. The app turns a draft into a
//  notification and a record (StoryNotificationStrings).
//

import Foundation

/// A source a saved story gained.
public struct StoryNotificationSource: Codable, Sendable, Hashable {
	public let id: String
	/// The feed's name, when it is known.
	public let name: String?

	public init(id: String, name: String?) {
		self.id = id
		self.name = name
	}
}

/// A followed topic, as a notification names it.
public struct StoryNotificationTopic: Codable, Sendable, Hashable {
	public let id: String
	public let name: String

	public init(id: String, name: String) {
		self.id = id
		self.name = name
	}
}

/// The coverage gap a story has: the side its sources under-cover.
public struct StoryNotificationGap: Codable, Sendable, Hashable {
	public let side: LeanSide
	public let coveringSourceCount: Int
	public let activeSourceCount: Int
	public let strength: CoverageGapStrength
	public let isClosed: Bool

	public init(side: LeanSide, coveringSourceCount: Int, activeSourceCount: Int, strength: CoverageGapStrength, isClosed: Bool) {
		self.side = side
		self.coveringSourceCount = coveringSourceCount
		self.activeSourceCount = activeSourceCount
		self.strength = strength
		self.isClosed = isClosed
	}

	public init(_ gap: CoverageGap) {
		self.init(side: gap.side, coveringSourceCount: gap.primary.coveringSourceCount, activeSourceCount: gap.primary.activeSourceCount, strength: gap.strength, isClosed: gap.isClosed)
	}

	/// What a Strong Coverage Gaps notification needs: an open gap at Strong.
	public var isOpenAndStrong: Bool {
		strength == .strong && !isClosed
	}
}

/// One story in a notification, with what its wording needs, as it was
/// when it qualified.
public struct StoryNotificationItem: Codable, Sendable, Hashable {
	public let storyID: String
	public var headline: String
	public var sourceCount: Int
	/// The story's topics, followed ones first.
	public var topicNames: [String]
	/// The story's followed topics, in name order.
	public var followedTopicNames: [String]
	public var gap: StoryNotificationGap?
	/// Saved-story updates: the sources the story gained.
	public var newSources: [StoryNotificationSource]
	public var date: Date

	public init(storyID: String, headline: String, sourceCount: Int, topicNames: [String] = [], followedTopicNames: [String] = [], gap: StoryNotificationGap? = nil, newSources: [StoryNotificationSource] = [], date: Date) {
		self.storyID = storyID
		self.headline = headline
		self.sourceCount = sourceCount
		self.topicNames = topicNames
		self.followedTopicNames = followedTopicNames
		self.gap = gap
		self.newSources = newSources
		self.date = date
	}

	/// This item with a later one of the same story folded in: the later
	/// headline and counts, and the sources gained by both.
	func merged(with later: StoryNotificationItem) -> StoryNotificationItem {
		var merged = later
		var sources = newSources
		let knownIDs = Set(sources.map(\.id))
		for source in later.newSources where !knownIDs.contains(source.id) {
			sources.append(source)
		}
		merged.newSources = sources
		return merged
	}

	/// Most sources first, then newest, then by story ID.
	static func isOrderedBefore(_ lhs: StoryNotificationItem, _ rhs: StoryNotificationItem) -> Bool {
		if lhs.sourceCount != rhs.sourceCount {
			return lhs.sourceCount > rhs.sourceCount
		}
		if lhs.date != rhs.date {
			return lhs.date > rhs.date
		}
		return lhs.storyID < rhs.storyID
	}
}

/// A notification to send, or one that was sent: its kind, when, and its stories.
public struct StoryNotificationDraft: Identifiable, Sendable, Hashable {
	public let id: String
	public let kind: StoryNotificationKind
	/// When it is, or was, delivered.
	public let date: Date
	/// Most sources first.
	public let items: [StoryNotificationItem]
	/// The digest: how many stories there were since yesterday (`items` are the top ones).
	public let digestStoryCount: Int?
	/// Followed Topics: the topic it is for. Nil only for a combined
	/// notification held by 1.2's one cooldown for every topic.
	public let topic: StoryNotificationTopic?

	public init(id: String, kind: StoryNotificationKind, date: Date, items: [StoryNotificationItem], digestStoryCount: Int? = nil, topic: StoryNotificationTopic? = nil) {
		self.id = id
		self.kind = kind
		self.date = date
		self.items = items.sorted(by: StoryNotificationItem.isOrderedBefore)
		self.digestStoryCount = digestStoryCount
		self.topic = topic
	}

	public var storyIDs: [String] {
		items.map(\.storyID)
	}

	/// True when it is about more than one story: it opens the Notifications list.
	public var isCombined: Bool {
		items.count > 1
	}

	public var wording: StoryNotificationWording {
		StoryNotificationWording(self)
	}
}

/// What a notification says, before it is put into words: the app's
/// strings turn each case into text.
public struct StoryNotificationWording: Sendable, Hashable {

	/// Most topics a combined notification names.
	public static let maximumTopicCount = 3
	/// Most source names a saved-story update names.
	public static let maximumSourceNameCount = 2
	/// Most headlines the digest names.
	public static let maximumDigestHeadlineCount = 3

	/// The "why" line.
	public enum Title: Sendable, Hashable {
		/// "Economy". Nil when the story has no followed topic left.
		case followedTopic(String?)
		/// "Coverage Gap"
		case coverageGap
		/// "Big Story"
		case bigStory
		/// "Saved Story · 4 More Sources"
		case savedStory(newSourceCount: Int)
		/// "Economy · 3 New Stories": several stories in one followed topic.
		case topicCombined(String, storyCount: Int)
		/// "Big Stories · 3 New Stories". For Followed Topics only a
		/// notification held by 1.2's one cooldown for every topic:
		/// "Followed Topics · 3 New Stories".
		case combined(StoryNotificationKind, storyCount: Int)
		/// "Morning Digest"
		case digest
	}

	/// The subtitle.
	public enum Headline: Sendable, Hashable {
		case headline(String)
		/// The topics of several stories, to be joined as a list.
		case topics([String])
		/// "12 stories since yesterday"
		case digestStoryCount(Int)
	}

	/// The body: one line of context.
	public enum Detail: Sendable, Hashable {
		/// "6 of your sources are covering this."
		case sourcesCovering(Int)
		/// "Not covered by your Right sources."
		case notCovered(LeanSide)
		/// "Only 1 of your 5 Right sources is covering this."
		case partlyCovered(LeanSide, covering: Int, active: Int)
		/// "Capitol Ledger, Harbor Standard and 2 more."
		case sourceNames([String], moreCount: Int)
		/// A combined notification's leading story.
		case headline(String)
		/// "Plus 2 more stories."
		case moreStories(Int)
		/// The digest's top stories.
		case headlines([String])
	}

	public let title: Title
	public let headline: Headline
	public let detail: Detail?

	public init(title: Title, headline: Headline, detail: Detail?) {
		self.title = title
		self.headline = headline
		self.detail = detail
	}

	init(_ draft: StoryNotificationDraft) {
		if draft.kind == .digest {
			let headlines = draft.items.prefix(Self.maximumDigestHeadlineCount).map(\.headline)
			self.init(title: .digest, headline: .digestStoryCount(draft.digestStoryCount ?? draft.items.count), detail: headlines.isEmpty ? nil : .headlines(Array(headlines)))
			return
		}
		guard let lead = draft.items.first else {
			self.init(title: .combined(draft.kind, storyCount: 0), headline: .headline(""), detail: nil)
			return
		}
		if draft.items.count == 1 {
			self = Self.single(kind: draft.kind, item: lead, topic: draft.topic)
			return
		}
		if draft.kind == .followedTopics, let topic = draft.topic {
			self.init(title: .topicCombined(topic.name, storyCount: draft.items.count), headline: .headline(lead.headline), detail: .moreStories(draft.items.count - 1))
			return
		}

		let topics = Self.topicNames(of: draft.items, followedOnly: draft.kind == .followedTopics)
		let title = Title.combined(draft.kind, storyCount: draft.items.count)
		if topics.isEmpty {
			self.init(title: title, headline: .headline(lead.headline), detail: .moreStories(draft.items.count - 1))
		} else {
			self.init(title: title, headline: .topics(topics), detail: .headline(lead.headline))
		}
	}

	static func single(kind: StoryNotificationKind, item: StoryNotificationItem, topic: StoryNotificationTopic? = nil) -> StoryNotificationWording {
		let headline = Headline.headline(item.headline)
		switch kind {
		case .savedStoryUpdate:
			return StoryNotificationWording(title: .savedStory(newSourceCount: item.newSources.count), headline: headline, detail: sourceNamesDetail(item.newSources))
		case .followedTopics:
			return StoryNotificationWording(title: .followedTopic(topic?.name ?? item.followedTopicNames.first), headline: headline, detail: .sourcesCovering(item.sourceCount))
		case .coverageGap:
			guard let gap = item.gap else {
				return StoryNotificationWording(title: .coverageGap, headline: headline, detail: nil)
			}
			let detail: Detail = gap.coveringSourceCount == 0 ? .notCovered(gap.side) : .partlyCovered(gap.side, covering: gap.coveringSourceCount, active: gap.activeSourceCount)
			return StoryNotificationWording(title: .coverageGap, headline: headline, detail: detail)
		case .bigStory:
			return StoryNotificationWording(title: .bigStory, headline: headline, detail: .sourcesCovering(item.sourceCount))
		case .digest:
			return StoryNotificationWording(title: .digest, headline: .digestStoryCount(1), detail: .headlines([item.headline]))
		}
	}

	/// The first two named sources and how many more; nil when none is named.
	static func sourceNamesDetail(_ sources: [StoryNotificationSource]) -> Detail? {
		let names = sources.compactMap(\.name).filter { !$0.isEmpty }
		guard !names.isEmpty else {
			return nil
		}
		let shown = Array(names.prefix(maximumSourceNameCount))
		return .sourceNames(shown, moreCount: sources.count - shown.count)
	}

	/// The items' topics, most common first, then in the order they first
	/// appear; at most `maximumTopicCount`.
	static func topicNames(of items: [StoryNotificationItem], followedOnly: Bool) -> [String] {
		var counts = [String: Int]()
		var order = [String]()
		for item in items {
			var namesInItem = Set<String>()
			for name in followedOnly ? item.followedTopicNames : item.topicNames where !namesInItem.contains(name) {
				namesInItem.insert(name)
				if counts[name] == nil {
					order.append(name)
				}
				counts[name, default: 0] += 1
			}
		}
		let ranked = order.enumerated().sorted { lhs, rhs in
			let lhsCount = counts[lhs.element] ?? 0
			let rhsCount = counts[rhs.element] ?? 0
			if lhsCount != rhsCount {
				return lhsCount > rhsCount
			}
			return lhs.offset < rhs.offset
		}
		return Array(ranked.prefix(maximumTopicCount).map(\.element))
	}
}
