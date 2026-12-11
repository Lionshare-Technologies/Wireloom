//
//  FeedLeanLabelTests.swift
//  AccountTests
//
//  Wireloom: lean label storage, OPML export and import.
//

import Foundation
import Testing
import RSParser
@testable import Account

@MainActor struct FeedLeanLabelTests {

	private let accountManager = TestAccountManager()

	// MARK: - Storage

	@Test func leanColumnsRoundTripThroughTheDatabase() {
		let database = FeedSettingsDatabase(databasePath: ":memory:")
		let feedURL = "https://example.com/feed.xml"
		database.ensureFeedExists(feedURL, feedID: feedURL)

		#expect(database.allRows()[feedURL]?.leanAxisID == nil)

		database.setLean(axisID: "political-5", positionID: "lean-left", source: "user", for: feedURL)
		let row = database.allRows()[feedURL]
		#expect(row?.leanAxisID == "political-5")
		#expect(row?.leanPositionID == "lean-left")
		#expect(row?.leanSource == "user")

		database.setLean(axisID: nil, positionID: nil, source: nil, for: feedURL)
		let clearedRow = database.allRows()[feedURL]
		#expect(clearedRow?.leanAxisID == nil)
		#expect(clearedRow?.leanPositionID == nil)
		#expect(clearedRow?.leanSource == nil)
	}

	@Test func settingsLoadedFromARowKeepTheLabel() throws {
		let database = FeedSettingsDatabase(databasePath: ":memory:")
		let feedURL = "https://example.com/feed.xml"
		database.ensureFeedExists(feedURL, feedID: feedURL)
		database.setLean(axisID: "political-5", positionID: "center", source: "suggested", for: feedURL)

		let row = try #require(database.allRows()[feedURL])
		let settings = FeedSettings(feedURL: feedURL, row: row, database: database)
		#expect(settings.leanAxisID == "political-5")
		#expect(settings.leanPositionID == "center")
		#expect(settings.leanSource == "suggested")
	}

	@Test func feedLeanLabelIsStoredAndCleared() throws {
		let account = accountManager.createAccount(type: .onMyMac)
		defer {
			accountManager.deleteAccount(account)
		}
		account.loadOPMLItems(try opmlItems(), isManualImport: false)
		let feed = try #require(account.flattenedFeeds().first)

		#expect(feed.leanLabel == nil)
		#expect(feed.acceptsSuggestedLeanLabel)

		let label = FeedLeanLabel(axisID: "political-5", positionID: "lean-right", source: .user)
		feed.leanLabel = label
		#expect(feed.leanLabel == label)
		#expect(!feed.acceptsSuggestedLeanLabel)

		feed.removeLeanLabelByUser()
		#expect(feed.leanLabel == nil)
		#expect(feed.isLeanLabelRemovedByUser)
		#expect(!feed.acceptsSuggestedLeanLabel, "A label the user removed is not suggested again.")

		feed.leanLabel = FeedLeanLabel(axisID: "political-5", positionID: "center", source: .suggested)
		#expect(feed.acceptsSuggestedLeanLabel)
		#expect(!feed.isLeanLabelRemovedByUser)
	}

	// MARK: - OPML

	@Test func opmlCarriesTheLabelAndOtherAttributesAreUnchanged() throws {
		let account = accountManager.createAccount(type: .onMyMac)
		defer {
			accountManager.deleteAccount(account)
		}
		account.loadOPMLItems(try opmlItems(), isManualImport: false)
		let feed = try #require(account.flattenedFeeds().first)
		feed.leanLabel = FeedLeanLabel(axisID: "political-5", positionID: "lean-left", source: .suggested)

		let outline = feed.OPMLString(indentLevel: 0)
		#expect(outline.contains("wireloom_leanAxis=\"political-5\""))
		#expect(outline.contains("wireloom_leanPosition=\"lean-left\""))
		#expect(outline.contains("wireloom_leanSource=\"suggested\""))

		let items = try parseOPML(body: outline)
		let item = try #require(items.first)
		#expect(item.feedSpecifier?.feedURL == "https://example.com/feed.xml")
		#expect(item.feedSpecifier?.title == "Feed One")
		#expect(FeedLeanOPMLAttribute.label(from: item.attributes) == feed.leanLabel)
	}

	@Test func feedsWithoutALabelWriteNoLeanAttributes() throws {
		let account = accountManager.createAccount(type: .onMyMac)
		defer {
			accountManager.deleteAccount(account)
		}
		account.loadOPMLItems(try opmlItems(), isManualImport: false)
		let feed = try #require(account.flattenedFeeds().first)

		#expect(!feed.OPMLString(indentLevel: 0).contains("wireloom_"))
	}

