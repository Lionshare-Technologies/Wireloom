//
//  StoryClusterer.swift
//  StoryKit
//

import Foundation

/// What a call to `StoryClusterer.add` or `removeArticles` changed.
public struct StoryChanges: Sendable, Hashable {

	/// Stories founded in this call, in order of creation.
	public internal(set) var createdStoryIDs = [String]()
	/// Existing stories that gained or lost members. Excludes created and removed stories.
	public internal(set) var updatedStoryIDs = [String]()
	/// Stories that lost their last member.
	public internal(set) var removedStoryIDs = [String]()
	/// For `add`: the story each newly added article was placed in.
	public internal(set) var storyIDsByArticle = [ArticleKey: String]()

	public var isEmpty: Bool {
		createdStoryIDs.isEmpty && updatedStoryIDs.isEmpty && removedStoryIDs.isEmpty
	}
}

/// Two stories that the merge pass combined. The absorbed story no longer exists.
public struct StoryMerge: Sendable, Hashable {

	public let survivingStoryID: String
	public let absorbedStoryID: String

	public init(survivingStoryID: String, absorbedStoryID: String) {
		self.survivingStoryID = survivingStoryID
		self.absorbedStoryID = absorbedStoryID
	}
}

/// Groups articles from different feeds into stories, incrementally.
///
/// - Only articles from different feeds, in compatible languages (equal, or
///   either unknown), whose dates are within `configuration.window` of each
///   other are compared.
/// - Before anything is computed, feed furniture is removed from the text
///   (`StoryTextCleaner`), and acronyms and the initials of names are added
///   to the entities (`StoryNames`).
/// - Similarity is `w * cosine + (1 - w) * entityOverlap + b * rarity`,
///   where cosine is over the embedder's comparable vectors of title plus
///   lead text, entity overlap is an IDF-weighted Jaccard index, rarity is
///   that of the rarest shared entity, `w` is `configuration.embeddingWeight`
///   and `b` is `configuration.rareEntityBonus`. A positive score is then
///   scaled down for articles far apart in time and for digest articles.
///   See `Technotes/StoryLinking.md`.
/// - `add` places each new article, oldest first, in the story holding its
///   most similar member if that similarity reaches `joinThreshold` and its
///   average similarity to the story's members reaches
///   `minimumAverageJoinSimilarity`, and otherwise founds a new story.
/// - `mergeConvergedStories` then merges stories whose average similarity
///   reaches `mergeThreshold`. It only considers stories changed since the
///   previous merge pass.
///
/// Results are deterministic for the same sequence of calls. They can differ
/// when the same articles arrive in different batches, because the TF-IDF
/// corpus grows between batches.
///
/// Placing an article and the merge pass only score stories that share a
/// term or an entity with what is being compared, found through an inverted
/// index (`CandidateIndex`), when that cannot change the result. Otherwise,
/// and when `candidateSearch` is `.exhaustive`, they score every story.
///
/// A value type with no locking: own it from one actor or queue.
public struct StoryClusterer: Sendable {

	/// How the engine finds the stories worth scoring. Both give the same stories.
	public enum CandidateSearch: Sendable {
		/// Score only stories that share a term or an entity, where that
		/// cannot change the result.
		case indexed
		/// Score every story. Slower; kept to check the indexed search against.
		case exhaustive
	}

	public let configuration: ClusteringConfiguration
	/// Active stories, in order of creation (restored stories first, oldest first).
	public private(set) var stories = [Story]()
	public var candidateSearch = CandidateSearch.indexed

	private var embedder: any TextEmbedder
	private let entityExtractor: any EntityExtractor
	private var featuresByArticle = [ArticleKey: MemberFeatures]()
	private var entityDocumentFrequency = [String: Int]()
	/// Articles whose title marks them as a digest of several events.
	private var digestArticles = Set<ArticleKey>()
	private var storyIDsToCheckForMerge = Set<String>()

	public init(configuration: ClusteringConfiguration = .standard, embedder: any TextEmbedder = TFIDFEmbedder(), entityExtractor: any EntityExtractor = HeuristicEntityExtractor()) {
		self.configuration = configuration
		self.embedder = embedder
		self.entityExtractor = entityExtractor
	}

