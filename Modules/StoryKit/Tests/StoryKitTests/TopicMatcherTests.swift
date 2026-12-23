//
//  TopicMatcherTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

private func topic(_ id: String, _ keywords: [String], minimum: Int = 1) -> Topic {
	Topic(id: id, name: id, keywords: keywords, minimumMatches: minimum, isBuiltIn: false)
}

/// True when a one-topic matcher with `keywords` (minimum 1) matches `text` as body text.
private func matches(_ keywords: [String], _ text: String) -> Bool {
	let matcher = TopicMatcher(topics: [topic("t", keywords)])
	return matcher.topicIDs(title: "", text: text) == ["t"]
}

@Suite struct TopicTextTests {

	@Test func tokensSplitOnPunctuationAndHyphens() {
		let words = TopicText.tokens(in: "Interest-rate rise; markets (fall)!").map(\.folded)
		#expect(words == ["interest", "rate", "rise", "markets", "fall"])
	}

	@Test func possessiveIsDropped() {
		#expect(TopicText.tokens(in: "The Fed's decision").map(\.original) == ["The", "Fed", "decision"])
		#expect(TopicText.tokens(in: "the Fed\u{2019}s decision").map(\.folded) == ["the", "fed", "decision"])
	}

	@Test func apostropheInsideAWordJoins() {
		#expect(TopicText.tokens(in: "don't O'Brien").map(\.folded) == ["dont", "obrien"])
	}

	@Test func dottedAcronymIsOneToken() {
		#expect(TopicText.tokens(in: "The U.S. and the U.N. met").map(\.original) == ["The", "US", "and", "the", "UN", "met"])
		#expect(TopicText.tokens(in: "U.S.A.").map(\.original) == ["USA"])
		#expect(TopicText.tokens(in: "plan B. Then").map(\.original) == ["plan", "B", "Then"])
	}

	@Test func foldingRemovesCaseAndDiacritics() {
		#expect(TopicText.fold("Élection") == "election")
		#expect(TopicText.fold("MÜNCHEN") == "munchen")
	}

	@Test func pluralRule() {
		#expect(TopicText.isSameOrPlural("elections", of: "election"))
		#expect(TopicText.isSameOrPlural("taxes", of: "tax"))
		#expect(TopicText.isSameOrPlural("policies", of: "policy"))
		#expect(!TopicText.isSameOrPlural("electiona", of: "election"))
		#expect(!TopicText.isSameOrPlural("boil", of: "oil"))
		#expect(!TopicText.isSameOrPlural("days", of: "dais"))
		#expect(!TopicText.isSameOrPlural("f1s", of: "f1"))
	}

	@Test func caseSensitiveKeywords() {
		#expect(TopicText.isCaseSensitiveKeyword("AI"))
		#expect(TopicText.isCaseSensitiveKeyword("US"))
		#expect(TopicText.isCaseSensitiveKeyword("F1"))
		#expect(TopicText.isCaseSensitiveKeyword("NASA"))
		#expect(!TopicText.isCaseSensitiveKeyword("A"))
		#expect(!TopicText.isCaseSensitiveKeyword("NASDAQ"))
		#expect(!TopicText.isCaseSensitiveKeyword("Ai"))
		#expect(!TopicText.isCaseSensitiveKeyword("2024"))
	}
}

@Suite struct TopicMatcherTests {

	// MARK: Whole words

	@Test func wholeWordsOnly() {
		#expect(matches(["oil"], "Oil prices rose"))
		#expect(!matches(["oil"], "Bring the water to a boil"))
		#expect(!matches(["oil"], "The toil of farmers"))
		#expect(!matches(["rate"], "The pirates were caught"))
	}

	@Test func caseAndDiacriticsAreIgnored() {
		#expect(matches(["election"], "ÉLECTION day arrives"))
		#expect(matches(["Élection"], "election day arrives"))
		#expect(matches(["São Paulo"], "Floods in Sao Paulo"))
	}

