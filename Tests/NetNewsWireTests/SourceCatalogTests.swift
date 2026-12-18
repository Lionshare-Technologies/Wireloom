//
//  SourceCatalogTests.swift
//  NetNewsWireTests
//
//  The bundled source catalog (Shared/Stories/SourceCatalog.json), its
//  lookups and URL normalising, and the source picker's model:
//  already-subscribed matching and coverage of the selection.
//  See Technotes/SourceCatalog.md.
//

import Foundation
import Testing
import StoryKit

@testable import NetNewsWire

@MainActor struct SourceCatalogTests {

	// MARK: - The bundled catalog

	@Test func bundledCatalogDecodes() throws {
		let catalog = try bundledCatalog()
		#expect(catalog.version == 1)
		#expect(catalog.sources.count >= 100)
	}

	@Test func everySourceHasExactlyOneDefaultFeed() throws {
		for source in try bundledCatalog().sources {
			#expect(source.feeds.filter(\.isDefault).count == 1, "\(source.id)")
			#expect((1...4).contains(source.feeds.count), "\(source.id)")
		}
	}

	@Test func noDuplicateIDsOrFeedURLs() throws {
		let sources = try bundledCatalog().sources
		let ids = sources.map(\.id)
		#expect(Set(ids).count == ids.count)
		let feedURLs = sources.flatMap { $0.feeds.map { SourceCatalog.normalizedURLString($0.url) } }
		#expect(Set(feedURLs).count == feedURLs.count)
	}

	@Test func everyCategoryIsInTheFixedList() throws {
		// Read the raw JSON too, so a category the enum does not know fails here
		// rather than only emptying the catalog.
		let data = try bundledCatalogData()
		let json = try JSONSerialization.jsonObject(with: data)
		let object = try #require(json as? [String: Any])
		let sources = try #require(object["sources"] as? [[String: Any]])
		let names = Set(SourceCatalogCategory.allCases.map(\.rawValue))
		for source in sources {
			let category = try #require(source["category"] as? String)
			#expect(names.contains(category), "\(category)")
		}
		#expect(SourceCatalogCategory.allCases.map(\.rawValue) == ["National", "World", "Politics", "Business", "Technology", "Science & Health", "Local & Regional", "Opinion & Analysis"])
	}

	@Test func sourcesAreSortedByCategoryThenName() throws {
		let sources = try bundledCatalog().sources
		let order = SourceCatalogCategory.allCases
		for (earlier, later) in zip(sources, sources.dropFirst()) {
			let earlierIndex = try #require(order.firstIndex(of: earlier.category))
			let laterIndex = try #require(order.firstIndex(of: later.category))
			#expect(earlierIndex <= laterIndex, "\(earlier.id) before \(later.id)")
			if earlierIndex == laterIndex {
				#expect(earlier.name.localizedCaseInsensitiveCompare(later.name) != .orderedDescending, "\(earlier.id) before \(later.id)")
			}
		}
	}

	@Test func feedsArePublishersOwnHTTPSAddresses() throws {
		for source in try bundledCatalog().sources {
			for feed in source.feeds {
				let url = try #require(URL(string: feed.url), "\(feed.url)")
				#expect(url.scheme == "https", "\(feed.url)")
				let host = try #require(url.host()).lowercased()
				#expect(!host.hasSuffix("openrss.org"), "\(feed.url)")
				#expect(!host.hasSuffix("rss.app"), "\(feed.url)")
				#expect(!host.hasSuffix("news.google.com"), "\(feed.url)")
			}
		}
	}

	@Test func leanComesFromTheLeanTableByDomain() throws {
		let catalog = try bundledCatalog()
		let suggestions = try #require(SourceLeanSuggestions.bundled())
		let model = SourceSelectionModel(catalog: catalog, suggestions: suggestions, existing: SourceExistingSubscriptions.none)
		let nyt = try #require(model.items.first { $0.source.domain == "nytimes.com" })
		#expect(nyt.suggestedLean == .leanLeft)
		let bbc = try #require(model.items.first { $0.source.domain == "bbc.com" })
		#expect(bbc.suggestedLean == .center)
	}

	// MARK: - Lookup and URLs

