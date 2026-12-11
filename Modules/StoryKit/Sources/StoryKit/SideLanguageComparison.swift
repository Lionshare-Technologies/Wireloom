//
//  SideLanguageComparison.swift
//  StoryKit
//
//  Comparing the wording of two sides' coverage without AI
//  (Technotes/CoverageGapsDesign.md 9.2): each side's headlines, and the
//  words and names one side uses that the other does not, by weighted
//  log-odds with an informative Dirichlet prior (Monroe, Colaresi and
//  Quinn, 2008). No lexicon is used.
//

import Foundation

/// One headline of a side's coverage.
public struct SideHeadline: Sendable, Hashable {
	public let articleKey: ArticleKey
	public let sourceID: String
	public let title: String
	public let date: Date

	public init(articleKey: ArticleKey, sourceID: String, title: String, date: Date) {
		self.articleKey = articleKey
		self.sourceID = sourceID
		self.title = title
		self.date = date
	}
}

/// A word or a name one side uses more than the other.
public struct DistinctiveItem: Sendable, Hashable {

	public enum Kind: Sendable, Hashable {
		case word
		case name
	}

	/// As written most often in the articles: "workers", "Varga".
	public let text: String
	/// The normalized form the counts are kept under.
	public let term: String
	public let kind: Kind
	/// The side that uses it more.
	public let side: LeanSide
	/// Sources on `side` that use it, of `sideSourceCount` compared sources on that side.
	public let sourceCount: Int
	public let sideSourceCount: Int
	/// The side it is compared with.
	public let otherSide: LeanSide
	public let otherSourceCount: Int
	public let otherSideSourceCount: Int
	/// The weighted log-odds z-score, positive toward `side`.
	public let zScore: Double

	public init(text: String, term: String, kind: Kind, side: LeanSide, sourceCount: Int, sideSourceCount: Int, otherSide: LeanSide, otherSourceCount: Int, otherSideSourceCount: Int, zScore: Double) {
		self.text = text
		self.term = term
		self.kind = kind
		self.side = side
		self.sourceCount = sourceCount
		self.sideSourceCount = sideSourceCount
		self.otherSide = otherSide
		self.otherSourceCount = otherSourceCount
		self.otherSideSourceCount = otherSideSourceCount
		self.zScore = zScore
	}
}

/// The words and names a story's sides use, and their headlines.
public struct SideLanguageComparison: Sendable, Hashable {

	public enum Outcome: Sendable, Hashable {
		/// `first` and `second` are compared. With a gap side of 2 or more
		/// sources, `first` is the gap side.
		case compared(first: LeanSide, second: LeanSide)
		/// No two sides have 2 or more sources: "Too few articles on each
		/// side to compare wording."
		case tooFewArticles
	}

	public let outcome: Outcome
	/// Every labelled covering article, by side, earliest first. Every side is present.
	public let headlinesBySide: [LeanSide: [SideHeadline]]
	/// Covering articles from sources with no label, earliest first.
	public let unlabelledHeadlines: [SideHeadline]
	/// Covering sources per side. Every side is present.
	public let sourceCountsBySide: [LeanSide: Int]
	/// At most 4 per compared side, most distinctive first. Empty for other sides.
	public let wordsBySide: [LeanSide: [DistinctiveItem]]
	public let namesBySide: [LeanSide: [DistinctiveItem]]

	public var comparedSides: [LeanSide] {
		if case .compared(let first, let second) = outcome {
			return [first, second]
		}
		return []
	}

	public func headlines(on side: LeanSide) -> [SideHeadline] {
		headlinesBySide[side] ?? []
	}

	public func words(on side: LeanSide) -> [DistinctiveItem] {
		wordsBySide[side] ?? []
	}

	public func names(on side: LeanSide) -> [DistinctiveItem] {
		namesBySide[side] ?? []
	}

	/// True when neither compared side has a word or a name to show.
	public var hasNoDistinctiveItems: Bool {
		wordsBySide.values.allSatisfy(\.isEmpty) && namesBySide.values.allSatisfy(\.isEmpty)
	}
}