	@Test func phrasesMatchConsecutiveWordsWhateverTheSeparators() {
		#expect(matches(["interest rate"], "an interest-rate decision"))
		#expect(matches(["interest-rate"], "the interest rate was held"))
		#expect(matches(["interest rate"], "the interest\nrate"))
		#expect(matches(["interest rate"], "interest rates rose"))
		#expect(!matches(["interest rate"], "interest in the rate"))
		#expect(!matches(["interest rate"], "rate interest"))
	}

	@Test func onlyTheLastWordOfAPhraseMayBePlural() {
		#expect(matches(["supply chain"], "supply chains are strained"))
		#expect(!matches(["supply chain"], "supplies chain"))
	}

	@Test func pluralsOfKeywords() {
		#expect(matches(["election"], "Two elections in a year"))
		#expect(matches(["tax"], "New taxes on fuel"))
		#expect(matches(["policy"], "Their policies changed"))
		// The keyword's plural does not match its singular.
		#expect(!matches(["elections"], "The election is close"))
	}

	@Test func possessives() {
		#expect(matches(["Fed"], "The Fed's chair spoke"))
		#expect(matches(["Federal Reserve"], "The Federal Reserve's decision"))
	}

	// MARK: Capitals

	@Test func allCapitalsKeywordsAreCaseSensitive() {
		#expect(matches(["US"], "US troops arrive"))
		#expect(matches(["US"], "The U.S. economy"))
		#expect(!matches(["US"], "Tell us more"))
		#expect(!matches(["US"], "Join us"))
		#expect(matches(["AI"], "AI models improve"))
		#expect(matches(["AI"], "New A.I. rules"))
		#expect(!matches(["AI"], "She said hello"))
		#expect(!matches(["AI"], "The air was clear"))
		#expect(!matches(["AI"], "Ai Weiwei opens a show"))
		#expect(matches(["EV"], "EVs sold well"))
		#expect(matches(["F1"], "The F1 season opens"))
		#expect(!matches(["UN"], "un día"))
		#expect(matches(["EU"], "The EU's budget"))
	}

	@Test func lowercaseKeywordMatchesAnyCase() {
		#expect(matches(["nasa"], "NASA launches"))
		#expect(matches(["Nasa"], "NASA launches"))
	}

	// MARK: Counting

	@Test func minimumCountsDistinctKeywords() {
		let matcher = TopicMatcher(topics: [topic("economy", ["inflation", "interest rate", "recession"], minimum: 2)])
		#expect(matcher.topicIDs(title: "", text: "inflation, inflation and more inflation").isEmpty)
		#expect(matcher.topicIDs(title: "", text: "inflation and a recession") == ["economy"])
	}

	@Test func keywordsThatReadTheSameCountOnce() {
		let matcher = TopicMatcher(topics: [topic("t", ["interest rate", "interest-rate", "Interest Rate", "inflation"], minimum: 2)])
		#expect(matcher.topicIDs(title: "", text: "interest rate").isEmpty)
		#expect(matcher.topicIDs(title: "", text: "interest rate and inflation") == ["t"])
	}

	@Test func pluralOfAnotherKeywordCountsOnce() {
		let matcher = TopicMatcher(topics: [topic("t", ["scientist", "scientists", "laboratory"], minimum: 2)])
		#expect(matcher.topicIDs(title: "", text: "Scientists say").isEmpty)
		#expect(matcher.topicIDs(title: "", text: "Scientists at the laboratory") == ["t"])
		#expect(matcher.matchedKeywords(title: "", text: "scientists") == ["t": ["scientist"]])
	}

	@Test func titleKeywordCountsTwice() {
		let matcher = TopicMatcher(topics: [topic("economy", ["inflation", "interest rate", "recession"], minimum: 2)])
		#expect(matcher.topicIDs(title: "Inflation slows", text: "Prices rose less.") == ["economy"])
		#expect(matcher.topicIDs(title: "Prices rise", text: "Inflation is back.").isEmpty)

		let broad = TopicMatcher(topics: [topic("broad", ["court", "judge", "ruling", "lawsuit"], minimum: 3)])
		#expect(broad.topicIDs(title: "Judge speaks", text: "").isEmpty)
		#expect(broad.topicIDs(title: "Judge speaks", text: "The ruling was clear.") == ["broad"])
		// A keyword in both title and text still counts twice, not three times.
		#expect(broad.topicIDs(title: "Judge speaks", text: "The judge spoke.").isEmpty)
	}