	@Test func labelsAreReadFromFoldersAndMissingSourceMeansUser() throws {
		let body = """
		<outline text="News" title="News">
		<outline text="A" xmlUrl="https://a.example.com/feed" wireloom_leanAxis="political-5" wireloom_leanPosition="right"/>
		</outline>
		<outline text="B" xmlUrl="https://b.example.com/feed" wireloom_leanAxis="political-5" wireloom_leanPosition="center" wireloom_leanSource="suggested"/>
		<outline text="C" xmlUrl="https://c.example.com/feed" wireloom_leanAxis="political-5"/>
		"""
		let labels = FeedLeanOPMLAttribute.labelsByFeedURL(in: try parseOPML(body: body))

		#expect(labels.count == 2)
		#expect(labels["https://a.example.com/feed"] == FeedLeanLabel(axisID: "political-5", positionID: "right", source: .user))
		#expect(labels["https://b.example.com/feed"] == FeedLeanLabel(axisID: "political-5", positionID: "center", source: .suggested))
	}

	@Test func importedLabelsRespectTheUsersChoices() throws {
		let account = accountManager.createAccount(type: .onMyMac)
		defer {
			accountManager.deleteAccount(account)
		}
		let body = """
		<outline text="A" xmlUrl="https://a.example.com/feed"/>
		<outline text="B" xmlUrl="https://b.example.com/feed"/>
		<outline text="C" xmlUrl="https://c.example.com/feed"/>
		<outline text="D" xmlUrl="https://d.example.com/feed"/>
		"""
		account.loadOPMLItems(try parseOPML(body: body), isManualImport: true)
		let feedA = try #require(account.existingFeed(withURL: "https://a.example.com/feed"))
		let feedB = try #require(account.existingFeed(withURL: "https://b.example.com/feed"))
		let feedC = try #require(account.existingFeed(withURL: "https://c.example.com/feed"))
		let feedD = try #require(account.existingFeed(withURL: "https://d.example.com/feed"))

		let usersLabel = FeedLeanLabel(axisID: "political-5", positionID: "left", source: .user)
		feedA.leanLabel = usersLabel
		feedB.leanLabel = FeedLeanLabel(axisID: "political-5", positionID: "left", source: .suggested)
		feedC.removeLeanLabelByUser()

		let importedSuggestion = FeedLeanLabel(axisID: "political-5", positionID: "center", source: .suggested)
		let importedChoice = FeedLeanLabel(axisID: "political-5", positionID: "lean-right", source: .user)
		account.applyImportedLeanLabels([
			"https://a.example.com/feed": importedSuggestion,
			"https://b.example.com/feed": importedSuggestion,
			"https://c.example.com/feed": importedSuggestion,
			// A sync service may report the URL with another scheme or a trailing slash.
			"http://d.example.com/feed/": importedChoice
		])

		#expect(feedA.leanLabel == usersLabel, "A suggestion never replaces the user's label.")
		#expect(feedB.leanLabel == importedSuggestion)
		#expect(feedC.leanLabel == nil, "A suggestion never brings back a label the user removed.")
		#expect(feedD.leanLabel == importedChoice)

		account.applyImportedLeanLabels(["https://a.example.com/feed": importedChoice])
		#expect(feedA.leanLabel == importedChoice, "An imported user label is the user's choice too.")
	}

	@Test func matchingKeyIgnoresSchemeWWWAndTrailingSlash() {
		let key = FeedLeanOPMLAttribute.matchingKey(forFeedURL: "https://www.Example.com/feed/")
		#expect(key == "example.com/feed")
		#expect(FeedLeanOPMLAttribute.matchingKey(forFeedURL: "http://example.com/feed") == key)
	}

	// MARK: - Helpers

	private func opmlItems() throws -> [OPMLItem] {
		try parseOPML(body: "<outline text=\"Feed One\" title=\"Feed One\" type=\"rss\" version=\"RSS\" htmlUrl=\"https://example.com/\" xmlUrl=\"https://example.com/feed.xml\"/>")
	}

	private func parseOPML(body: String) throws -> [OPMLItem] {
		let opml = """
		<?xml version="1.0" encoding="UTF-8"?>
		<opml version="1.1">
		<body>
		\(body)
		</body>
		</opml>
		"""
		let data = try #require(opml.data(using: .utf8))
		let parserData = ParserData(url: "https://example.com/subscriptions.opml", data: data)
		let document = try OPMLParser.parseOPML(with: parserData)
		return try #require(document.children)
	}
}