	/// Rebuilds the engine from stored stories, for example after relaunch.
	///
	/// `features` are reused for articles whose stored embedder identifier
	/// matches `featuresIdentifier`; everything else is recomputed from the
	/// members' text. An article that appears in more than one story is kept
	/// only in the first. Restored stories are ordered by start date, then ID,
	/// and are not considered by the next merge pass unless they change.
	public init(restoring storedStories: [Story], features: [ArticleKey: MemberFeatures] = [:], configuration: ClusteringConfiguration = .standard, embedder: any TextEmbedder = TFIDFEmbedder(), entityExtractor: any EntityExtractor = HeuristicEntityExtractor()) {
		self.init(configuration: configuration, embedder: embedder, entityExtractor: entityExtractor)

		let orderedStories = storedStories.sorted { lhs, rhs in
			if lhs.startDate != rhs.startDate {
				return lhs.startDate < rhs.startDate
			}
			return lhs.id < rhs.id
		}

		var seenStoryIDs = Set<String>()
		for storedStory in orderedStories {
			guard !seenStoryIDs.contains(storedStory.id) else {
				continue
			}
			let members = storedStory.members.filter { featuresByArticle[$0.id] == nil }
			guard let story = Story(id: storedStory.id, members: members) else {
				continue
			}
			for member in story.members {
				let storedFeatures = features[member.id]
				if let storedFeatures, storedFeatures.embedderIdentifier == featuresIdentifier {
					register(storedFeatures, for: member)
				} else {
					register(computeFeatures(for: member), for: member)
				}
			}
			seenStoryIDs.insert(story.id)
			stories.append(story)
		}
	}

	// MARK: - Clustering

	/// Adds articles and places each in a story. Articles already in a story
	/// are ignored, as are repeated keys within `members`.
	@discardableResult
	public mutating func add(_ members: [StoryMember]) -> StoryChanges {
		var changes = StoryChanges()

		var seenKeys = Set<ArticleKey>()
		var newMembers = [StoryMember]()
		for member in members where featuresByArticle[member.id] == nil && !seenKeys.contains(member.id) {
			seenKeys.insert(member.id)
			newMembers.append(member)
		}
		guard !newMembers.isEmpty else {
			return changes
		}
		newMembers.sort(by: StoryMember.isOrderedBefore)

		// The whole batch enters the corpus first, so every article in it is
		// compared under the same weighting.
		for member in newMembers {
			register(computeFeatures(for: member), for: member)
		}
		let vectors = comparableVectors()
		var candidateIndex: CandidateIndex?
		if candidateSearch == .indexed && configuration.joinThreshold > 0 {
			candidateIndex = CandidateIndex(vectors: vectors, featuresByArticle: featuresByArticle, stories: stories)
		}

		var existingStoryIDs = Set(stories.map(\.id))
		var createdStoryIDs = Set<String>()
		var updatedStoryIDs = Set<String>()
		for member in newMembers {
			let bestIndex: Int?
			if Self.hasNoDenseVector(vectors[member.id]), let candidates = candidateIndex?.storyIndexes(sharingTokensWith: member.id) {
				bestIndex = bestStoryIndex(for: member, amongStoryIndexes: candidates.sorted(), vectors: vectors)
			} else {
				bestIndex = bestStoryIndex(for: member, amongStoryIndexes: stories.indices, vectors: vectors)
			}

			let storyID: String
			if let bestIndex {
				stories[bestIndex].insert(member)
				storyID = stories[bestIndex].id
				candidateIndex?.assign(member.id, toStory: bestIndex)
				if !createdStoryIDs.contains(storyID) && !updatedStoryIDs.contains(storyID) {
					updatedStoryIDs.insert(storyID)
					changes.updatedStoryIDs.append(storyID)
				}
			} else {
				storyID = uniqueStoryID(for: member, existingStoryIDs: existingStoryIDs)
				stories.append(Story(id: storyID, founder: member))
				candidateIndex?.assign(member.id, toStory: stories.count - 1)
				existingStoryIDs.insert(storyID)
				createdStoryIDs.insert(storyID)
				changes.createdStoryIDs.append(storyID)
			}
			changes.storyIDsByArticle[member.id] = storyID
			storyIDsToCheckForMerge.insert(storyID)
		}

		return changes
	}