	@Test func minimumIsClampedToKeywordCount() {
		let matcher = TopicMatcher(topics: [topic("t", ["volcano"], minimum: 5)])
		#expect(matcher.topicIDs(title: "", text: "A volcano erupts") == ["t"])
		let zero = TopicMatcher(topics: [topic("z", ["volcano"], minimum: 0)])
		#expect(zero.topicIDs(title: "", text: "A volcano erupts") == ["z"])
	}

	@Test func topicWithoutKeywordsNeverMatches() {
		let matcher = TopicMatcher(topics: [topic("empty", []), topic("t", ["volcano"])])
		#expect(matcher.topicIDs(title: "A volcano erupts", text: "") == ["t"])
	}

	@Test func manyTopicsAtOnce() {
		let matcher = TopicMatcher(topics: [
			topic("space", ["NASA", "rocket", "orbit"], minimum: 2),
			topic("climate", ["climate change", "emissions"], minimum: 2),
			topic("science", ["scientists", "study"], minimum: 2)
		])
		let ids = matcher.topicIDs(title: "NASA rocket studies emissions", text: "Scientists say a study of climate change from orbit")
		#expect(ids == ["space", "climate", "science"])
	}

	@Test func sharedKeywordCountsForEveryTopicWithIt() {
		let matcher = TopicMatcher(topics: [topic("a", ["drought"]), topic("b", ["drought"])])
		#expect(matcher.topicIDs(title: "", text: "A long drought") == ["a", "b"])
	}

	// MARK: Other languages

	@Test func nonEnglishKeywords() {
		#expect(matches(["élections"], "Les élections législatives"))
		#expect(matches(["Bundestag"], "Der Bundestag stimmt ab"))
		#expect(matches(["выборы"], "Выборы прошли спокойно"))
	}

	@Test func unspacedScriptsMatchAsSubstrings() {
		#expect(matches(["選挙"], "衆議院選挙の投票が始まった"))
		#expect(matches(["人工智能"], "中国发布人工智能新规"))
		#expect(!matches(["選挙"], "株価が上昇した"))
		let matcher = TopicMatcher(topics: [topic("t", ["選挙", "投票"], minimum: 3)])
		#expect(matcher.topicIDs(title: "選挙", text: "投票") == ["t"])
	}

	// MARK: Explaining

	@Test func matchedKeywordsExplainAMatch() {
		let matcher = TopicMatcher(topics: [topic("economy", ["inflation", "recession", "GDP"], minimum: 2)])
		let found = matcher.matchedKeywords(title: "Inflation and GDP", text: "")
		#expect(found == ["economy": ["inflation", "GDP"]])
	}

	// MARK: Fingerprint

	@Test func fingerprintFollowsDefinitions() {
		let base = [topic("a", ["x", "y"]), topic("b", ["z"])]
		let fingerprint = TopicMatcher(topics: base).fingerprint
		#expect(TopicMatcher(topics: base).fingerprint == fingerprint)
		#expect(TopicMatcher(topics: base.reversed()).fingerprint == fingerprint)
		#expect(TopicMatcher(topics: [topic("a", ["x", "y"])]).fingerprint != fingerprint)
		#expect(TopicMatcher(topics: [topic("a", ["x", "w"]), topic("b", ["z"])]).fingerprint != fingerprint)
		#expect(TopicMatcher(topics: [topic("a", ["x", "y"], minimum: 2), topic("b", ["z"])]).fingerprint != fingerprint)
	}

	// MARK: Topic

	@Test func keywordsAreCleaned() {
		let cleaned = topic("t", ["  Inflation ", "", "inflation", "Recession", "INFLATION", "récession", "GDP"])
		#expect(cleaned.keywords == ["Inflation", "Recession", "GDP"])
		var edited = cleaned
		edited.keywords = ["a", "A", " b "]
		#expect(edited.keywords == ["a", "b"])
	}

	@Test func topicRoundTripsThroughJSON() throws {
		let original = Topic.makeCustom(name: "Birds", keywords: ["heron", "egret"], minimumMatches: 1)
		#expect(original.id.hasPrefix(Topic.customIDPrefix))
		let data = try JSONEncoder().encode(original)
		let decoded = try JSONDecoder().decode(Topic.self, from: data)
		#expect(decoded == original)
	}