	@Test func lookupByDomainAndFeedURL() {
		let catalog = fixtureCatalog()
		#expect(catalog.source(forDomain: "www.left-one.example")?.id == "left-one")
		#expect(catalog.source(forDomain: "feeds.left-one.example")?.id == "left-one")
		#expect(catalog.source(forDomain: "example") == nil)
		#expect(catalog.source(forFeedURL: "http://WWW.left-one.example/feed")?.id == "left-one")
		#expect(catalog.source(forFeedURL: "https://left-one.example/world/feed/")?.id == "left-one")
		#expect(catalog.source(forFeedURL: "https://left-one.example/other") == nil)
	}

	@Test func normalizedURLStrings() {
		#expect(SourceCatalog.normalizedURLString("HTTP://www.Example.com/feed/") == "example.com/feed")
		#expect(SourceCatalog.normalizedURLString("https://example.com/feed") == "example.com/feed")
		#expect(SourceCatalog.normalizedURLString("https://example.com/feed#top") == "example.com/feed")
		#expect(SourceCatalog.normalizedURLString("https://example.com/rss?id=1") == "example.com/rss?id=1")
		#expect(SourceCatalog.normalizedURLString("https://example.com/rss?id=1") != SourceCatalog.normalizedURLString("https://example.com/rss?id=2"))
		#expect(SourceCatalog.normalizedURLString("https://example.com/Feed") != SourceCatalog.normalizedURLString("https://example.com/feed"))
		#expect(SourceCatalog.host("news.example.com", isWithinDomain: "example.com"))
		#expect(SourceCatalog.host("www.example.com", isWithinDomain: "example.com"))
		#expect(!SourceCatalog.host("notexample.com", isWithinDomain: "example.com"))
	}

	// MARK: - Already subscribed

