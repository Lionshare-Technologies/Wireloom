//
//  StoryNotificationKind.swift
//  StoryKit
//
//  The kinds of story notification, their cooldowns, and the record of a
//  notification that was sent. See Technotes/Notifications.md.
//

import Foundation

public enum StoryNotificationKind: String, Codable, CaseIterable, Sendable {
	/// A saved story with Notify Me of Updates on gains a source.
	case savedStoryUpdate
	/// A story in a followed topic that notifies (`TopicNotificationLevel`):
	/// it reaches 3 of the reader's sources, or meets the Big Stories rule.
	/// The cooldown is per topic.
	case followedTopics
	/// A story's coverage gap first reaches Strong.
	case coverageGap
	/// A story covered by at least half of the reader's recently active feeds, and by at least 5.
	case bigStory
	/// The Morning Digest.
	case digest

	/// The kinds that claim a story, in the order a story is offered to
	/// them. A story notifies under the first of these it newly qualifies
	/// for, and then never again under another. Saved-story updates are not
	/// among them: they repeat.
	public static let claimingKinds: [StoryNotificationKind] = [.followedTopics, .coverageGap, .bigStory]

	/// The digest has no cooldown.
	public var hasCooldown: Bool {
		self != .digest
	}

	/// The Morning Digest is off by default; every other kind is on.
	public var isEnabledByDefault: Bool {
		self != .digest
	}

	/// The cooldown a kind has until the reader chooses another.
	public var defaultCooldown: StoryNotificationCooldown {
		switch self {
		case .savedStoryUpdate:
			.oneHour
		case .followedTopics:
			.twoHours
		case .bigStory:
			.threeHours
		case .coverageGap:
			.sixHours
		case .digest:
			.oncePerDay
		}
	}
}

/// How a followed topic notifies, set per topic on each device. Following a
/// topic and notifying about it are separate: every topic starts at `none`.
public enum TopicNotificationLevel: String, Codable, CaseIterable, Sendable {
	/// The topic is only in the Followed Topics filter.
	case none
	/// A story with the topic that meets the Big Stories rule.
	case bigStories
	/// A story with the topic that reaches 3 of the reader's sources.
	case allStories
}

/// How long after a notification of a kind (of a story, for saved stories)
/// more of the kind are held, to arrive together at its end. In order of
/// length; the raw values are stored in settings.
public enum StoryNotificationCooldown: Int, Codable, CaseIterable, Sendable {
	case thirtyMinutes
	case oneHour
	case twoHours
	case threeHours
	case fourHours
	case sixHours
	case oncePerDay

	public var timeInterval: TimeInterval {
		switch self {
		case .thirtyMinutes:
			30 * 60
		case .oneHour:
			60 * 60
		case .twoHours:
			2 * 60 * 60
		case .threeHours:
			3 * 60 * 60
		case .fourHours:
			4 * 60 * 60
		case .sixHours:
			6 * 60 * 60
		case .oncePerDay:
			24 * 60 * 60
		}
	}
}

/// A notification that was sent, as the Notifications list shows it.
public struct StoryNotificationRecord: Identifiable, Codable, Sendable, Hashable {
	public let id: String
	public let kind: StoryNotificationKind
	/// When it was delivered.
	public let date: Date
	/// The "why" line.
	public let title: String
	public let headline: String
	/// The context line.
	public let detail: String?
	/// One, or several for a combined notification or the digest.
	public let storyIDs: [String]
	/// Seen once the list has shown it: the badge and the bell's dot count what is unseen.
	public var isSeen: Bool
	/// Read once the reader has opened its story, or marked it read.
	public var isRead: Bool
	/// The topic a followed-topic notification is for; nil otherwise, and for records kept from 1.2.
	public let topicID: String?
	/// The identifier of the system notification it was delivered as; nil for records kept from 1.2.
	public let requestIdentifier: String?

	public init(id: String, kind: StoryNotificationKind, date: Date, title: String, headline: String, detail: String?, storyIDs: [String], isSeen: Bool = false, isRead: Bool = false, topicID: String? = nil, requestIdentifier: String? = nil) {
		self.id = id
		self.kind = kind
		self.date = date
		self.title = title
		self.headline = headline
		self.detail = detail
		self.storyIDs = storyIDs
		self.isSeen = isSeen
		self.isRead = isRead
		self.topicID = topicID
		self.requestIdentifier = requestIdentifier
	}

	/// Records kept by 1.2 have no read state: one already seen is read, else unread.
	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		id = try container.decode(String.self, forKey: .id)
		kind = try container.decode(StoryNotificationKind.self, forKey: .kind)
		date = try container.decode(Date.self, forKey: .date)
		title = try container.decode(String.self, forKey: .title)
		headline = try container.decode(String.self, forKey: .headline)
		detail = try container.decodeIfPresent(String.self, forKey: .detail)
		storyIDs = try container.decode([String].self, forKey: .storyIDs)
		isSeen = try container.decodeIfPresent(Bool.self, forKey: .isSeen) ?? false
		isRead = try container.decodeIfPresent(Bool.self, forKey: .isRead) ?? isSeen
		topicID = try container.decodeIfPresent(String.self, forKey: .topicID)
		requestIdentifier = try container.decodeIfPresent(String.self, forKey: .requestIdentifier)
	}

	/// True for a notification of one story.
	public var isSingleStory: Bool {
		storyIDs.count == 1
	}
}

public enum StoryNotificationRecords {

	/// Records are kept this long.
	public static let retention: TimeInterval = 30 * 24 * 60 * 60

	/// `records` without those older than the retention period, newest first.
	public static func pruned(_ records: [StoryNotificationRecord], now: Date) -> [StoryNotificationRecord] {
		let cutoff = now.addingTimeInterval(-retention)
		return sorted(records.filter { $0.date >= cutoff })
	}

	/// `records` with `newRecords` added (a record already there by ID is
	/// kept as it is), pruned, newest first.
	public static func adding(_ newRecords: [StoryNotificationRecord], to records: [StoryNotificationRecord], now: Date) -> [StoryNotificationRecord] {
		let existingIDs = Set(records.map(\.id))
		var combined = records
		for record in newRecords where !existingIDs.contains(record.id) {
			combined.append(record)
		}
		return pruned(combined, now: now)
	}

	/// The unread records that become read now that the reader has opened
	/// `openedStoryIDs`: a record of one of those stories; a record of several
	/// stories once each of them is opened or gone. `isOpened` answers for a
	/// story, nil when the story is gone.
	public static func recordIDsRead(byOpening openedStoryIDs: Set<String>, in records: [StoryNotificationRecord], isOpened: (String) -> Bool?) -> [String] {
		guard !openedStoryIDs.isEmpty else {
			return []
		}
		return records.filter { record in
			guard !record.isRead, record.storyIDs.contains(where: { openedStoryIDs.contains($0) }) else {
				return false
			}
			if record.isSingleStory {
				return true
			}
			return record.storyIDs.allSatisfy { openedStoryIDs.contains($0) || isOpened($0) != false }
		}.map(\.id)
	}

	/// Newest first; records with the same date by ID, so the order is stable.
	public static func sorted(_ records: [StoryNotificationRecord]) -> [StoryNotificationRecord] {
		records.sorted { lhs, rhs in
			if lhs.date != rhs.date {
				return lhs.date > rhs.date
			}
			return lhs.id < rhs.id
		}
	}
}