	/// Merges stories that have converged. Repeatedly merges the most similar
	/// pair (the later-created story into the earlier one) until no pair
	/// reaches `mergeThreshold`.
	@discardableResult
	public mutating func mergeConvergedStories() -> [StoryMerge] {
		var merges = [StoryMerge]()
		guard !storyIDsToCheckForMerge.isEmpty else {
			return merges
		}
		let vectors = comparableVectors()

		if canUseCandidateIndexForMerging(vectors: vectors) {
			let result = indexedMergePass(vectors: vectors)
			stories = result.stories
			storyIDsToCheckForMerge.removeAll()
			return result.merges
		}

		while let pair = bestMergePair(vectors: vectors) {
			let absorbed = stories.remove(at: pair.laterIndex)
			stories[pair.earlierIndex].absorb(absorbed)
			let survivingStoryID = stories[pair.earlierIndex].id
			storyIDsToCheckForMerge.remove(absorbed.id)
			storyIDsToCheckForMerge.insert(survivingStoryID)
			merges.append(StoryMerge(survivingStoryID: survivingStoryID, absorbedStoryID: absorbed.id))
		}

		storyIDsToCheckForMerge.removeAll()
		return merges
	}

	// MARK: - Removing

	/// Removes stories whose newest member is older than `date`, and their
	/// articles, from the engine. Call it with `now - configuration.window`
	/// to keep the working set to stories that can still grow.
	@discardableResult
	public mutating func removeStories(endingBefore date: Date) -> [Story] {
		let removed = stories.filter { $0.endDate < date }
		guard !removed.isEmpty else {
			return removed
		}
		stories.removeAll { $0.endDate < date }
		for story in removed {
			for member in story.members {
				unregisterFeatures(for: member.id)
			}
			storyIDsToCheckForMerge.remove(story.id)
		}
		return removed
	}

	/// Removes articles, for example when they are deleted. A story that
	/// loses its last member is removed; a story that keeps some members
	/// keeps its ID.
	@discardableResult
	public mutating func removeArticles(_ articleKeys: Set<ArticleKey>) -> StoryChanges {
		var changes = StoryChanges()
		let keysToRemove = articleKeys.filter { featuresByArticle[$0] != nil }
		guard !keysToRemove.isEmpty else {
			return changes
		}

		var remainingStories = [Story]()
		for var story in stories {
			guard story.removeMembers(keysToRemove) else {
				remainingStories.append(story)
				continue
			}
			if story.members.isEmpty {
				changes.removedStoryIDs.append(story.id)
				storyIDsToCheckForMerge.remove(story.id)
			} else {
				changes.updatedStoryIDs.append(story.id)
				storyIDsToCheckForMerge.insert(story.id)
				remainingStories.append(story)
			}
		}
		stories = remainingStories

		for key in keysToRemove.sorted() {
			unregisterFeatures(for: key)
		}
		return changes
	}

	// MARK: - Lookup

	/// Version of how StoryKit prepares text before the embedder and the
	/// entity extractor see it. Part of `featuresIdentifier`, so stored
	/// features are recomputed when it changes.
	public static let featuresVersion = "linking-2"

	/// Identifies how features are computed: the embedder and StoryKit's own
	/// text preparation. Stored features are reused only when it matches.
	public var featuresIdentifier: String {
		"\(embedder.identifier)/\(Self.featuresVersion)"
	}

	public func story(containing articleKey: ArticleKey) -> Story? {
		stories.first { $0.contains(articleKey) }
	}

	/// The features computed for an article, for storage alongside it.
	public func features(for articleKey: ArticleKey) -> MemberFeatures? {
		featuresByArticle[articleKey]
	}

	/// The similarity the engine uses for two articles it holds, or nil when
	/// either is unknown or the pair is not comparable (same feed, languages
	/// differ, or outside the window).
	public func similarity(between lhs: ArticleKey, and rhs: ArticleKey) -> Double? {
		guard let lhsMember = member(for: lhs), let rhsMember = member(for: rhs), areComparable(lhsMember, rhsMember) else {
			return nil
		}
		var vectors = [ArticleKey: TextVector]()
		for key in [lhs, rhs] {
			if let vector = featuresByArticle[key]?.vector {
				vectors[key] = embedder.comparableVector(for: vector)
			}
		}
		return similarity(lhsMember, rhsMember, vectors: vectors)
	}
}