/// The background the prior is drawn from: how many recent documents use
/// each term, from a TF-IDF corpus.
public struct LanguagePrior: Sendable {

	private let embedder: TFIDFEmbedder

	public static let empty = LanguagePrior(embedder: TFIDFEmbedder())

	public init(embedder: TFIDFEmbedder) {
		self.embedder = embedder
	}

	/// A corpus of `members`' titles and lead text.
	public init(members: [StoryMember]) {
		var corpus = TFIDFEmbedder()
		for member in members {
			if let vector = corpus.vector(title: member.title, leadText: member.leadText, language: member.language) {
				corpus.addToCorpus(vector)
			}
		}
		self.embedder = corpus
	}

	public var documentCount: Int {
		embedder.documentCount
	}

	public func documentFrequency(of term: String) -> Int {
		embedder.documentFrequency(of: term)
	}

	/// The smoothed share of documents that use `term`, between 0 and 1.
	func documentShare(of term: String) -> Double {
		Double(documentFrequency(of: term) + 1) / Double(documentCount + 2)
	}
}

/// Works out a `SideLanguageComparison`. Pure and deterministic.
public struct SideLanguageComparator: Sendable {

	public struct Configuration: Sendable, Hashable {
		/// Both compared sides need this many covering sources.
		public var minimumSourcesPerSide: Int
		/// An item is shown only when this many sources of its side use it.
		public var minimumItemSources: Int
		/// An item is shown only at this z-score or above.
		public var minimumZScore: Double
		public var maximumItemsPerSide: Int
		/// The prior's weight: a term used by every background document gets
		/// a prior count of this much.
		public var priorStrength: Double
		/// Title words count this many times, as in the TF-IDF embedder.
		public var titleWeight: Int

		public init(minimumSourcesPerSide: Int = 2, minimumItemSources: Int = 2, minimumZScore: Double = 1.96, maximumItemsPerSide: Int = 4, priorStrength: Double = 10.0, titleWeight: Int = 2) {
			self.minimumSourcesPerSide = minimumSourcesPerSide
			self.minimumItemSources = minimumItemSources
			self.minimumZScore = minimumZScore
			self.maximumItemsPerSide = maximumItemsPerSide
			self.priorStrength = priorStrength
			self.titleWeight = titleWeight
		}

		public static let standard = Configuration()
	}

	public let configuration: Configuration
	private let entityExtractor: any EntityExtractor

	/// `entityExtractor` finds names; the app can pass one built on
	/// NaturalLanguage. Its entities must be normalized as the heuristic
	/// extractor's are: lowercased, stemmed single words.
	public init(configuration: Configuration = .standard, entityExtractor: any EntityExtractor = HeuristicEntityExtractor()) {
		self.configuration = configuration
		self.entityExtractor = entityExtractor
	}

	/// Compares the sides of `story`.
	///
	/// - Parameters:
	///   - labels: Lean labels by source ID.
	///   - assessment: The story's coverage gap assessment. When given, only
	///     its covering sources inside its observation window count, its gap
	///     side is compared first, and rates come from its active sources.
	public func compare(story: Story, axis: LeanAxis, labels: [String: LeanLabel], assessment: CoverageGapAssessment?, prior: LanguagePrior) -> SideLanguageComparison {
		let grouped = groupedMembers(story: story, axis: axis, labels: labels, assessment: assessment)
		var sourceCounts = [LeanSide: Int]()
		var headlines = [LeanSide: [SideHeadline]]()
		for side in LeanSide.allCases {
			let members = grouped.membersBySide[side] ?? []
			sourceCounts[side] = Set(members.map(\.feedID)).count
			headlines[side] = members.map(Self.headline(for:))
		}
		let unlabelledHeadlines = grouped.unlabelled.map(Self.headline(for:))

		guard let pair = comparedPair(sourceCounts: sourceCounts, assessment: assessment) else {
			return SideLanguageComparison(outcome: .tooFewArticles, headlinesBySide: headlines, unlabelledHeadlines: unlabelledHeadlines, sourceCountsBySide: sourceCounts, wordsBySide: [:], namesBySide: [:])
		}

		let firstMembers = grouped.membersBySide[pair.first] ?? []
		let secondMembers = grouped.membersBySide[pair.second] ?? []
		let firstNames = nameCounts(firstMembers)
		let secondNames = nameCounts(secondMembers)
		let firstWords = wordCounts(firstMembers)
		let secondWords = wordCounts(secondMembers)

		let nameKeys = Set(firstNames.counts.keys).union(secondNames.counts.keys)
		let names = distinctiveItems(kind: .name, first: firstNames, second: secondNames, pair: pair, excluding: [], prior: prior)
		let words = distinctiveItems(kind: .word, first: firstWords, second: secondWords, pair: pair, excluding: nameKeys, prior: prior)

		return SideLanguageComparison(outcome: .compared(first: pair.first, second: pair.second), headlinesBySide: headlines, unlabelledHeadlines: unlabelledHeadlines, sourceCountsBySide: sourceCounts, wordsBySide: words, namesBySide: names)
	}

