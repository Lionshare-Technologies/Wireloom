//
//  StoryNotificationCooldownState.swift
//  StoryKit
//
//  One cooldown: a kind's (for saved stories, one story's; for followed
//  topics, one topic's). The first
//  item is sent at once and starts the cooldown; items during it are held,
//  and at its end are sent as one combined notification, which starts the
//  next cooldown. Nothing is dropped. See Technotes/Notifications.md.
//

import Foundation

public struct StoryNotificationCooldownState: Codable, Sendable, Hashable {

	public let kind: StoryNotificationKind
	/// Set for saved-story updates, whose cooldown is per story.
	public let storyID: String?
	/// Set for Followed Topics, whose cooldown is per topic. Nil for Followed
	/// Topics only in 1.2's one cooldown for every topic, kept until what it
	/// held has been delivered.
	public let topicID: String?
	/// The topic's name when an item was last added, for the wording.
	public var topicName: String?
	/// When the current cooldown ends; nil when there is none.
	public var endDate: Date?
	/// Items waiting for the end of the cooldown.
	public var held: [StoryNotificationItem]
	/// The ID the combined notification of the held items will have. It
	/// stays the same while items are added, so its pending system
	/// notification is replaced, not added to.
	public var pendingID: String?

	public init(kind: StoryNotificationKind, storyID: String? = nil, topicID: String? = nil, topicName: String? = nil, endDate: Date? = nil, held: [StoryNotificationItem] = [], pendingID: String? = nil) {
		self.kind = kind
		self.storyID = storyID
		self.topicID = topicID
		self.topicName = topicName
		self.endDate = endDate
		self.held = held
		self.pendingID = pendingID
	}

	/// The combined notification waiting for the cooldown's end, dated then.
	public var pendingDraft: StoryNotificationDraft? {
		guard let endDate, let pendingID, !held.isEmpty else {
			return nil
		}
		return StoryNotificationDraft(id: pendingID, kind: kind, date: endDate, items: held, topic: topic)
	}

	/// The topic, for a followed topic's cooldown.
	public var topic: StoryNotificationTopic? {
		guard let topicID else {
			return nil
		}
		return StoryNotificationTopic(id: topicID, name: topicName ?? "")
	}

	/// 1.2's one Followed Topics cooldown for every topic: what it holds is
	/// delivered once, and then it ends.
	public var isSharedTopicCooldown: Bool {
		kind == .followedTopics && topicID == nil
	}

	/// True when nothing is held and the cooldown is over at `now`.
	public func isFinished(at now: Date) -> Bool {
		guard held.isEmpty else {
			return false
		}
		guard let endDate else {
			return true
		}
		return endDate <= now
	}

	/// Once the cooldown has ended by `now`: what it held, as one
	/// notification dated the cooldown's end (the system delivered it then),
	/// which starts the next cooldown of `interval`. Nil when nothing was
	/// held, or the cooldown has not ended.
	public mutating func advance(to now: Date, interval: TimeInterval) -> StoryNotificationDraft? {
		guard let endDate, endDate <= now else {
			return nil
		}
		guard let draft = pendingDraft else {
			held = []
			pendingID = nil
			self.endDate = nil
			return nil
		}
		held = []
		pendingID = nil
		let nextEndDate = endDate.addingTimeInterval(interval)
		self.endDate = nextEndDate > now ? nextEndDate : nil
		return draft
	}

	/// Items qualifying at `now`. Outside a cooldown they are sent at once,
	/// as one notification, and start a cooldown of `interval`; during one
	/// they are held. Call `advance(to:interval:)` first.
	public mutating func add(_ items: [StoryNotificationItem], now: Date, interval: TimeInterval, makeID: () -> String) -> StoryNotificationDraft? {
		guard !items.isEmpty else {
			return nil
		}
		if let endDate, now < endDate {
			hold(items)
			if pendingID == nil {
				pendingID = makeID()
			}
			return nil
		}
		endDate = now.addingTimeInterval(interval)
		return StoryNotificationDraft(id: makeID(), kind: kind, date: now, items: Self.mergedByStory(items), topic: topic)
	}

	/// Drops held items whose story is in `storyIDs`.
	public mutating func dropHeld(storyIDs: Set<String>) {
		held.removeAll { storyIDs.contains($0.storyID) }
		if held.isEmpty {
			pendingID = nil
		}
	}

	/// Holds `items`; an item of a story already held is folded into it.
	mutating func hold(_ items: [StoryNotificationItem]) {
		for item in items {
			if let index = held.firstIndex(where: { $0.storyID == item.storyID }) {
				held[index] = held[index].merged(with: item)
			} else {
				held.append(item)
			}
		}
	}

	static func mergedByStory(_ items: [StoryNotificationItem]) -> [StoryNotificationItem] {
		var state = StoryNotificationCooldownState(kind: .bigStory)
		state.hold(items)
		return state.held
	}
}
