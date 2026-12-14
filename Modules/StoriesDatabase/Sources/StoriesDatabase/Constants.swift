//
//  Constants.swift
//  StoriesDatabase
//

import Foundation

// MARK: - Database structure

enum DatabaseTableName {
	static let stories = "stories"
	static let storyArticles = "storyArticles"
	static let articleFeatures = "articleFeatures"
	static let summaries = "summaries"
	static let articleSummaries = "articleSummaries"
	static let metadata = "storiesMetadata"
	static let readerViewOutcomes = "readerViewOutcomes"
}

enum DatabaseKey {
	// Shared
	static let storyID = "storyID"
	static let accountID = "accountID"
	static let articleID = "articleID"

	// stories
	static let startDate = "startDate"
	static let endDate = "endDate"
	static let articleCount = "articleCount"
	static let sourceCount = "sourceCount"

	// storyArticles
	static let feedID = "feedID"
	static let title = "title"
	static let leadText = "leadText"
	static let language = "language"
	static let articleDate = "articleDate"

	// articleFeatures
	static let embedderIdentifier = "embedderIdentifier"
	static let features = "features"

	// summaries
	static let articleKeysHash = "articleKeysHash"
	static let articleKeys = "articleKeys"
	static let providerIdentifier = "providerIdentifier"
	static let modelIdentifier = "modelIdentifier"
	static let summary = "summary"
	static let dateCreated = "dateCreated"
	static let formatVersion = "formatVersion"
	static let details = "details"

	// storiesMetadata
	static let key = "key"
	static let value = "value"

	// readerViewOutcomes (accountID and feedID as above)
	static let outcome = "outcome"
	static let outcomeDate = "outcomeDate"
}

/// SQLite limits the number of `?` parameters in one statement, so long
/// lists are sent in chunks of this size.
let maximumParametersPerStatement = 500
