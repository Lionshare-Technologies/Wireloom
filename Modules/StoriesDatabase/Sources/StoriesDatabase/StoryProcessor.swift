//
//  StoryProcessor.swift
//  StoriesDatabase
//

import Foundation
import StoryKit

/// Owns StoryKit's `StoryClusterer` and keeps the stories database in step
/// with it. An actor, so clustering runs off the main actor and the
/// clusterer, a value type with no locking, has exactly one owner.
///
/// Stories live in two tiers:
///
/// - Active: stories whose newest article is inside the clustering window.
///   They are in the clusterer and can still gain articles.
/// - Archived: older stories, kept for `retention` so the app can still show
///   which story an article belonged to. They are only in the database and
///   in memory here; they no longer grow, and their features are dropped.
///
/// Retained stories (the reader's saved stories) are never deleted for age:
/// they stay archived, with their members and summaries, however old.
///
/// Every call returns a `StoriesSnapshot` of both tiers.
public actor StoryProcessor {

	public static let defaultRetention: TimeInterval = 30 * 24 * 60 * 60

	public nonisolated let database: StoriesDatabase
	public nonisolated let configuration: ClusteringConfiguration
	/// How long a story is kept after its newest article. At least the clustering window.
	public nonisolated let retention: TimeInterval

	private let embedder: any TextEmbedder
	private let entityExtractor: any EntityExtractor
	private var clusterer: StoryClusterer
	private var archivedStoriesByID = [String: Story]()
	private var archivedStoryIDsByArticle = [ArticleKey: String]()
	private var restoreTask: Task<Void, Never>?
	private var retainedStoryIDs: Set<String>

	/// `retainedStoryIDs` are never deleted for age; pass them here so the
	/// first restore keeps them, and change them with `setRetainedStoryIDs(_:)`.
	public init(database: StoriesDatabase, configuration: ClusteringConfiguration = .standard, embedder: any TextEmbedder = TFIDFEmbedder(), entityExtractor: any EntityExtractor = HeuristicEntityExtractor(), retention: TimeInterval = StoryProcessor.defaultRetention, retainedStoryIDs: Set<String> = []) {
		self.database = database
		self.retainedStoryIDs = retainedStoryIDs
		self.configuration = configuration
		self.retention = max(retention, configuration.window)
		self.embedder = embedder
		self.entityExtractor = entityExtractor
		self.clusterer = StoryClusterer(configuration: configuration, embedder: embedder, entityExtractor: entityExtractor)
	}

	// MARK: - API

	/// The stories kept whatever their age. A story no longer retained is
	/// deleted by the next `prune` once it is past `retention`.
	public func setRetainedStoryIDs(_ storyIDs: Set<String>) {
		retainedStoryIDs = storyIDs
	}

	/// Loads stored stories, deleting those past `retention`. Every other call
	/// does this first if it has not been done, so calling it is optional.
	@discardableResult
	public func start(now: Date = Date()) async -> StoriesSnapshot {
		await ensureStarted(now: now)
		return snapshot()
	}

	/// Clusters new articles. Articles already in a story are ignored, as are
	/// articles older than the clustering window (they could only found
	/// stories that are already closed).
	@discardableResult
	public func add(_ members: [StoryMember], now: Date = Date()) async -> StoriesSnapshot {
		await ensureStarted(now: now)

		let windowStart = now.addingTimeInterval(-configuration.window)
		let eligibleMembers = members.filter { $0.date >= windowStart && archivedStoryIDsByArticle[$0.id] == nil }
		guard !eligibleMembers.isEmpty else {
			return snapshot()
		}

		let storyChanges = clusterer.add(eligibleMembers)
		let merges = clusterer.mergeConvergedStories()
		var changes = databaseChanges(for: storyChanges, merges: merges)
		for articleKey in storyChanges.storyIDsByArticle.keys {
			if let features = clusterer.features(for: articleKey) {
				changes.features[articleKey] = features
			}
		}

		await database.save(changes)
		return snapshot()
	}

	/// Removes articles from their stories, for example because they were
	/// deleted. A story left with no articles is deleted.
	@discardableResult
	public func removeArticles(_ articleKeys: Set<ArticleKey>, now: Date = Date()) async -> StoriesSnapshot {
		await ensureStarted(now: now)
		guard !articleKeys.isEmpty else {
			return snapshot()
		}

		let storyChanges = clusterer.removeArticles(articleKeys)
		let merges = clusterer.mergeConvergedStories()
		var changes = databaseChanges(for: storyChanges, merges: merges)

		var affectedArchivedStoryIDs = Set<String>()
		for articleKey in articleKeys {
			if let storyID = archivedStoryIDsByArticle[articleKey] {
				affectedArchivedStoryIDs.insert(storyID)
			}
		}
		for storyID in affectedArchivedStoryIDs.sorted() {
			guard let story = archivedStoriesByID[storyID] else {
				continue
			}
			unarchive(story)
			let remainingMembers = story.members.filter { !articleKeys.contains($0.id) }
			if let remainingStory = Story(id: storyID, members: remainingMembers) {
				archive(remainingStory)
				changes.savedStories.append(remainingStory)
			} else {
				changes.removedStoryIDs.insert(storyID)
			}
		}

		changes.removedArticleKeys = articleKeys
		await database.save(changes)
		return snapshot()
	}

	/// Moves stories that can no longer grow out of the clusterer, and deletes
	/// stories older than `retention`. Call it from time to time, such as
	/// after each refresh.
	@discardableResult
	public func prune(now: Date = Date()) async -> StoriesSnapshot {
		await ensureStarted(now: now)

		let windowStart = now.addingTimeInterval(-configuration.window)
		let retentionStart = now.addingTimeInterval(-retention)

		var articleKeysLeavingWindow = Set<ArticleKey>()
		for story in clusterer.removeStories(endingBefore: windowStart) {
			archive(story)
			for member in story.members {
				articleKeysLeavingWindow.insert(member.id)
			}
		}

		let expiredStories = archivedStoriesByID.values.filter { $0.endDate < retentionStart && !retainedStoryIDs.contains($0.id) }
		for story in expiredStories {
			unarchive(story)
		}

		await database.deleteFeatures(articleKeysLeavingWindow)
		if !expiredStories.isEmpty {
			await database.deleteStories(endingBefore: retentionStart, retaining: retainedStoryIDs)
		}
		return snapshot()
	}

	/// Every article in an active or archived story.
	public func trackedArticleKeys() -> Set<ArticleKey> {
		var articleKeys = Set(archivedStoryIDsByArticle.keys)
		for story in clusterer.stories {
			for member in story.members {
				articleKeys.insert(member.id)
			}
		}
		return articleKeys
	}

	public func snapshot() -> StoriesSnapshot {
		StoriesSnapshot(stories: clusterer.stories + Array(archivedStoriesByID.values))
	}
}