	/// The weighted log-odds z-score of a term used `firstCount` times in
	/// `firstTotal` terms on one side and `secondCount` times in
	/// `secondTotal` on the other, with prior count `alpha` and total prior
	/// `alphaTotal`. Positive toward the first side. Nil when undefined.
	public static func logOddsZScore(firstCount: Int, firstTotal: Int, secondCount: Int, secondTotal: Int, alpha: Double, alphaTotal: Double) -> Double? {
		let firstHits = Double(firstCount) + alpha
		let secondHits = Double(secondCount) + alpha
		let firstMisses = Double(firstTotal) + alphaTotal - firstHits
		let secondMisses = Double(secondTotal) + alphaTotal - secondHits
		guard firstHits > 0, secondHits > 0, firstMisses > 0, secondMisses > 0 else {
			return nil
		}
		let delta = log(firstHits / firstMisses) - log(secondHits / secondMisses)
		let variance = 1.0 / firstHits + 1.0 / secondHits
		return delta / variance.squareRoot()
	}
}

// MARK: - Private

private extension SideLanguageComparator {

	struct GroupedMembers {
		var membersBySide = [LeanSide: [StoryMember]]()
		var unlabelled = [StoryMember]()
	}

	struct Pair {
		let first: LeanSide
		let second: LeanSide
	}

	/// Term counts for one side: how often each term is used, by how many
	/// sources, as what it is most often written, and in all.
	struct TermCounts {
		var counts = [String: Int]()
		var sourceIDsByTerm = [String: Set<String>]()
		var surfaceCounts = [String: [String: Int]]()
		var total = 0
		var sourceCount = 0

		mutating func add(_ term: String, weight: Int, sourceID: String) {
			counts[term, default: 0] += weight
			sourceIDsByTerm[term, default: []].insert(sourceID)
			total += weight
		}

		mutating func addSurface(_ surface: String, for term: String) {
			surfaceCounts[term, default: [:]][surface, default: 0] += 1
		}

		func sources(using term: String) -> Int {
			sourceIDsByTerm[term]?.count ?? 0
		}

		/// The form written most often; ties go to the first in sort order.
		func surface(for term: String) -> String {
			guard let forms = surfaceCounts[term], !forms.isEmpty else {
				return term
			}
			let ordered = forms.sorted { lhs, rhs in
				if lhs.value != rhs.value {
					return lhs.value > rhs.value
				}
				return lhs.key < rhs.key
			}
			return ordered.first?.key ?? term
		}
	}

	static func headline(for member: StoryMember) -> SideHeadline {
		SideHeadline(articleKey: member.id, sourceID: member.feedID, title: member.title, date: member.date)
	}

