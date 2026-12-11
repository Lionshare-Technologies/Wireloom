//
//  Hypergeometric.swift
//  StoryKit
//

import Foundation

/// The lower tail of the hypergeometric distribution: the probability of
/// drawing at most `observed` successes in `draws` draws, without
/// replacement, from a population of `population` items of which
/// `successes` are successes.
///
/// This is the one-sided Fisher exact test used by the coverage gap rule
/// (Technotes/CoverageGapsDesign.md 3.1): the population is the user's
/// active labelled sources, the successes are those on one side, the draws
/// are the labelled sources that covered the story, and `observed` is how
/// many of those are on the side.
///
/// Each term is computed from logarithms of factorials, so no binomial
/// coefficient is ever formed and nothing can overflow. Returns 1 for
/// counts that do not describe a valid draw.
public func hypergeometricLowerTail(population: Int, successes: Int, draws: Int, observed: Int) -> Double {
	guard population >= 0, successes >= 0, draws >= 0, successes <= population, draws <= population else {
		return 1.0
	}
	// Every possible draw has at most this many successes.
	if observed >= min(successes, draws) {
		return 1.0
	}
	let failures = population - successes
	let lowest = max(0, draws - failures)
	let highest = min(observed, successes, draws)
	guard highest >= lowest else {
		// Every possible draw has more successes than `observed`.
		return 0.0
	}

	let logFactorials = HypergeometricTable.logFactorials(upTo: population)
	let logDenominator = HypergeometricTable.logChoose(population, draws, logFactorials: logFactorials)
	var total = 0.0
	for index in lowest...highest {
		let logSide = HypergeometricTable.logChoose(successes, index, logFactorials: logFactorials)
		let logRest = HypergeometricTable.logChoose(failures, draws - index, logFactorials: logFactorials)
		let logTerm = logSide + logRest - logDenominator
		total += exp(logTerm)
	}
	return min(1.0, max(0.0, total))
}

enum HypergeometricTable {

	/// `ln(i!)` for every `i` from 0 through `count`.
	static func logFactorials(upTo count: Int) -> [Double] {
		var values = [Double](repeating: 0.0, count: max(count, 0) + 1)
		var running = 0.0
		if count >= 1 {
			for index in 1...count {
				running += log(Double(index))
				values[index] = running
			}
		}
		return values
	}

	/// `ln(C(total, chosen))`. `chosen` must be between 0 and `total`.
	static func logChoose(_ total: Int, _ chosen: Int, logFactorials: [Double]) -> Double {
		let first: Double = logFactorials[total]
		let second: Double = logFactorials[chosen]
		let third: Double = logFactorials[total - chosen]
		return first - second - third
	}
}