// MARK: - Private

private extension StoryProcessor {

	/// Restores once. Later callers wait for the same restore, so no article
	/// can be clustered into an engine that is about to be replaced.
	func ensureStarted(now: Date) async {
		if let restoreTask {
			await restoreTask.value
			return
		}
		let task = Task {
			await self.restore(now: now)
		}
		restoreTask = task
		await task.value
	}

	func restore(now: Date) async {
		let windowStart = now.addingTimeInterval(-configuration.window)
		let retentionStart = now.addingTimeInterval(-retention)

		await database.deleteStories(endingBefore: retentionStart, retaining: retainedStoryIDs)
		var storedStories = await database.fetchStories(endingOnOrAfter: retentionStart)
		let restoredStoryIDs = Set(storedStories.map(\.id))
		let oldRetainedStoryIDs = retainedStoryIDs.subtracting(restoredStoryIDs)
		if !oldRetainedStoryIDs.isEmpty {
			storedStories += await database.fetchStories(withIDs: oldRetainedStoryIDs)
		}

		var activeStories = [Story]()
		for story in storedStories {
			if story.endDate >= windowStart {
				activeStories.append(story)
			} else {
				archive(story)
			}
		}

		let storedFeatures = await database.fetchFeatures(forStoriesEndingOnOrAfter: windowStart)
		clusterer = StoryClusterer(restoring: activeStories, features: storedFeatures, configuration: configuration, embedder: embedder, entityExtractor: entityExtractor)

		// Store features the clusterer had to compute: none were stored, or
		// they came from a different embedder.
		var computedFeatures = [ArticleKey: MemberFeatures]()
		for story in clusterer.stories {
			for member in story.members where storedFeatures[member.id]?.embedderIdentifier != clusterer.featuresIdentifier {
				if let features = clusterer.features(for: member.id) {
					computedFeatures[member.id] = features
				}
			}
		}
		await database.save(StoriesDatabaseChanges(features: computedFeatures))
	}

	func databaseChanges(for storyChanges: StoryChanges, merges: [StoryMerge]) -> StoriesDatabaseChanges {
		var savedStoryIDs = Set(storyChanges.createdStoryIDs)
		savedStoryIDs.formUnion(storyChanges.updatedStoryIDs)
		var removedStoryIDs = Set(storyChanges.removedStoryIDs)

		// Merges are applied in order: a survivor can itself be absorbed later.
		for merge in merges {
			savedStoryIDs.remove(merge.absorbedStoryID)
			removedStoryIDs.insert(merge.absorbedStoryID)
			savedStoryIDs.insert(merge.survivingStoryID)
		}

		var storiesByID = [String: Story]()
		for story in clusterer.stories {
			storiesByID[story.id] = story
		}
		let savedStories = savedStoryIDs.sorted().compactMap { storiesByID[$0] }
		return StoriesDatabaseChanges(savedStories: savedStories, removedStoryIDs: removedStoryIDs)
	}

	func archive(_ story: Story) {
		archivedStoriesByID[story.id] = story
		for member in story.members {
			archivedStoryIDsByArticle[member.id] = story.id
		}
	}

	func unarchive(_ story: Story) {
		archivedStoriesByID[story.id] = nil
		for member in story.members where archivedStoryIDsByArticle[member.id] == story.id {
			archivedStoryIDsByArticle[member.id] = nil
		}
	}
}