	@Test func alreadySubscribedByFeedURLAfterNormalising() {
		let existing = SourceExistingSubscriptions(feedURLs: ["http://www.left-one.example/feed/"], homePageURLs: [], leanLabelsBySourceID: [:])
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: existing)
		#expect(model.item(withID: "left-one")?.isAlreadySubscribed == true)
		#expect(model.item(withID: "left-two")?.isAlreadySubscribed == false)
	}

	@Test func alreadySubscribedByHomePageDomain() {
		let existing = SourceExistingSubscriptions(feedURLs: ["https://feeds.elsewhere.example/x"], homePageURLs: ["https://www.center-one.example/section/"], leanLabelsBySourceID: [:])
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: existing)
		#expect(model.item(withID: "center-one")?.isAlreadySubscribed == true)
		#expect(model.item(withID: "center-two")?.isAlreadySubscribed == false)
	}

	@Test func alreadySubscribedSourcesCannotBeSelected() throws {
		let existing = SourceExistingSubscriptions(feedURLs: ["https://left-one.example/feed"], homePageURLs: [], leanLabelsBySourceID: [:])
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: existing)
		let item = try #require(model.item(withID: "left-one"))
		model.setSelected(true, for: item)
		#expect(model.selectedCount == 0)
		let world = try #require(item.otherFeeds.first)
		model.setSelected(true, feed: world, of: item)
		#expect(model.selectedCount == 0)
	}

	// MARK: - Selection

	@Test func selectingASourceSelectsItsDefaultFeed() throws {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		let item = try #require(model.item(withID: "left-one"))
		model.toggleSelection(of: item)
		#expect(model.selectedFeedURLs == ["https://left-one.example/feed"])
		let world = try #require(item.otherFeeds.first)
		model.toggleSelection(of: world, of: item)
		#expect(model.selectedCount == 2)
		#expect(model.selectedSourceCount == 1)
		model.toggleSelection(of: item)
		#expect(model.selectedCount == 0)
	}

	@Test func searchMatchesNameAndDomain() {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		model.searchText = "right one"
		#expect(model.categories.flatMap(\.items).map(\.id) == ["lean-right-one", "right-one"])
		model.searchText = "center-two.example"
		#expect(model.categories.flatMap(\.items).map(\.id) == ["center-two"])
		model.searchText = ""
		model.countryFilter = "GB"
		#expect(model.categories.flatMap(\.items).map(\.id) == ["center-two"])
	}

	// MARK: - Filters

	@Test func categoryFilter() {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		model.categoryFilter = .world
		#expect(model.categories.map(\.category) == [.world])
		#expect(shownIDs(model) == ["left-two", "left-three", "center-two", "lean-right-full", "right-three"])
	}

	@Test func sideFilter() {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		model.sideFilter = .left
		#expect(shownIDs(model) == ["left-one", "lean-left-one", "left-two", "left-three", "lean-left-business"])
		model.sideFilter = .center
		#expect(shownIDs(model) == ["center-one", "center-three", "center-two"])
		model.sideFilter = .right
		#expect(shownIDs(model) == ["lean-right-one", "right-one", "right-two", "lean-right-full", "right-three"])
		model.sideFilter = .unlabelled
		#expect(shownIDs(model) == ["unlabelled"])
		model.sideFilter = .all
		#expect(shownIDs(model).count == model.items.count)
	}

	@Test func textLevelFilter() {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		model.textLevelFilter = .full
		#expect(shownIDs(model) == ["unlabelled", "lean-right-full", "lean-left-business"])
		model.textLevelFilter = .partial
		#expect(shownIDs(model) == ["center-two"])
		model.textLevelFilter = .excerpt
		#expect(!shownIDs(model).contains("center-two"))
		#expect(!shownIDs(model).contains("unlabelled"))
		#expect(shownIDs(model).contains("left-one"))
	}

	@Test func filtersCombineWithEachOtherAndSearch() {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		model.sideFilter = .left
		model.textLevelFilter = .full
		#expect(shownIDs(model) == ["lean-left-business"])
		model.clearFilters()

		model.categoryFilter = .world
		model.sideFilter = .right
		model.textLevelFilter = .full
		#expect(shownIDs(model) == ["lean-right-full"])
		model.clearFilters()

		// Search looks in every category only with All; otherwise in the chosen one.
		model.searchText = "right one"
		#expect(shownIDs(model) == ["lean-right-one", "right-one"])
		model.categoryFilter = .world
		#expect(shownIDs(model).isEmpty)
		model.categoryFilter = nil
		model.searchText = "one"
		model.sideFilter = .right
		#expect(shownIDs(model) == ["lean-right-one", "right-one"])
	}

	@Test func hasActiveFiltersAndClearFilters() {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		#expect(!model.hasActiveFilters)
		model.searchText = "  "
		#expect(!model.hasActiveFilters)
		model.searchText = "one"
		#expect(model.hasActiveFilters)
		model.searchText = ""
		model.categoryFilter = .business
		#expect(model.hasActiveFilters)
		model.categoryFilter = nil
		model.sideFilter = .unlabelled
		#expect(model.hasActiveFilters)
		model.sideFilter = .all
		model.textLevelFilter = .excerpt
		#expect(model.hasActiveFilters)

		model.categoryFilter = .world
		model.sideFilter = .center
		model.searchText = "center"
		model.clearFilters()
		#expect(!model.hasActiveFilters)
		#expect(model.categoryFilter == nil)
		#expect(model.sideFilter == .all)
		#expect(model.textLevelFilter == .any)
		#expect(model.searchText.isEmpty)
	}

	@Test func filtersNeverChangeTheSelection() throws {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		let leftOne = try #require(model.item(withID: "left-one"))
		let world = try #require(leftOne.otherFeeds.first)
		model.setSelected(true, for: leftOne)
		model.setSelected(true, feed: world, of: leftOne)
		let rightOne = try #require(model.item(withID: "right-one"))
		model.setSelected(true, for: rightOne)
		let selected = model.selectedFeedURLs
		let readiness = model.readiness

		// Filters that hide every selected source.
		model.categoryFilter = .business
		model.sideFilter = .center
		model.textLevelFilter = .partial
		model.searchText = "nothing matches this"
		#expect(shownIDs(model).isEmpty)
		#expect(model.selectedFeedURLs == selected)
		#expect(model.selectedCount == 3)
		#expect(model.selectedSourceCount == 2)
		#expect(model.readiness == readiness)

		model.clearFilters()
		#expect(model.selectedFeedURLs == selected)
		#expect(model.selectedCount == 3)
	}

	@Test func filterNames() {
		#expect(SourceSideFilter.allCases.map(\.name) == ["All Leans", "Left", "Center", "Right", "Unlabelled"])
		#expect(SourceTextLevelFilter.allCases.map(\.name) == ["Any Length", "Full text", "Partial text", "Short excerpts"])
		#expect(SourceCatalogStrings.sideFilterButtonTitle(.left) == "Lean: Left")
		#expect(SourceCatalogStrings.sideFilterButtonTitle(.all) == "Lean: All Leans")
		#expect(SourceCatalogStrings.textLevelFilterButtonTitle(.full) == "Feed Text: Full text")
		#expect(SourceCatalogStrings.textLevelFilterButtonTitle(.any) == "Feed Text: Any Length")
	}

	// MARK: - Coverage

	@Test func coverageCountsExistingFeedsAndTheSelection() throws {
		let existingLabels = [
			"https://mine.example/a": LeanLabel(axisID: LeanAxis.political5ID, positionID: "left"),
			"https://mine.example/b": LeanLabel(axisID: LeanAxis.political5ID, positionID: "lean-left")
		]
		let existing = SourceExistingSubscriptions(feedURLs: ["https://mine.example/a", "https://mine.example/b", "https://mine.example/c"], homePageURLs: [], leanLabelsBySourceID: existingLabels)
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: existing)
		#expect(!model.meetsCoverageGapMinimum)
		#expect(model.coverageOfSelection.count(for: .left) == 2)
		#expect(model.coverageOfSelection.unlabelledCount == 1)

		let rightOne = try #require(model.item(withID: "right-one"))
		let rightTwo = try #require(model.item(withID: "right-two"))
		model.setSelected(true, for: rightOne)
		#expect(!model.meetsCoverageGapMinimum)
		model.setSelected(true, for: rightTwo)
		#expect(model.meetsCoverageGapMinimum)
		#expect(model.coverageCount(at: .right) == 2)
	}

	// MARK: - Readiness

	@Test func readinessRule() {
		#expect(SourceSelectionReadiness.minimumSourcesForStories == 2)
		#expect(SourceSelectionReadiness(sourceCount: 0, meetsCoverageGapMinimum: false) == .notEnoughForStories)
		#expect(SourceSelectionReadiness(sourceCount: 1, meetsCoverageGapMinimum: false) == .notEnoughForStories)
		#expect(SourceSelectionReadiness(sourceCount: 1, meetsCoverageGapMinimum: true) == .notEnoughForStories)
		#expect(SourceSelectionReadiness(sourceCount: 2, meetsCoverageGapMinimum: false) == .storiesOnly)
		#expect(SourceSelectionReadiness(sourceCount: 4, meetsCoverageGapMinimum: true) == .storiesAndCoverageGaps)
	}

	@Test func readinessCountsSourcesNotFeeds() throws {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		#expect(model.readiness == .notEnoughForStories)
		#expect(model.statusText == "Add 2 sources to start seeing Stories.")

		// Two feeds of one outlet are one source.
		let leftOne = try #require(model.item(withID: "left-one"))
		model.setSelected(true, for: leftOne)
		let world = try #require(leftOne.otherFeeds.first)
		model.setSelected(true, feed: world, of: leftOne)
		#expect(model.selectedCount == 2)
		#expect(model.readinessSourceCount == 1)
		#expect(model.readiness == .notEnoughForStories)
		#expect(model.statusText == "Add 1 more source to start seeing Stories.")

		let rightOne = try #require(model.item(withID: "right-one"))
		model.setSelected(true, for: rightOne)
		#expect(model.readinessSourceCount == 2)
		#expect(model.readiness == .storiesOnly)
		let mix = model.coverageOfSelection
		#expect(model.statusText == SourceCatalogStrings.coverageGapsHint(leftNeeded: mix.feedsNeeded(on: .left), centerNeeded: mix.feedsNeeded(on: .center), rightNeeded: mix.feedsNeeded(on: .right)))
	}

	@Test func readinessCountsFollowedFeeds() {
		// Two followed feeds outside the catalog are two sources.
		let outside = SourceExistingSubscriptions(feedURLs: ["https://a.example.org/feed", "https://b.example.org/feed"], homePageURLs: [], leanLabelsBySourceID: [:])
		let outsideModel = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: outside)
		#expect(outsideModel.readinessSourceCount == 2)
		#expect(outsideModel.readiness == .storiesOnly)

		// A catalog outlet's feed, and another feed whose home page is on its domain, are one source.
		let sameOutlet = SourceExistingSubscriptions(feedURLs: ["https://left-one.example/feed", "https://feeds.elsewhere.example/x"], homePageURLs: [], leanLabelsBySourceID: [:], homePageURLsBySourceID: ["https://feeds.elsewhere.example/x": "https://www.left-one.example/"])
		let sameOutletModel = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: sameOutlet)
		#expect(sameOutletModel.readinessSourceCount == 1)
		#expect(sameOutletModel.readiness == .notEnoughForStories)
		#expect(sameOutletModel.statusText == "Add 1 more source to start seeing Stories.")
	}

	@Test func readinessWithCoverageGaps() throws {
		let model = SourceSelectionModel(catalog: fixtureCatalog(), suggestions: fixtureSuggestions(), existing: SourceExistingSubscriptions.none)
		for id in ["left-one", "left-two", "right-one", "right-two"] {
			let item = try #require(model.item(withID: id))
			model.setSelected(true, for: item)
		}
		#expect(model.meetsCoverageGapMinimum)
		#expect(model.readiness == .storiesAndCoverageGaps)
		#expect(model.statusText == "Enough for Stories and Coverage Gaps.")
	}
}