	// MARK: Performance

	@Test func matchingIsFastWithManyTopics() {
		var topics = [Topic]()
		for topicIndex in 0..<40 {
			var keywords = [String]()
			for keywordIndex in 0..<40 {
				keywords.append(keywordIndex.isMultiple(of: 3) ? "word\(topicIndex)x\(keywordIndex) phrase" : "word\(topicIndex)x\(keywordIndex)")
			}
			topics.append(topic("t\(topicIndex)", keywords, minimum: 2))
		}
		let matcher = TopicMatcher(topics: topics)
		let title = "Officials say word3x4 and other matters were discussed at length on Tuesday"
		let text = String(repeating: "The committee reviewed the elections, budgets and word3x7 policies in detail; it's the third meeting this week. ", count: 4)

		let start = Date()
		var matchedCount = 0
		for _ in 0..<10_000 {
			matchedCount += matcher.topicIDs(title: title, text: text).count
		}
		let elapsed = Date().timeIntervalSince(start)
		#expect(matchedCount == 10_000)
		// About 70 words an article. Generous for a debug build on a slow machine.
		#expect(elapsed < 20, "10,000 articles took \(elapsed) s")
		print("TopicMatcher: 10,000 articles x 40 topics x 40 keywords in \(elapsed) s")
	}
}

@Suite struct StoryListFilterTests {

	private let calendar: Calendar = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
		return calendar
	}()

	// 2026-03-02 00:00 UTC is 2026-03-01 19:00 in New York.
	private var now: Date {
		referenceDate.addingTimeInterval(2 * 60 * 60)
	}

	private func story(_ id: String, hoursAgo: Double) -> Story? {
		Story(id: id, members: [makeMember(id, feed: "f", title: id, hours: 2 - hoursAgo)])
	}

	@Test func optionsAreDistinct() {
		// Hide Opened keeps the raw value Unread had, so stored state carries over.
		#expect(StoryListFilter.unread.rawValue == 2)
		#expect(StoryListFilter.saved.rawValue == 8)
		#expect(StoryListFilter.all.rawValue == 15)
		#expect(StoryListFilter([.today, .followedTopics]).contains(.today))
		#expect(!StoryListFilter.today.contains(.unread))
	}

	@Test func emptyFilterKeepsEverything() {
		let stories = [story("a", hoursAgo: 1), story("b", hoursAgo: 100)].compactMap { $0 }
		let result = StoryListFilter().filteredStories(stories, topicIDsByStoryID: [:], followedTopicIDs: [], now: now, calendar: calendar)
		#expect(result.map(\.id) == ["a", "b"])
	}

	@Test func todayUsesTheStartOfTheLocalDay() {
		// Now is 21:00 in New York. 20 hours ago is 01:00 the same local day; 22 hours ago is the day before.
		let stories = [story("recent", hoursAgo: 1), story("thisMorning", hoursAgo: 20), story("yesterday", hoursAgo: 22)].compactMap { $0 }
		let result = StoryListFilter.today.filteredStories(stories, topicIDsByStoryID: [:], followedTopicIDs: [], now: now, calendar: calendar)
		#expect(result.map(\.id) == ["recent", "thisMorning"])
	}

	@Test func followedTopicsNeedsOneFollowedTopic() {
		let stories = [story("a", hoursAgo: 1), story("b", hoursAgo: 1), story("c", hoursAgo: 1)].compactMap { $0 }
		let topics: [String: Set<String>] = ["a": ["wl.economy"], "b": ["wl.sports", "wl.health"]]
		let result = StoryListFilter.followedTopics.filteredStories(stories, topicIDsByStoryID: topics, followedTopicIDs: ["wl.health"], now: now, calendar: calendar)
		#expect(result.map(\.id) == ["b"])
		let none = StoryListFilter.followedTopics.filteredStories(stories, topicIDsByStoryID: topics, followedTopicIDs: [], now: now, calendar: calendar)
		#expect(none.isEmpty)
	}

	@Test func bothOptionsMustPass() {
		let stories = [story("todayEconomy", hoursAgo: 1), story("oldEconomy", hoursAgo: 48), story("todayOther", hoursAgo: 1)].compactMap { $0 }
		let topics: [String: Set<String>] = ["todayEconomy": ["wl.economy"], "oldEconomy": ["wl.economy"]]
		let filter: StoryListFilter = [.today, .followedTopics, .unread]
		let result = filter.filteredStories(stories, topicIDsByStoryID: topics, followedTopicIDs: ["wl.economy"], now: now, calendar: calendar)
		#expect(result.map(\.id) == ["todayEconomy"])
	}

	@Test func filterRoundTripsThroughJSON() throws {
		let filter: StoryListFilter = [.today, .followedTopics]
		let decoded = try JSONDecoder().decode(StoryListFilter.self, from: JSONEncoder().encode(filter))
		#expect(decoded == filter)
	}
}

