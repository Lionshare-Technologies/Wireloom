//
//  ConfigurationGridTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

/// Scores every configuration listed in the file named by the environment
/// variable `STORYKIT_GRID` (one per line: join, merge, embedding weight,
/// minimum average, rare entity bonus, decay start hours, decay end hours,
/// factor after decay, digest factor), on the fixture sets in
/// `STORYKIT_GRID_SETS`, in one batch and in 6-hour batches, and writes the
/// results next to it. Does nothing without it. For tuning the defaults.
@Suite struct ConfigurationGridTests {

	@Test func scoreGrid() throws {
		guard let path = ProcessInfo.processInfo.environment["STORYKIT_GRID"] else {
			return
		}
		let names = (ProcessInfo.processInfo.environment["STORYKIT_GRID_SETS"] ?? "headlines,headlines-tuning").split(separator: ",").map(String.init)
		let fixtures = try names.map { try HeadlineFixtures.load($0) }
		var output = [String]()
		for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") {
			let values = line.split(separator: " ").compactMap { Double($0) }
			guard values.count == 9 else {
				continue
			}
			let hour = 60.0 * 60.0
			let configuration = ClusteringConfiguration(joinThreshold: values[0], mergeThreshold: values[1], embeddingWeight: values[2], minimumAverageJoinSimilarity: values[3], rareEntityBonus: values[4], timeDecayStart: values[5] * hour, timeDecayEnd: values[6] * hour, similarityFactorAfterDecay: values[7], digestFactor: values[8])
			var scores = [String]()
			for fixture in fixtures {
				for batchHours in [nil, 6.0] as [Double?] {
					let clusterer = FixtureClustering.clusterer(fixture.members, batchHours: batchHours, configuration: configuration)
					let score = PairwiseScore(stories: clusterer.stories, eventsByArticleID: fixture.eventsByArticleID)
					scores.append("\(score.precision) \(score.recall)")
				}
			}
			output.append("\(line) | \(scores.joined(separator: " | "))")
		}
		try output.joined(separator: "\n").write(toFile: path + ".out", atomically: true, encoding: .utf8)
	}
}