// MARK: - Diagnostics

extension StoryClusterer {

	/// The raw parts of a pair's similarity, for tests that study the engine.
	func pairSignals(between lhs: ArticleKey, and rhs: ArticleKey) -> [String: Double]? {
		guard let lhsMember = member(for: lhs), let rhsMember = member(for: rhs), areComparable(lhsMember, rhsMember) else {
			return nil
		}
		guard let lhsFeatures = featuresByArticle[lhs], let rhsFeatures = featuresByArticle[rhs] else {
			return nil
		}
		var cosine = 0.0
		if let lhsVector = lhsFeatures.vector, let rhsVector = rhsFeatures.vector {
			cosine = embedder.comparableVector(for: lhsVector).cosineSimilarity(to: embedder.comparableVector(for: rhsVector))
		}
		let shared = Set(lhsFeatures.entities).intersection(rhsFeatures.entities)
		let sharedWeight = shared.reduce(0.0) { $0 + entityWeight($1) }
		let lhsWeight = lhsFeatures.entities.reduce(0.0) { $0 + entityWeight($1) }
		let rhsWeight = rhsFeatures.entities.reduce(0.0) { $0 + entityWeight($1) }
		let maxShared = shared.map { entityWeight($0) }.max() ?? 0
		return [
			"cosine": cosine,
			"jaccard": weightedEntityOverlap(lhsFeatures.entities, rhsFeatures.entities).jaccard,
			"sharedWeight": sharedWeight,
			"overlapMin": min(lhsWeight, rhsWeight) > 0 ? sharedWeight / min(lhsWeight, rhsWeight) : 0,
			"maxShared": maxShared,
			"sharedCount": Double(shared.count),
			"lhsEntities": Double(lhsFeatures.entities.count),
			"rhsEntities": Double(rhsFeatures.entities.count),
			"gapHours": abs(lhsMember.date.timeIntervalSince(rhsMember.date)) / 3600,
			"documents": Double(featuresByArticle.count)
		]
	}
}

// MARK: - Private

private extension StoryClusterer {

	struct MergePair: Hashable, Comparable {
		let earlierIndex: Int
		let laterIndex: Int

		/// The pair of two different story indexes, in order.
		static func between(_ lhs: Int, _ rhs: Int) -> MergePair {
			MergePair(earlierIndex: Swift.min(lhs, rhs), laterIndex: Swift.max(lhs, rhs))
		}

		func involves(_ storyIndex: Int) -> Bool {
			earlierIndex == storyIndex || laterIndex == storyIndex
		}

		/// Story order: by earlier index, then by later index.
		static func < (lhs: MergePair, rhs: MergePair) -> Bool {
			if lhs.earlierIndex != rhs.earlierIndex {
				return lhs.earlierIndex < rhs.earlierIndex
			}
			return lhs.laterIndex < rhs.laterIndex
		}
	}

	struct MergePassResult {
		let stories: [Story]
		let merges: [StoryMerge]
	}

	static func hasNoDenseVector(_ vector: TextVector?) -> Bool {
		guard let vector else {
			return true
		}
		if case .dense = vector {
			return false
		}
		return true
	}

	func computeFeatures(for member: StoryMember) -> MemberFeatures {
		let title = StoryTextCleaner.cleanedTitle(member.title)
		let leadText = StoryTextCleaner.cleanedLeadText(member.leadText)
		let vector = embedder.vector(title: title, leadText: leadText, language: member.language)
		var entities = entityExtractor.entities(title: title, leadText: leadText, language: member.language)
		entities.formUnion(StoryNames.acronymsAndInitials(in: title))
		entities.formUnion(StoryNames.acronymsAndInitials(in: leadText))
		return MemberFeatures(embedderIdentifier: featuresIdentifier, vector: vector, entities: Array(entities))
	}

	mutating func register(_ features: MemberFeatures, for member: StoryMember) {
		featuresByArticle[member.id] = features
		if StoryTextCleaner.isDigestTitle(member.title) {
			digestArticles.insert(member.id)
		}
		if let vector = features.vector {
			embedder.addToCorpus(vector)
		}
		for entity in features.entities {
			entityDocumentFrequency[entity, default: 0] += 1
		}
	}