@Suite struct StoryTopicAssignmentsTests {

	private let matcher = TopicMatcher(topics: [
		topic("quake", ["earthquake", "magnitude", "aftershock"], minimum: 2),
		topic("rates", ["interest rate", "central bank"], minimum: 2)
	])

	@Test func storyHasTheUnionOfItsArticlesTopics() throws {
		let story = try #require(Story(id: "s", members: [
			makeMember("1", feed: "a", title: "Earthquake hits coast", lead: "A magnitude 6 quake", hours: 1),
			makeMember("2", feed: "b", title: "Central bank holds", lead: "The interest rate is unchanged", hours: 2),
			makeMember("3", feed: "c", title: "Weather today", lead: "Sunny", hours: 3)
		]))
		let assignments = try #require(StoryTopicAssignments.compute(stories: [story], matcher: matcher, reusing: nil))
		#expect(assignments.topicIDsByStoryID["s"] == ["quake", "rates"])
		#expect(assignments.topicIDsByArticle[key("1")] == ["quake"])
		#expect(assignments.topicIDsByArticle[key("3")] == [])
		#expect(assignments.storyCountsByTopicID(among: [story]) == ["quake": 1, "rates": 1])
	}

	@Test func storiesWithoutTopicsAreLeftOut() throws {
		let story = try #require(Story(id: "s", members: [makeMember("1", feed: "a", title: "Weather", hours: 1)]))
		let assignments = try #require(StoryTopicAssignments.compute(stories: [story], matcher: matcher, reusing: nil))
		#expect(assignments.topicIDsByStoryID.isEmpty)
		#expect(assignments.topicIDsByArticle[key("1")] == [])
	}

	@Test func reusesArticlesOnlyWithTheSameFingerprint() throws {
		let story = try #require(Story(id: "s", members: [makeMember("1", feed: "a", title: "Earthquake", lead: "magnitude", hours: 1)]))
		// A previous result that disagrees with the matcher shows whether it was reused.
		let stale = StoryTopicAssignments(fingerprint: matcher.fingerprint, topicIDsByArticle: [key("1"): ["planted"]], topicIDsByStoryID: [:])
		let reused = try #require(StoryTopicAssignments.compute(stories: [story], matcher: matcher, reusing: stale))
		#expect(reused.topicIDsByStoryID["s"] == ["planted"])

		let other = StoryTopicAssignments(fingerprint: "other", topicIDsByArticle: [key("1"): ["planted"]], topicIDsByStoryID: [:])
		let recomputed = try #require(StoryTopicAssignments.compute(stories: [story], matcher: matcher, reusing: other))
		#expect(recomputed.topicIDsByStoryID["s"] == ["quake"])
	}

	@Test func matchingStoryCountForAPreview() throws {
		let stories = [
			Story(id: "a", members: [makeMember("1", feed: "a", title: "Earthquake", lead: "magnitude 5", hours: 1)]),
			Story(id: "b", members: [makeMember("2", feed: "a", title: "Weather", hours: 1)])
		].compactMap { $0 }
		let draft = TopicMatcher(topics: [topic("draft", ["earthquake", "magnitude"], minimum: 2)])
		#expect(StoryTopicAssignments.matchingStoryCount(among: stories, matcher: draft) == 1)
	}
}
