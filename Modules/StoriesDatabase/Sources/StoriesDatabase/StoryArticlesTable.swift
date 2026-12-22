//
//  StoryArticlesTable.swift
//  StoriesDatabase
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// Story membership: one row per article, holding everything a `StoryMember`
/// needs, so stories can be rebuilt without reading the articles databases.
/// An article belongs to at most one story.
struct StoryArticlesTable: DatabaseTable {

	let name = DatabaseTableName.storyArticles

	/// Writes every member of `story`. Rows for articles that have left the
	/// story are not touched; delete them first with `deleteMembers(ofStories:in:)`.
	func save(_ story: Story, in database: FMDatabase) {
		let rows = story.members.map { rowDictionary(for: $0, storyID: story.id) }
		insertRows(rows, insertType: .orReplace, in: database)
	}

	func deleteMembers(ofStories storyIDs: [String], in database: FMDatabase) {
		for chunk in storyIDs.chunked(into: maximumParametersPerStatement) {
			deleteRowsWhere(key: DatabaseKey.storyID, equalsAnyValue: chunk, in: database)
		}
	}

	func deleteArticles(_ articleKeys: [ArticleKey], in database: FMDatabase) {
		let sql = "DELETE FROM \(name) WHERE \(DatabaseKey.accountID) = ? AND \(DatabaseKey.articleID) = ?;"
		for articleKey in articleKeys {
			database.executeUpdate(sql, withArgumentsIn: [articleKey.accountID, articleKey.articleID])
		}
	}

	func deleteMembers(ofStoriesEndingBefore date: Date, in database: FMDatabase) {
		let sql = "DELETE FROM \(name) WHERE \(DatabaseKey.storyID) IN (SELECT \(DatabaseKey.storyID) FROM \(DatabaseTableName.stories) WHERE \(DatabaseKey.endDate) < ?);"
		database.executeUpdate(sql, withArgumentsIn: [date.timeIntervalSinceReferenceDate])
	}

	/// Stories whose newest member is on or after `date`, rebuilt from their members.
	func fetchStories(endingOnOrAfter date: Date, in database: FMDatabase) -> [Story] {
		let sql = "SELECT a.* FROM \(name) a JOIN \(DatabaseTableName.stories) s ON a.\(DatabaseKey.storyID) = s.\(DatabaseKey.storyID) WHERE s.\(DatabaseKey.endDate) >= ?;"
		var membersByStoryID = [String: [StoryMember]]()
		addMembers(sql: sql, arguments: [date.timeIntervalSinceReferenceDate], to: &membersByStoryID, in: database)
		return stories(from: membersByStoryID)
	}

	/// The stories with these IDs, rebuilt from their members, whatever their dates.
	func fetchStories(withIDs storyIDs: [String], in database: FMDatabase) -> [Story] {
		var membersByStoryID = [String: [StoryMember]]()
		for chunk in storyIDs.chunked(into: maximumParametersPerStatement) {
			let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ", ")
			let sql = "SELECT * FROM \(name) WHERE \(DatabaseKey.storyID) IN (\(placeholders));"
			addMembers(sql: sql, arguments: chunk, to: &membersByStoryID, in: database)
		}
		return stories(from: membersByStoryID)
	}

	func articleCount(in database: FMDatabase) -> Int {
		numberWithSQLAndParameters("SELECT count(*) FROM \(name);", [], in: database)
	}
}

private extension StoryArticlesTable {

	func addMembers(sql: String, arguments: [Any], to membersByStoryID: inout [String: [StoryMember]], in database: FMDatabase) {
		guard let resultSet = database.executeQuery(sql, withArgumentsIn: arguments) else {
			return
		}
		defer {
			resultSet.close()
		}
		while resultSet.next() {
			guard let storyID = resultSet.swiftString(forColumn: DatabaseKey.storyID), let storyMember = member(from: resultSet) else {
				continue
			}
			membersByStoryID[storyID, default: []].append(storyMember)
		}
	}

	func stories(from membersByStoryID: [String: [StoryMember]]) -> [Story] {
		var stories = [Story]()
		stories.reserveCapacity(membersByStoryID.count)
		for (storyID, members) in membersByStoryID {
			if let story = Story(id: storyID, members: members) {
				stories.append(story)
			}
		}
		return stories
	}

	func rowDictionary(for member: StoryMember, storyID: String) -> DatabaseDictionary {
		var row: DatabaseDictionary = [
			DatabaseKey.accountID: member.accountID,
			DatabaseKey.articleID: member.articleID,
			DatabaseKey.storyID: storyID,
			DatabaseKey.feedID: member.feedID,
			DatabaseKey.title: member.title,
			DatabaseKey.leadText: member.leadText,
			DatabaseKey.articleDate: member.date.timeIntervalSinceReferenceDate
		]
		if let language = member.language {
			row[DatabaseKey.language] = language
		}
		return row
	}

	func member(from row: FMResultSet) -> StoryMember? {
		guard let accountID = row.swiftString(forColumn: DatabaseKey.accountID),
			  let articleID = row.swiftString(forColumn: DatabaseKey.articleID),
			  let feedID = row.swiftString(forColumn: DatabaseKey.feedID) else {
			return nil
		}
		let title = row.swiftString(forColumn: DatabaseKey.title) ?? ""
		let leadText = row.swiftString(forColumn: DatabaseKey.leadText) ?? ""
		let language = row.swiftString(forColumn: DatabaseKey.language)
		let date = Date(timeIntervalSinceReferenceDate: row.double(forColumn: DatabaseKey.articleDate))
		return StoryMember(accountID: accountID, articleID: articleID, feedID: feedID, title: title, leadText: leadText, language: language, date: date)
	}
}