// MARK: - Fixtures

private extension SourceCatalogTests {

	/// The IDs the list shows, in order.
	func shownIDs(_ model: SourceSelectionModel) -> [String] {
		model.categories.flatMap(\.items).map(\.id)
	}

	func bundledCatalogData() throws -> Data {
		let url = try #require(Bundle.main.url(forResource: SourceCatalog.resourceName, withExtension: "json"))
		return try Data(contentsOf: url)
	}

	func bundledCatalog() throws -> SourceCatalog {
		try SourceCatalog(data: bundledCatalogData())
	}

	func fixtureSource(_ id: String, _ name: String, _ category: SourceCatalogCategory, level: SourceTextLevel = .excerpt, country: String = "US", extraFeed: Bool = false) -> SourceCatalogSource {
		var feeds = [SourceCatalogFeed(title: "Top Stories", url: "https://\(id).example/feed", isDefault: true, textLevel: level)]
		if extraFeed {
			feeds.append(SourceCatalogFeed(title: "World", url: "https://\(id).example/world/feed", isDefault: false, textLevel: .excerpt))
		}
		return SourceCatalogSource(id: id, name: name, homePageURL: "https://www.\(id).example", domain: "\(id).example", category: category, country: country, language: "en", feeds: feeds)
	}

	func fixtureCatalog() -> SourceCatalog {
		SourceCatalog(version: 1, generated: "2026-12-14", sources: [
			fixtureSource("left-one", "Left One", .national, extraFeed: true),
			fixtureSource("left-two", "Left Two", .world),
			fixtureSource("left-three", "Left Three", .world),
			fixtureSource("lean-left-one", "Lean Left One", .national),
			fixtureSource("lean-left-business", "Lean Left Business", .business, level: .full),
			fixtureSource("center-one", "Center One", .national),
			fixtureSource("center-two", "Center Two", .world, level: .partial, country: "GB"),
			fixtureSource("center-three", "Center Three", .national),
			fixtureSource("lean-right-one", "Lean Right One", .national),
			fixtureSource("lean-right-full", "Lean Right Full", .world, level: .full),
			fixtureSource("right-one", "Right One", .national),
			fixtureSource("right-two", "Right Two", .national),
			fixtureSource("right-three", "Right Three", .world),
			fixtureSource("unlabelled", "Unlabelled", .national, level: .full)
		])
	}

	func fixtureSuggestions() -> SourceLeanSuggestions? {
		let json = """
		{ "version": 1, "axis": "political-5", "sources": {
			"left-one.example": { "name": "Left One", "position": "left" },
			"left-two.example": { "name": "Left Two", "position": "left" },
			"left-three.example": { "name": "Left Three", "position": "left" },
			"lean-left-one.example": { "name": "Lean Left One", "position": "lean-left" },
			"lean-left-business.example": { "name": "Lean Left Business", "position": "lean-left" },
			"center-one.example": { "name": "Center One", "position": "center" },
			"center-two.example": { "name": "Center Two", "position": "center" },
			"center-three.example": { "name": "Center Three", "position": "center" },
			"lean-right-one.example": { "name": "Lean Right One", "position": "lean-right" },
			"lean-right-full.example": { "name": "Lean Right Full", "position": "lean-right" },
			"right-one.example": { "name": "Right One", "position": "right" },
			"right-two.example": { "name": "Right Two", "position": "right" },
			"right-three.example": { "name": "Right Three", "position": "right" }
		} }
		"""
		return try? SourceLeanSuggestions(data: Data(json.utf8))
	}
}