	mutating func unregisterFeatures(for articleKey: ArticleKey) {
		guard let features = featuresByArticle.removeValue(forKey: articleKey) else {
			return
		}
		digestArticles.remove(articleKey)
		if let vector = features.vector {
			embedder.removeFromCorpus(vector)
		}
		for entity in features.entities {
			let frequency = (entityDocumentFrequency[entity] ?? 0) - 1
			entityDocumentFrequency[entity] = frequency > 0 ? frequency : nil
		}
	}

	/// Comparable vectors for every article in the engine, under the current corpus.
	func comparableVectors() -> [ArticleKey: TextVector] {
		var vectors = [ArticleKey: TextVector]()
		vectors.reserveCapacity(featuresByArticle.count)
		for (key, features) in featuresByArticle {
			if let vector = features.vector {
				vectors[key] = embedder.comparableVector(for: vector)
			}
		}
		return vectors
	}

	func member(for articleKey: ArticleKey) -> StoryMember? {
		story(containing: articleKey)?.members.first { $0.id == articleKey }
	}

	func areComparable(_ lhs: StoryMember, _ rhs: StoryMember) -> Bool {
		guard lhs.feedID != rhs.feedID else {
			return false
		}
		guard abs(lhs.date.timeIntervalSince(rhs.date)) <= configuration.window else {
			return false
		}
		if let lhsLanguage = lhs.language, let rhsLanguage = rhs.language, lhsLanguage != rhsLanguage {
			return false
		}
		return true
	}

	/// `w * cosine + (1 - w) * entityOverlap + rareEntityBonus * rarity`,
	/// scaled by the time factor and, when either article is a digest, by
	/// `digestFactor`. When neither vector is dense, exactly 0 for two
	/// articles that share no term and no entity (see `CandidateIndex`).
	func similarity(_ lhs: StoryMember, _ rhs: StoryMember, vectors: [ArticleKey: TextVector]) -> Double {
		var cosine = 0.0
		if let lhsVector = vectors[lhs.id], let rhsVector = vectors[rhs.id] {
			cosine = lhsVector.cosineSimilarity(to: rhsVector)
		}
		let lhsFeatures = featuresByArticle[lhs.id]
		let rhsFeatures = featuresByArticle[rhs.id]
		let overlap = weightedEntityOverlap(lhsFeatures?.entities ?? [], rhsFeatures?.entities ?? [])
		let weight = configuration.clampedEmbeddingWeight
		var score = weight * cosine + (1 - weight) * overlap.jaccard + configuration.rareEntityBonus * overlap.rarestSharedRarity
		// The factors below only ever lower a positive score. A score of 0
		// or less (dense vectors can have a negative cosine) stays as it is.
		guard score > 0 else {
			return score
		}
		score *= configuration.timeFactor(for: lhs.date.timeIntervalSince(rhs.date))
		if digestArticles.contains(lhs.id) || digestArticles.contains(rhs.id) {
			score *= configuration.digestFactor
		}
		return score
	}

	struct EntityOverlap {
		/// IDF-weighted Jaccard index.
		var jaccard = 0.0
		/// The IDF of the rarest shared entity over the highest IDF possible
		/// in the current corpus: 1 for a name no other article has.
		var rarestSharedRarity = 0.0
	}

	/// IDF-weighted Jaccard index of two sorted entity lists, so that rare
	/// shared names count for more than common ones, and the rarity of the
	/// rarest shared name.
	func weightedEntityOverlap(_ lhs: [String], _ rhs: [String]) -> EntityOverlap {
		guard !lhs.isEmpty, !rhs.isEmpty else {
			return EntityOverlap()
		}
		var intersection = 0.0
		var union = 0.0
		var rarestShared = 0.0
		var lhsIndex = 0
		var rhsIndex = 0
		while lhsIndex < lhs.count || rhsIndex < rhs.count {
			if lhsIndex < lhs.count && rhsIndex < rhs.count && lhs[lhsIndex] == rhs[rhsIndex] {
				let weight = entityWeight(lhs[lhsIndex])
				intersection += weight
				union += weight
				rarestShared = max(rarestShared, weight)
				lhsIndex += 1
				rhsIndex += 1
			} else if rhsIndex >= rhs.count || (lhsIndex < lhs.count && lhs[lhsIndex] < rhs[rhsIndex]) {
				union += entityWeight(lhs[lhsIndex])
				lhsIndex += 1
			} else {
				union += entityWeight(rhs[rhsIndex])
				rhsIndex += 1
			}
		}
		guard union > 0 else {
			return EntityOverlap()
		}
		let highestWeight = log(1 + Double(featuresByArticle.count)) + 1
		return EntityOverlap(jaccard: intersection / union, rarestSharedRarity: rarestShared / highestWeight)
	}

