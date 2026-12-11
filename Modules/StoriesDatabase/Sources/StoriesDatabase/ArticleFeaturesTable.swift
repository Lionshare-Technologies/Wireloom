//
//  ArticleFeaturesTable.swift
//  StoriesDatabase
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// The features (vector and entities) StoryKit computed for each article,
/// stored as a binary property list so they need not be recomputed after
/// relaunch. Only articles in stories that can still grow need them.
struct ArticleFeaturesTable: DatabaseTable {

	let name = DatabaseTableName.articleFeatures

	func save(_ featuresByArticle: [ArticleKey: MemberFeatures], in database: FMDatabase) {
		guard !featuresByArticle.isEmpty else {
			return
		}
		let encoder = PropertyListEncoder()
		encoder.outputFormat = .binary

		for (articleKey, features) in featuresByArticle {
			guard let data = try? encoder.encode(features) else {
				continue
			}
			let row: DatabaseDictionary = [
				DatabaseKey.accountID: articleKey.accountID,
				DatabaseKey.articleID: articleKey.articleID,
				DatabaseKey.embedderIdentifier: features.embedderIdentifier,
				DatabaseKey.features: data
			]
			insertRow(row, insertType: .orReplace, in: database)
		}
	}

	/// Features of the members of stories whose newest member is on or after `date`.
	func fetchFeatures(forStoriesEndingOnOrAfter date: Date, in database: FMDatabase) -> [ArticleKey: MemberFeatures] {
		let sql = """
		SELECT f.\(DatabaseKey.accountID), f.\(DatabaseKey.articleID), f.\(DatabaseKey.features) FROM \(name) f \
		JOIN \(DatabaseTableName.storyArticles) a ON f.\(DatabaseKey.accountID) = a.\(DatabaseKey.accountID) AND f.\(DatabaseKey.articleID) = a.\(DatabaseKey.articleID) \
		JOIN \(DatabaseTableName.stories) s ON a.\(DatabaseKey.storyID) = s.\(DatabaseKey.storyID) \
		WHERE s.\(DatabaseKey.endDate) >= ?;
		"""
		guard let resultSet = database.executeQuery(sql, withArgumentsIn: [date.timeIntervalSinceReferenceDate]) else {
			return [:]
		}
		defer {
			resultSet.close()
		}

		let decoder = PropertyListDecoder()
		var featuresByArticle = [ArticleKey: MemberFeatures]()
		while resultSet.next() {
			guard let accountID = resultSet.swiftString(forColumn: DatabaseKey.accountID),
				  let articleID = resultSet.swiftString(forColumn: DatabaseKey.articleID),
				  let data = resultSet.data(forColumn: DatabaseKey.features),
				  let features = try? decoder.decode(MemberFeatures.self, from: data) else {
				continue
			}
			featuresByArticle[ArticleKey(accountID: accountID, articleID: articleID)] = features
		}
		return featuresByArticle
	}

	func deleteFeatures(_ articleKeys: [ArticleKey], in database: FMDatabase) {
		let sql = "DELETE FROM \(name) WHERE \(DatabaseKey.accountID) = ? AND \(DatabaseKey.articleID) = ?;"
		for articleKey in articleKeys {
			database.executeUpdate(sql, withArgumentsIn: [articleKey.accountID, articleKey.articleID])
		}
	}

	/// Deletes features of articles that are no longer in any story.
	func deleteOrphanedFeatures(in database: FMDatabase) {
		let sql = """
		DELETE FROM \(name) WHERE NOT EXISTS \
		(SELECT 1 FROM \(DatabaseTableName.storyArticles) a WHERE a.\(DatabaseKey.accountID) = \(name).\(DatabaseKey.accountID) AND a.\(DatabaseKey.articleID) = \(name).\(DatabaseKey.articleID));
		"""
		database.executeUpdate(sql, withArgumentsIn: [])
	}

	func featuresCount(in database: FMDatabase) -> Int {
		numberWithSQLAndParameters("SELECT count(*) FROM \(name);", [], in: database)
	}
}