	func groupedMembers(story: Story, axis: LeanAxis, labels: [String: LeanLabel], assessment: CoverageGapAssessment?) -> GroupedMembers {
		var coveringSourceIDs: Set<String>?
		var unlabelledSourceIDs: Set<String>?
		if let assessment {
			var covering = Set<String>()
			for sideCoverage in assessment.sides {
				covering.formUnion(sideCoverage.coveringSourceIDs)
			}
			coveringSourceIDs = covering
			unlabelledSourceIDs = Set(assessment.unlabelledCoveringSourceIDs)
		}
		let end = assessment?.observationEnd ?? Date.distantFuture

		var grouped = GroupedMembers()
		for member in story.members where member.date <= end {
			let memberSide = labels[member.feedID].flatMap { label -> LeanSide? in
				guard label.axisID == axis.id else {
					return nil
				}
				return axis.position(withID: label.positionID)?.side
			}
			if let memberSide {
				if let coveringSourceIDs, !coveringSourceIDs.contains(member.feedID) {
					continue
				}
				grouped.membersBySide[memberSide, default: []].append(member)
			} else {
				if let unlabelledSourceIDs, !unlabelledSourceIDs.contains(member.feedID) {
					continue
				}
				grouped.unlabelled.append(member)
			}
		}
		return grouped
	}

	/// The gap side against the highest-rate side when the gap side has
	/// enough sources; otherwise the two sides with the most sources that
	/// have enough each; otherwise none.
	func comparedPair(sourceCounts: [LeanSide: Int], assessment: CoverageGapAssessment?) -> Pair? {
		let minimum = configuration.minimumSourcesPerSide
		let eligible = LeanSide.allCases.filter { (sourceCounts[$0] ?? 0) >= minimum }

		if let gapSide = assessment?.gap?.side, eligible.contains(gapSide) {
			let others = eligible.filter { $0 != gapSide }
			let ranked = others.sorted { lhs, rhs in
				let lhsRate = rate(of: lhs, sourceCounts: sourceCounts, assessment: assessment)
				let rhsRate = rate(of: rhs, sourceCounts: sourceCounts, assessment: assessment)
				if lhsRate != rhsRate {
					return lhsRate > rhsRate
				}
				return Self.isPreferred(lhs, over: rhs, sourceCounts: sourceCounts)
			}
			if let highest = ranked.first {
				return Pair(first: gapSide, second: highest)
			}
		}

		let bySources = eligible.sorted { Self.isPreferred($0, over: $1, sourceCounts: sourceCounts) }
		guard bySources.count >= 2 else {
			return nil
		}
		return Pair(first: bySources[0], second: bySources[1])
	}

	/// More sources first; ties in the order Left, Center, Right.
	static func isPreferred(_ lhs: LeanSide, over rhs: LeanSide, sourceCounts: [LeanSide: Int]) -> Bool {
		let lhsCount = sourceCounts[lhs] ?? 0
		let rhsCount = sourceCounts[rhs] ?? 0
		if lhsCount != rhsCount {
			return lhsCount > rhsCount
		}
		let lhsIndex = LeanSide.allCases.firstIndex(of: lhs) ?? 0
		let rhsIndex = LeanSide.allCases.firstIndex(of: rhs) ?? 0
		return lhsIndex < rhsIndex
	}

	func rate(of side: LeanSide, sourceCounts: [LeanSide: Int], assessment: CoverageGapAssessment?) -> Double {
		guard let sideCoverage = assessment?.coverage(on: side), sideCoverage.activeSourceCount > 0 else {
			return Double(sourceCounts[side] ?? 0)
		}
		return Double(sideCoverage.coveringSourceCount) / Double(sideCoverage.activeSourceCount)
	}

	func wordCounts(_ members: [StoryMember]) -> TermCounts {
		var termCounts = TermCounts()
		termCounts.sourceCount = Set(members.map(\.feedID)).count
		for member in members {
			addWords(of: member.title, weight: configuration.titleWeight, sourceID: member.feedID, to: &termCounts)
			addWords(of: member.leadText, weight: 1, sourceID: member.feedID, to: &termCounts)
		}
		return termCounts
	}

	func addWords(of text: String, weight: Int, sourceID: String, to termCounts: inout TermCounts) {
		for word in TextTokenizer.words(in: text) {
			let normalized = TextTokenizer.normalize(word.text)
			guard normalized.count >= 2, !TextTokenizer.isStopword(normalized) else {
				continue
			}
			let term = TextTokenizer.stem(normalized)
			termCounts.add(term, weight: weight, sourceID: sourceID)
			termCounts.addSurface(normalized, for: term)
		}
	}

