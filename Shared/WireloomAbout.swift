//
//  WireloomAbout.swift
//  Wireloom
//
//  The text of the About screen on both platforms: credits, dedication,
//  copyright and the links they carry.
//

import Foundation

enum WireloomAbout {

	// MARK: Credits

	static let creditsTitle = "Wireloom Credits"

	static let forkedFromLabel = "Forked from"
	static let netNewsWireName = "NetNewsWire"
	static let netNewsWireAuthorSuffix = " by Brent Simmons"
	static let netNewsWireURLString = "https://netnewswire.com/"

	static let readerViewLabel = "Reader View"
	static let readabilityName = "Readability"
	static let readabilityAuthorSuffix = " by Mozilla"
	static let readabilityURLString = "https://github.com/mozilla/readability"

	static let repositoryTitle = "github.com/Lionshare-Technologies/Wireloom"
	static let repositoryURLString = "https://github.com/Lionshare-Technologies/Wireloom"

	// MARK: Dedication

	static let dedicationTitle = "Dedication"
	static let dedicationQuote = "“There is no democracy without journalism.”"
	static let dedicationQuoteAttribution = "— Scott Pelley"
	static let dedicationText = "Wireloom is dedicated to everyone working to save democracy in the United States and around the world."

	// MARK: Copyright

	/// The first year of Wireloom’s own copyright.
	static let firstCopyrightYear = 2026

	static let copyrightHolder = "Lionshare Technologies LLC"

	/// NetNewsWire’s copyright notice, which its MIT License requires to stay with the software.
	static let portionsCopyrightLine = "Portions copyright © 2002–2026 Brent Simmons"

	static let licensesTitle = "Licenses"
	static let licensesURLString = "https://github.com/Lionshare-Technologies/Wireloom/blob/wireloom/Technotes/Licenses.md"

	/// “2026” in the first year, and a range from then on: “2026–2027”.
	static func copyrightYears(currentYear: Int) -> String {
		guard currentYear > firstCopyrightYear else {
			return String(firstCopyrightYear)
		}
		return "\(firstCopyrightYear)–\(currentYear)"
	}

	/// “Copyright © 2026 Lionshare Technologies LLC”, with the years as of `date`.
	static func copyrightLine(date: Date = Date()) -> String {
		let calendar = Calendar(identifier: .gregorian)
		let currentYear: Int = calendar.component(.year, from: date)
		return "Copyright © \(copyrightYears(currentYear: currentYear)) \(copyrightHolder)"
	}
}
