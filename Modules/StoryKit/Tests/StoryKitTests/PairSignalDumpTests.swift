//
//  PairSignalDumpTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

/// Writes the similarity signals of every comparable fixture pair as CSV,
/// with whether the pair shares an event, to the path in the environment
/// variable `STORYKIT_PAIR_DUMP`. Does nothing without it.
@Suite struct PairSignalDumpTests {

	@Test func dumpPairSignals() throws {
		guard let path = ProcessInfo.processInfo.environment["STORYKIT_PAIR_DUMP"] else {
			return
		}
		let names = (ProcessInfo.processInfo.environment["STORYKIT_PAIR_DUMP_SETS"] ?? "headlines,headlines-tuning").split(separator: ",").map(String.init)
		var lines = [String]()
		var header: [String]?
		for name in names {
			let fixtures = try HeadlineFixtures.load(name)
			var clusterer = StoryClusterer()
			clusterer.add(fixtures.members.sorted { $0.date < $1.date })

			var titleEmbedder = TFIDFEmbedder()
			var titleVectors = [String: TextVector]()
			for member in fixtures.members {
				if let vector = titleEmbedder.vector(title: StoryTextCleaner.cleanedTitle(member.title), leadText: "", language: member.language) {
					titleVectors[member.articleID] = vector
					titleEmbedder.addToCorpus(vector)
				}
			}

			let members = fixtures.members.sorted { $0.articleID < $1.articleID }
			for (offset, lhs) in members.enumerated() {
				for rhs in members[(offset + 1)...] {
					guard var signals = clusterer.pairSignals(between: lhs.id, and: rhs.id) else {
						continue
					}
					var titleCosine = 0.0
					if let lhsVector = titleVectors[lhs.articleID], let rhsVector = titleVectors[rhs.articleID] {
						titleCosine = titleEmbedder.comparableVector(for: lhsVector).cosineSimilarity(to: titleEmbedder.comparableVector(for: rhsVector))
					}
					signals["titleCosine"] = titleCosine
					signals["lhsLead"] = Double(lhs.leadText.count)
					signals["rhsLead"] = Double(rhs.leadText.count)
					let keys = signals.keys.sorted()
					if header == nil {
						header = keys
						lines.append((["set", "lhs", "rhs", "same"] + keys).joined(separator: ","))
					}
					let same = fixtures.eventsByArticleID[lhs.articleID] == fixtures.eventsByArticleID[rhs.articleID] ? "1" : "0"
					let values = keys.map { String(signals[$0] ?? 0) }
					lines.append(([name, lhs.articleID, rhs.articleID, same] + values).joined(separator: ","))
				}
			}
		}
		try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
	}
}
