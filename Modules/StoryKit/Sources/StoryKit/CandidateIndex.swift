//
//  CandidateIndex.swift
//  StoryKit
//

import Foundation

/// An inverted index from terms and entities to the articles that have them,
/// used by `StoryClusterer` to shortlist the stories worth scoring.
///
/// Why skipping the other stories changes nothing: similarity is
/// `w * cosine + (1 - w) * entityOverlap + b * rarity`, and a positive score
/// is then multiplied by factors for time and digests, which keep 0 at 0.
///
/// - The cosine of a sparse vector with any other vector is exactly 0 unless
///   the other is also sparse and the two share a term (`dotProduct` only
///   sums shared terms, and a sparse and a dense vector have product 0).
///   With no vector the cosine is 0.
/// - The entity overlap, and the rarity of the rarest shared entity, are
///   exactly 0 unless the two share an entity.
///
/// So, when the article being placed has no dense vector, every member of a
/// story that shares no term and no entity with it scores exactly 0, and so
/// does the story. A story only qualifies when its best score reaches the
/// join threshold (and its average the minimum average, which only removes
/// stories). With a join threshold above 0 such a story can never be
/// chosen, and the best of the remaining stories, taken in the same order,
/// is the best overall. The same holds for a pair of stories in the merge
/// pass when no article in the engine has a dense vector: the pair's average
/// is 0, below a merge threshold above 0. `StoryClusterer` falls back to
/// scoring everything whenever these conditions do not hold.
///
/// Terms come from comparable vectors, so they are exactly the terms the
/// cosine is computed over.
struct CandidateIndex {

	private var ordinalsByArticle = [ArticleKey: Int]()
	/// The tokens (terms and entities, as integers) of each article.
	private var tokensByOrdinal = [[Int]]()
	/// The articles that have each token.
	private var ordinalsByToken = [[Int]]()
	/// The story each article is in, as an index the caller chooses, or nil
	/// for an article not yet placed.
	private var storyIndexByOrdinal = [Int?]()

	/// Indexes every article in `featuresByArticle`, and records each member
	/// of `stories` as being in the story at its index in `stories`.
	init(vectors: [ArticleKey: TextVector], featuresByArticle: [ArticleKey: MemberFeatures], stories: [Story]) {
		var tokenIDsByTerm = [String: Int]()
		var tokenIDsByEntity = [String: Int]()
		tokensByOrdinal.reserveCapacity(featuresByArticle.count)

		for (articleKey, features) in featuresByArticle {
			let ordinal = tokensByOrdinal.count
			ordinalsByArticle[articleKey] = ordinal

			var tokens = [Int]()
			if let vector = vectors[articleKey], case .sparse(let sparseVector) = vector {
				for term in sparseVector.terms {
					tokens.append(tokenID(for: term, in: &tokenIDsByTerm))
				}
			}
			for entity in features.entities {
				tokens.append(tokenID(for: entity, in: &tokenIDsByEntity))
			}
			for token in tokens {
				ordinalsByToken[token].append(ordinal)
			}
			tokensByOrdinal.append(tokens)
		}

		storyIndexByOrdinal = Array(repeating: nil, count: tokensByOrdinal.count)
		for (storyIndex, story) in stories.enumerated() {
			for member in story.members {
				assign(member.id, toStory: storyIndex)
			}
		}
	}

	/// Records that an article is now in the story at `storyIndex`.
	mutating func assign(_ articleKey: ArticleKey, toStory storyIndex: Int) {
		guard let ordinal = ordinalsByArticle[articleKey] else {
			return
		}
		storyIndexByOrdinal[ordinal] = storyIndex
	}

	/// The stories holding an article that shares a term or an entity with
	/// `articleKey`. Includes the article's own story, if it has one.
	func storyIndexes(sharingTokensWith articleKey: ArticleKey) -> Set<Int> {
		var storyIndexes = Set<Int>()
		collectStoryIndexes(sharingTokensWith: articleKey, into: &storyIndexes)
		return storyIndexes
	}

	/// The stories, other than `excludedStoryIndex`, holding an article that
	/// shares a term or an entity with any member of `story`.
	func storyIndexes(sharingTokensWith story: Story, excluding excludedStoryIndex: Int) -> Set<Int> {
		var storyIndexes = Set<Int>()
		for member in story.members {
			collectStoryIndexes(sharingTokensWith: member.id, into: &storyIndexes)
		}
		storyIndexes.remove(excludedStoryIndex)
		return storyIndexes
	}
}

private extension CandidateIndex {

	mutating func tokenID(for text: String, in tokenIDs: inout [String: Int]) -> Int {
		if let existingTokenID = tokenIDs[text] {
			return existingTokenID
		}
		let newTokenID = ordinalsByToken.count
		tokenIDs[text] = newTokenID
		ordinalsByToken.append([])
		return newTokenID
	}

	func collectStoryIndexes(sharingTokensWith articleKey: ArticleKey, into storyIndexes: inout Set<Int>) {
		guard let ordinal = ordinalsByArticle[articleKey] else {
			return
		}
		for token in tokensByOrdinal[ordinal] {
			for otherOrdinal in ordinalsByToken[token] {
				if let storyIndex = storyIndexByOrdinal[otherOrdinal] {
					storyIndexes.insert(storyIndex)
				}
			}
		}
	}
}