	func entityWeight(_ entity: String) -> Double {
		let documents = Double(featuresByArticle.count)
		let documentsWithEntity = Double(entityDocumentFrequency[entity] ?? 0)
		return log((1 + documents) / (1 + documentsWithEntity)) + 1
	}

	/// The index of the story holding the member most similar to `member`,
	/// if that similarity reaches the join threshold. Ties go to the earlier
	/// story. `storyIndexes` must be ascending: every story, or a shortlist
	/// from `CandidateIndex`.
	func bestStoryIndex(for member: StoryMember, amongStoryIndexes storyIndexes: some Sequence<Int>, vectors: [ArticleKey: TextVector]) -> Int? {
		var bestIndex: Int?
		var bestScore = -Double.infinity
		for index in storyIndexes {
			let story = stories[index]
			var storyScore: Double?
			var total = 0.0
			var count = 0
			for other in story.members where areComparable(member, other) {
				let score = similarity(member, other, vectors: vectors)
				storyScore = max(storyScore ?? score, score)
				total += score
				count += 1
			}
			guard let storyScore, storyScore >= configuration.joinThreshold else {
				continue
			}
			// Only stories that also qualify on average compete, so a
			// story the article matches through one member cannot win.
			guard total / Double(count) >= configuration.minimumAverageJoinSimilarity else {
				continue
			}
			if storyScore > bestScore {
				bestIndex = index
				bestScore = storyScore
			}
		}
		return bestIndex
	}

	/// Average similarity over comparable member pairs, or nil when no pair is comparable.
	func averageSimilarity(_ lhs: Story, _ rhs: Story, vectors: [ArticleKey: TextVector]) -> Double? {
		var total = 0.0
		var count = 0
		for lhsMember in lhs.members {
			for rhsMember in rhs.members where areComparable(lhsMember, rhsMember) {
				total += similarity(lhsMember, rhsMember, vectors: vectors)
				count += 1
			}
		}
		guard count > 0 else {
			return nil
		}
		return total / Double(count)
	}

	/// The most similar pair of stories at least one of which changed since
	/// the last merge pass, if it reaches the merge threshold. Ties go to the
	/// pair that comes first in story order.
	func bestMergePair(vectors: [ArticleKey: TextVector]) -> MergePair? {
		var bestPair: MergePair?
		var bestScore = -Double.infinity
		for earlierIndex in stories.indices {
			let earlier = stories[earlierIndex]
			let earlierNeedsCheck = storyIDsToCheckForMerge.contains(earlier.id)
			for laterIndex in (earlierIndex + 1)..<stories.count {
				let later = stories[laterIndex]
				guard earlierNeedsCheck || storyIDsToCheckForMerge.contains(later.id) else {
					continue
				}
				guard let score = averageSimilarity(earlier, later, vectors: vectors), score > bestScore else {
					continue
				}
				bestPair = MergePair(earlierIndex: earlierIndex, laterIndex: laterIndex)
				bestScore = score
			}
		}
		guard let bestPair, bestScore >= configuration.mergeThreshold else {
			return nil
		}
		return bestPair
	}

	/// The indexed merge pass may be used when it gives the same merges as
	/// the exhaustive one: see `CandidateIndex`.
	func canUseCandidateIndexForMerging(vectors: [ArticleKey: TextVector]) -> Bool {
		guard candidateSearch == .indexed, configuration.mergeThreshold > 0 else {
			return false
		}
		return vectors.values.allSatisfy { Self.hasNoDenseVector($0) }
	}

