//
//  LinkingRuleTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

/// The rules that decide whether two articles are linked: time decay,
/// digests, rare shared names, acronyms, the guard against chaining, and
/// stored features from an older version.
@Suite struct LinkingRuleTests {

	let hour = 60.0 * 60.0

	// MARK: - Time

	@Test func timeFactorIsFlatThenLinearThenFlat() {
		let configuration = ClusteringConfiguration()
		#expect(configuration.timeFactor(for: 0) == 1)
		#expect(configuration.timeFactor(for: 12 * hour) == 1)
		#expect(configuration.timeFactor(for: -12 * hour) == 1)
		#expect(abs(configuration.timeFactor(for: 42 * hour) - 0.65) < 1e-9)
		#expect(abs(configuration.timeFactor(for: 72 * hour) - 0.3) < 1e-9)
		#expect(abs(configuration.timeFactor(for: 200 * hour) - 0.3) < 1e-9)
	}

	@Test func noDecayWhenTheFactorIsOne() {
		let configuration = ClusteringConfiguration(similarityFactorAfterDecay: 1)
		#expect(configuration.timeFactor(for: 70 * hour) == 1)
	}

	@Test func similarityFallsWithTimeBetweenArticles() throws {
		let text = "Tremor shakes Arequipa as seismologists record a strong aftershock"
		var clusterer = StoryClusterer(configuration: ClusteringConfiguration(joinThreshold: 2, mergeThreshold: 2))
		clusterer.add([
			makeMember("a", feed: "feed-1", title: text, hours: 0),
			makeMember("b", feed: "feed-2", title: text, hours: 2),
			makeMember("c", feed: "feed-3", title: text, hours: 60)
		])
		let near = try #require(clusterer.similarity(between: key("a"), and: key("b")))
		let far = try #require(clusterer.similarity(between: key("a"), and: key("c")))
		let factor = ClusteringConfiguration.standard.timeFactor(for: 60 * hour)
		#expect(abs(far - near * factor) < 1e-9)
	}

	@Test func aFollowUpDaysLaterStartsItsOwnStory() {
		let first = makeMember("a", feed: "feed-1", title: "Stratacloud outage knocks banking apps offline", lead: "A failure at Stratacloud took down payment apps across the region.", hours: 0)
		let second = makeMember("b", feed: "feed-2", title: "Stratacloud outage hits banking apps", lead: "Payment apps across the region went down after a Stratacloud failure.", hours: 1)
		let later = makeMember("c", feed: "feed-3", title: "Stratacloud fails again", lead: "A power fault at a data centre in Frankfurt took Stratacloud services offline.", hours: 64)

		var decaying = StoryClusterer()
		decaying.add([first, second, later])
		decaying.mergeConvergedStories()
		#expect(articleIDsByStory(decaying.stories) == [["a", "b"], ["c"]])

		var flat = StoryClusterer(configuration: ClusteringConfiguration(similarityFactorAfterDecay: 1))
		flat.add([first, second, later])
		flat.mergeConvergedStories()
		#expect(articleIDsByStory(flat.stories) == [["a", "b", "c"]])
	}

	// MARK: - Digests

	@Test func digestTitles() {
		#expect(StoryTextCleaner.isDigestTitle("Morning briefing: Peru counts its dead, Veltrix cuts jobs"))
		#expect(StoryTextCleaner.isDigestTitle("What we\u{2019}re watching today"))
		#expect(StoryTextCleaner.isDigestTitle("Live updates: Monday's top stories"))
		#expect(StoryTextCleaner.isDigestTitle("The Ironbridge Morning: Wednesday"))
		#expect(StoryTextCleaner.isDigestTitle("What happened today"))
		#expect(!StoryTextCleaner.isDigestTitle("Live updates: Quake hits Peru"))
		#expect(!StoryTextCleaner.isDigestTitle("Briefing room clashes over budget"))
		#expect(!StoryTextCleaner.isDigestTitle("Tractor convoy brings morning commute to a standstill"))
	}

	@Test func aDigestOnlyJoinsOnAStrongMatch() throws {
		let strike = makeMember("a", feed: "feed-1", title: "Dockworkers strike shuts Port of Rotterdam terminals", lead: "Container terminals at the Port of Rotterdam stood idle as dockworkers walked out.", hours: 0)
		let digest = makeMember("d", feed: "feed-2", title: "Morning briefing: fires in Victoria, a port strike in Rotterdam", lead: "Bushfires burn in Victoria. Dockworkers strike in Rotterdam. Chipmakers report.", hours: 1)
		let plain = makeMember("p", feed: "feed-3", title: "Fires in Victoria, a port strike in Rotterdam", lead: "Bushfires burn in Victoria. Dockworkers strike in Rotterdam. Chipmakers report.", hours: 1)

		var clusterer = StoryClusterer(configuration: ClusteringConfiguration(joinThreshold: 2, mergeThreshold: 2))
		clusterer.add([strike, digest, plain])
		let digestScore = try #require(clusterer.similarity(between: key("a"), and: key("d")))
		let plainScore = try #require(clusterer.similarity(between: key("a"), and: key("p")))
		#expect(abs(digestScore - plainScore * ClusteringConfiguration.standard.digestFactor) < 1e-9)
	}

	// MARK: - Names

