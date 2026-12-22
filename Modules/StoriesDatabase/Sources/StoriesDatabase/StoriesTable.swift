//
//  StoriesTable.swift
//  StoriesDatabase
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// One row per story: its ID plus values derived from its members, kept so
/// that counts and date queries need no join.
struct StoriesTable: DatabaseTable {

	let name = DatabaseTableName.stories

	func save(_ story: Story, in database: FMDatabase) {
		let row: DatabaseDictionary = [
			DatabaseKey.storyID: story.id,
			DatabaseKey.startDate: story.startDate.timeIntervalSinceReferenceDate,
			DatabaseKey.endDate: story.endDate.timeIntervalSinceReferenceDate,
			DatabaseKey.articleCount: story.members.count,
			DatabaseKey.sourceCount: story.sourceCount
		]
		insertRow(row, insertType: .orReplace, in: database)
	}

	func deleteStories(_ storyIDs: [String], in database: FMDatabase) {
		for chunk in storyIDs.chunked(into: maximumParametersPerStatement) {
			deleteRowsWhere(key: DatabaseKey.storyID, equalsAnyValue: chunk, in: database)
		}
	}

	func deleteStories(endingBefore date: Date, in database: FMDatabase) {
		database.executeUpdate("DELETE FROM \(name) WHERE \(DatabaseKey.endDate) < ?;", withArgumentsIn: [date.timeIntervalSinceReferenceDate])
	}

	func storyIDs(endingBefore date: Date, in database: FMDatabase) -> [String] {
		guard let resultSet = database.executeQuery("SELECT \(DatabaseKey.storyID) FROM \(name) WHERE \(DatabaseKey.endDate) < ?;", withArgumentsIn: [date.timeIntervalSinceReferenceDate]) else {
			return []
		}
		defer {
			resultSet.close()
		}
		var storyIDs = [String]()
		while resultSet.next() {
			if let storyID = resultSet.swiftString(forColumn: DatabaseKey.storyID) {
				storyIDs.append(storyID)
			}
		}
		return storyIDs
	}

	func storyCount(in database: FMDatabase) -> Int {
		numberWithSQLAndParameters("SELECT count(*) FROM \(name);", [], in: database)
	}

	func multiSourceStoryCount(in database: FMDatabase) -> Int {
		numberWithSQLAndParameters("SELECT count(*) FROM \(name) WHERE \(DatabaseKey.sourceCount) > 1;", [], in: database)
	}
}

extension Array {

	/// The array split into consecutive pieces of at most `size` elements.
	func chunked(into size: Int) -> [[Element]] {
		guard size > 0, count > size else {
			return isEmpty ? [] : [self]
		}
		var chunks = [[Element]]()
		var start = 0
		while start < count {
			let end = Swift.min(start + size, count)
			chunks.append(Array(self[start..<end]))
			start = end
		}
		return chunks
	}
}