	func nameCounts(_ members: [StoryMember]) -> TermCounts {
		var termCounts = TermCounts()
		termCounts.sourceCount = Set(members.map(\.feedID)).count
		for member in members {
			let titleNames = entityExtractor.entities(title: member.title, leadText: "", language: member.language)
			let leadNames = entityExtractor.entities(title: "", leadText: member.leadText, language: member.language)
			for name in titleNames.sorted() {
				termCounts.add(name, weight: configuration.titleWeight, sourceID: member.feedID)
			}
			for name in leadNames.sorted() {
				termCounts.add(name, weight: 1, sourceID: member.feedID)
			}
			let allNames = titleNames.union(leadNames)
			addNameSurfaces(in: member.title + "\n" + member.leadText, names: allNames, to: &termCounts)
		}
		return termCounts
	}

	/// Records how each name is written, with its capitals.
	func addNameSurfaces(in text: String, names: Set<String>, to termCounts: inout TermCounts) {
		guard !names.isEmpty else {
			return
		}
		for word in TextTokenizer.words(in: text) {
			let normalized = TextTokenizer.normalize(word.text)
			if names.contains(normalized) {
				termCounts.addSurface(word.text, for: normalized)
				continue
			}
			let stemmed = TextTokenizer.stem(normalized)
			if names.contains(stemmed) {
				termCounts.addSurface(word.text, for: stemmed)
			}
		}
	}

	func distinctiveItems(kind: DistinctiveItem.Kind, first: TermCounts, second: TermCounts, pair: Pair, excluding excludedTerms: Set<String>, prior: LanguagePrior) -> [LeanSide: [DistinctiveItem]] {
		// In a fixed order: the sum of the priors depends, in its last digits, on the order
		// the terms are added in, and a set's order differs from one run to the next.
		let vocabulary: [String] = Set(first.counts.keys).union(second.counts.keys).subtracting(excludedTerms).sorted()
		var alphas = [String: Double]()
		var alphaTotal = 0.0
		for term in vocabulary {
			let alpha = configuration.priorStrength * prior.documentShare(of: term)
			alphas[term] = alpha
			alphaTotal += alpha
		}

		var firstItems = [DistinctiveItem]()
		var secondItems = [DistinctiveItem]()
		for term in vocabulary {
			let alpha = alphas[term] ?? 0.0
			let firstCount = first.counts[term] ?? 0
			let secondCount = second.counts[term] ?? 0
			guard let zScore = Self.logOddsZScore(firstCount: firstCount, firstTotal: first.total, secondCount: secondCount, secondTotal: second.total, alpha: alpha, alphaTotal: alphaTotal) else {
				continue
			}
			let firstSources = first.sources(using: term)
			let secondSources = second.sources(using: term)
			if zScore >= configuration.minimumZScore && firstSources >= configuration.minimumItemSources {
				let item = DistinctiveItem(text: first.surface(for: term), term: term, kind: kind, side: pair.first, sourceCount: firstSources, sideSourceCount: first.sourceCount, otherSide: pair.second, otherSourceCount: secondSources, otherSideSourceCount: second.sourceCount, zScore: zScore)
				firstItems.append(item)
			} else if -zScore >= configuration.minimumZScore && secondSources >= configuration.minimumItemSources {
				let item = DistinctiveItem(text: second.surface(for: term), term: term, kind: kind, side: pair.second, sourceCount: secondSources, sideSourceCount: second.sourceCount, otherSide: pair.first, otherSourceCount: firstSources, otherSideSourceCount: first.sourceCount, zScore: -zScore)
				secondItems.append(item)
			}
		}

		var result = [LeanSide: [DistinctiveItem]]()
		result[pair.first] = Array(firstItems.sorted(by: Self.isMoreDistinctive).prefix(configuration.maximumItemsPerSide))
		result[pair.second] = Array(secondItems.sorted(by: Self.isMoreDistinctive).prefix(configuration.maximumItemsPerSide))
		return result
	}

	static func isMoreDistinctive(_ lhs: DistinctiveItem, _ rhs: DistinctiveItem) -> Bool {
		if lhs.zScore != rhs.zScore {
			return lhs.zScore > rhs.zScore
		}
		return lhs.term < rhs.term
	}
}