	@Test func acronymsAndInitials() {
		#expect(StoryNames.acronymsAndInitials(in: "The World Health Organization warned on Monday") == ["who"])
		#expect(StoryNames.acronymsAndInitials(in: "WHO warns of bird flu spread") == ["who"])
		#expect(StoryNames.acronymsAndInitials(in: "Officials at the International Monetary Fund agreed") == ["imf"])
		#expect(StoryNames.acronymsAndInitials(in: "a loan from the Bank of England") == ["be"])
		#expect(StoryNames.acronymsAndInitials(in: "US and EU officials met") == ["us", "eu"])
		#expect(StoryNames.acronymsAndInitials(in: "nothing capitalized here").isEmpty)
	}

	@Test func anAcronymLinksToItsFullName() throws {
		let short = makeMember("a", feed: "feed-1", title: "IMF approves loan for Kenya", hours: 0)
		let long = makeMember("b", feed: "feed-2", title: "Kenya wins backing from the International Monetary Fund", hours: 1)
		var clusterer = StoryClusterer()
		clusterer.add([short, long])
		#expect(clusterer.features(for: key("a"))?.entities.contains("imf") == true)
		#expect(clusterer.features(for: key("b"))?.entities.contains("imf") == true)
	}

	@Test func aRareSharedNameRaisesSimilarity() throws {
		let lhs = makeMember("a", feed: "feed-1", title: "Talks resume", lead: "Officials met with Varga in Budapest.", hours: 0)
		let rhs = makeMember("b", feed: "feed-2", title: "Weather improves", lead: "Sunny skies over Budapest, Varga noted.", hours: 1)
		let filler = (0..<20).map { index in
			makeMember("f\(index)", feed: "feed-\(index + 3)", title: "Harvest report number \(index)", lead: "Farmers counted the crop.", hours: 2)
		}

		var withBonus = StoryClusterer(configuration: ClusteringConfiguration(joinThreshold: 2, mergeThreshold: 2))
		withBonus.add([lhs, rhs] + filler)
		var withoutBonus = StoryClusterer(configuration: ClusteringConfiguration(joinThreshold: 2, mergeThreshold: 2, rareEntityBonus: 0))
		withoutBonus.add([lhs, rhs] + filler)

		let boosted = try #require(withBonus.similarity(between: key("a"), and: key("b")))
		let plain = try #require(withoutBonus.similarity(between: key("a"), and: key("b")))
		#expect(boosted > plain)
		#expect(boosted - plain <= ClusteringConfiguration.standard.rareEntityBonus + 1e-9)
	}

	// MARK: - Chaining

	@Test func anArticleMatchingOneMemberButNotTheStoryStaysOut() {
		let fireA = makeMember("a", feed: "feed-1", title: "Grass fire forces evacuation in the hills", lead: "Residents fled as the grass fire spread.", hours: 0)
		let fireB = makeMember("b", feed: "feed-2", title: "Hills grass fire: residents evacuate", lead: "The grass fire spread overnight and residents fled.", hours: 1)
		let bridge = makeMember("c", feed: "feed-3", title: "Power lines down as grass fire spreads", lead: "Crews cut power lines across the city as winds rose.", hours: 2)
		let outage = makeMember("d", feed: "feed-4", title: "City loses power as winds bring down lines", lead: "Crews worked to restore power lines across the city.", hours: 3)

		// With a strict guard, the outage report, which only resembles the
		// bridging article, does not join the fire story.
		let strict = ClusteringConfiguration(mergeThreshold: 2, minimumAverageJoinSimilarity: 0.2)
		var guarded = StoryClusterer(configuration: strict)
		guarded.add([fireA, fireB, bridge, outage])
		#expect(guarded.story(containing: key("d"))?.id != guarded.story(containing: key("a"))?.id)

		let loose = ClusteringConfiguration(mergeThreshold: 2, minimumAverageJoinSimilarity: 0)
		var unguarded = StoryClusterer(configuration: loose)
		unguarded.add([fireA, fireB, bridge, outage])
		#expect(unguarded.story(containing: key("d"))?.id == unguarded.story(containing: key("a"))?.id)
	}

	// MARK: - Boilerplate

	@Test func sharedBoilerplateDoesNotLinkUnrelatedArticles() {
		let lhs = makeMember("a", feed: "feed-1", title: "Council approves new cycle lanes", lead: "By Mara Quint, Staff Writer. The council voted for six new lanes. Subscribe to our newsletter for daily updates.", hours: 0)
		let rhs = makeMember("b", feed: "feed-2", title: "Orchestra names new conductor", lead: "By Leo Hart, Staff Writer. The orchestra picked a conductor from Lyon. Subscribe to our newsletter for daily updates.", hours: 1)
		var clusterer = StoryClusterer()
		clusterer.add([lhs, rhs])
		#expect(clusterer.stories.count == 2)
		#expect((clusterer.similarity(between: key("a"), and: key("b")) ?? 1) < 0.05)
	}

	// MARK: - Stored features

	@Test func featuresFromAnOlderVersionAreRecomputed() throws {
		let member = makeMember("a", feed: "feed-1", title: "WHO warns of bird flu spread", hours: 0)
		let story = try #require(Story(id: "local|a", members: [member]))
		let older = MemberFeatures(embedderIdentifier: TFIDFEmbedder().identifier, vector: nil, entities: [])
		let clusterer = StoryClusterer(restoring: [story], features: [member.id: older])
		let features = try #require(clusterer.features(for: member.id))
		#expect(features.embedderIdentifier == clusterer.featuresIdentifier)
		#expect(features.vector != nil)
		#expect(features.entities.contains("who"))
	}
}
