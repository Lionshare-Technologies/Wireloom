//
//  KeyValueStoreBudget.swift
//  StoryKit
//
//  The limits of iCloud key-value storage (NSUbiquitousKeyValueStore), which
//  topics and saved stories share, and the running count a planner keeps of
//  what the store will hold after its writes. Each planner sees the whole
//  store (its own keys, and the others as counts), so what one writes counts
//  against the other. See Technotes/Topics.md and ReadingModel.md, Sync.
//

import Foundation

public struct KeyValueStoreBudget: Sendable, Hashable {

	/// A number of keys and of bytes (keys and values).
	public struct Limits: Sendable, Hashable {
		public var keyCount: Int
		public var byteCount: Int

		public init(keyCount: Int, byteCount: Int) {
			self.keyCount = keyCount
			self.byteCount = byteCount
		}
	}

	// The store's limits are 1 MB in all, 1 MB a value and 1,024 keys; keys
	// are at most 64 bytes. A little is kept back.
	public static let maximumKeyBytes = 64
	public static let maximumValueBytes = 1_000_000
	public static let storeLimits = Limits(keyCount: 1_024, byteCount: 1_000_000)

	/// What the whole store holds.
	public private(set) var total: Limits
	/// What the planner's own keys hold.
	public private(set) var own: Limits
	/// At most what the planner's own keys may take, or nil for no limit
	/// other than the store's.
	public let ownLimits: Limits?

	/// - Parameters:
	///   - ownValues: the store's keys and values the planner looks after.
	///   - otherKeyCount: how many other keys the store holds.
	///   - otherByteCount: the bytes those keys and their values take.
	///   - ownLimits: at most what the planner's own keys may take.
	public init(ownValues: [String: Data], otherKeyCount: Int, otherByteCount: Int, ownLimits: Limits? = nil) {
		let ownBytes = ownValues.reduce(0) { $0 + Self.size(key: $1.key, data: $1.value) }
		self.own = Limits(keyCount: ownValues.count, byteCount: ownBytes)
		self.total = Limits(keyCount: otherKeyCount + ownValues.count, byteCount: otherByteCount + ownBytes)
		self.ownLimits = ownLimits
	}

	public static func size(key: String, data: Data) -> Int {
		key.utf8.count + data.count
	}

	/// Counts a key the planner removes.
	public mutating func remove(key: String, existing: Data) {
		let size = Self.size(key: key, data: existing)
		total.keyCount -= 1
		total.byteCount -= size
		own.keyCount -= 1
		own.byteCount -= size
	}

	/// Whether writing `data` at `key`, in place of `existing`, keeps the
	/// store within its limits (and the planner within `ownLimits`). If so,
	/// the write is counted. A write that replaces a value with one no larger
	/// is always allowed.
	public mutating func admit(key: String, data: Data, existing: Data?) -> Bool {
		guard key.utf8.count <= Self.maximumKeyBytes, data.count <= Self.maximumValueBytes else {
			return false
		}
		let addedKeys = existing == nil ? 1 : 0
		let addedBytes = Self.size(key: key, data: data) - (existing.map { Self.size(key: key, data: $0) } ?? 0)
		let newTotal = Limits(keyCount: total.keyCount + addedKeys, byteCount: total.byteCount + addedBytes)
		let newOwn = Limits(keyCount: own.keyCount + addedKeys, byteCount: own.byteCount + addedBytes)
		let growsNothing = addedKeys == 0 && addedBytes <= 0
		if !growsNothing {
			guard Self.fits(newTotal, in: Self.storeLimits) else {
				return false
			}
			if let ownLimits {
				guard Self.fits(newOwn, in: ownLimits) else {
					return false
				}
			}
		}
		total = newTotal
		own = newOwn
		return true
	}

	private static func fits(_ usage: Limits, in limits: Limits) -> Bool {
		usage.keyCount <= limits.keyCount && usage.byteCount <= limits.byteCount
	}
}
