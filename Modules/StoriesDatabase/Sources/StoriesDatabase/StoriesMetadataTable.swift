//
//  StoriesMetadataTable.swift
//  StoriesDatabase
//

import Foundation
import RSDatabase
import RSDatabaseObjC

/// Key-value bookkeeping that belongs with the stories, such as whether the
/// first-launch backfill has run. Kept in the database rather than in user
/// defaults so that deleting the database starts the bookkeeping over too.
struct StoriesMetadataTable: DatabaseTable {

	let name = DatabaseTableName.metadata

	func string(forKey key: String, in database: FMDatabase) -> String? {
		guard let resultSet = database.executeQuery("SELECT \(DatabaseKey.value) FROM \(name) WHERE \(DatabaseKey.key) = ?;", withArgumentsIn: [key]) else {
			return nil
		}
		defer {
			resultSet.close()
		}
		guard resultSet.next() else {
			return nil
		}
		return resultSet.swiftString(forColumn: DatabaseKey.value)
	}

	func setString(_ value: String?, forKey key: String, in database: FMDatabase) {
		if let value {
			database.executeUpdate("INSERT OR REPLACE INTO \(name) (\(DatabaseKey.key), \(DatabaseKey.value)) VALUES (?, ?);", withArgumentsIn: [key, value])
		} else {
			database.executeUpdate("DELETE FROM \(name) WHERE \(DatabaseKey.key) = ?;", withArgumentsIn: [key])
		}
	}
}
