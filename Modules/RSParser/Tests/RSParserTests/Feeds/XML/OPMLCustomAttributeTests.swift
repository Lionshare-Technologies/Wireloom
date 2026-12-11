//
//  OPMLCustomAttributeTests.swift
//  RSParser
//
//  Wireloom writes a feed's lean label as custom outline attributes
//  (wireloom_leanAxis, wireloom_leanPosition, wireloom_leanSource). The parser
//  must keep them, and they must not change how the feed itself is read.
//

import Foundation
import Testing
import RSParser

@Suite struct OPMLCustomAttributeTests {

	private let opml = """
	<?xml version="1.0" encoding="UTF-8"?>
	<opml version="1.1">
	<head><title>Feeds</title></head>
	<body>
	<outline text="Example" title="Example" description="" type="rss" version="RSS" htmlUrl="https://example.com/" xmlUrl="https://example.com/feed.xml" wireloom_leanAxis="political-5" wireloom_leanPosition="lean-left" wireloom_leanSource="user"/>
	<outline text="Plain" title="Plain" type="rss" xmlUrl="https://plain.example.com/feed.xml"/>
	</body>
	</opml>
	"""

	@Test func customAttributesAreKept() throws {
		let items = try parse()
		let attributes = try #require(items.first?.attributes)
		#expect(attributes["wireloom_leanAxis"] == "political-5")
		#expect(attributes["wireloom_leanPosition"] == "lean-left")
		#expect(attributes["wireloom_leanSource"] == "user")
	}

	@Test func customAttributesDoNotChangeTheFeed() throws {
		let items = try parse()
		#expect(items.count == 2)

		let labelled = try #require(items.first?.feedSpecifier)
		#expect(labelled.feedURL == "https://example.com/feed.xml")
		#expect(labelled.homePageURL == "https://example.com/")
		#expect(labelled.title == "Example")
		#expect(items.first?.isFolder == false)

		let plain = try #require(items.last?.feedSpecifier)
		#expect(plain.feedURL == "https://plain.example.com/feed.xml")
		#expect(items.last?.attributes?["wireloom_leanAxis"] == nil)
	}

	private func parse() throws -> [OPMLItem] {
		let data = try #require(opml.data(using: .utf8))
		let document = try OPMLParser.parseOPML(with: ParserData(url: "https://example.com/feeds.opml", data: data))
		return try #require(document.children)
	}
}