	/// The merge pass, scoring only pairs of stories that share a term or an
	/// entity, and keeping only scores that reach the merge threshold. Gives
	/// the same merges, in the same order, as the loop over `bestMergePair`:
	///
	/// - A pair's score depends only on its two stories, because vectors and
	///   entity weights do not change during the pass. So after a merge only
	///   pairs with the surviving story need scoring again.
	/// - A story's position is its index at the start of the pass. Merging
	///   only removes stories, so ordering pairs by position is the same as
	///   ordering them by current index, which is how ties are broken.
	/// - Like the loop, it considers pairs with at least one story that
	///   changed since the last pass, and every pair with a surviving story.
	func indexedMergePass(vectors: [ArticleKey: TextVector]) -> MergePassResult {
		var storiesByPosition: [Story?] = stories
		var candidateIndex = CandidateIndex(vectors: vectors, featuresByArticle: featuresByArticle, stories: stories)

		var scoresByPair = [MergePair: Double]()
		for (position, story) in stories.enumerated() where storyIDsToCheckForMerge.contains(story.id) {
			for neighbor in candidateIndex.storyIndexes(sharingTokensWith: story, excluding: position) {
				// A pair of two changed stories is scored once, from the earlier one.
				if neighbor < position && storyIDsToCheckForMerge.contains(stories[neighbor].id) {
					continue
				}
				let pair = MergePair.between(position, neighbor)
				if let score = qualifyingMergeScore(of: pair, storiesByPosition: storiesByPosition, vectors: vectors) {
					scoresByPair[pair] = score
				}
			}
		}

		var merges = [StoryMerge]()
		while let pair = Self.bestPair(in: scoresByPair) {
			guard let earlier = storiesByPosition[pair.earlierIndex], let later = storiesByPosition[pair.laterIndex] else {
				break
			}
			var survivor = earlier
			survivor.absorb(later)
			storiesByPosition[pair.earlierIndex] = survivor
			storiesByPosition[pair.laterIndex] = nil
			merges.append(StoryMerge(survivingStoryID: survivor.id, absorbedStoryID: later.id))

			scoresByPair = scoresByPair.filter { !$0.key.involves(pair.earlierIndex) && !$0.key.involves(pair.laterIndex) }
			for member in later.members {
				candidateIndex.assign(member.id, toStory: pair.earlierIndex)
			}
			for neighbor in candidateIndex.storyIndexes(sharingTokensWith: survivor, excluding: pair.earlierIndex) {
				let neighborPair = MergePair.between(pair.earlierIndex, neighbor)
				if let score = qualifyingMergeScore(of: neighborPair, storiesByPosition: storiesByPosition, vectors: vectors) {
					scoresByPair[neighborPair] = score
				}
			}
		}

		return MergePassResult(stories: storiesByPosition.compactMap { $0 }, merges: merges)
	}

	/// The pair's average similarity, when both stories still exist and it
	/// reaches the merge threshold. The earlier story is the left-hand side,
	/// as in `bestMergePair`, so sums are taken in the same order.
	func qualifyingMergeScore(of pair: MergePair, storiesByPosition: [Story?], vectors: [ArticleKey: TextVector]) -> Double? {
		guard let earlier = storiesByPosition[pair.earlierIndex], let later = storiesByPosition[pair.laterIndex] else {
			return nil
		}
		guard let score = averageSimilarity(earlier, later, vectors: vectors), score >= configuration.mergeThreshold else {
			return nil
		}
		return score
	}

	/// The highest-scoring pair; ties go to the pair that comes first in story order.
	static func bestPair(in scoresByPair: [MergePair: Double]) -> MergePair? {
		var bestPair: MergePair?
		var bestScore = -Double.infinity
		for (pair, score) in scoresByPair {
			if let currentBestPair = bestPair, score < bestScore || (score == bestScore && currentBestPair < pair) {
				continue
			}
			bestPair = pair
			bestScore = score
		}
		return bestPair
	}

	/// Story IDs are derived from the founding article, so they are stable and
	/// deterministic. A suffix keeps them unique if a founder is removed and
	/// added again while its story still exists. `existingStoryIDs` must be
	/// the IDs of `stories`.
	func uniqueStoryID(for founder: StoryMember, existingStoryIDs: Set<String>) -> String {
		let base = "\(founder.accountID)|\(founder.articleID)"
		guard existingStoryIDs.contains(base) else {
			return base
		}
		var suffix = 2
		while existingStoryIDs.contains("\(base)|\(suffix)") {
			suffix += 1
		}
		return "\(base)|\(suffix)"
	}
}
