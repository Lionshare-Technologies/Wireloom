//
//  WireloomAboutTests.swift
//  NetNewsWireTests
//
//  Tests for the copyright years shown on the About screen.
//

import Foundation
import Testing

@testable import NetNewsWire

struct WireloomAboutTests {

	@Test func firstYearIsASingleYear() {
		#expect(WireloomAbout.copyrightYears(currentYear: 2026) == "2026")
	}

	@Test func laterYearsAreARange() {
		#expect(WireloomAbout.copyrightYears(currentYear: 2027) == "2026–2027")
		#expect(WireloomAbout.copyrightYears(currentYear: 2031) == "2026–2031")
	}

	@Test func aClockSetBeforeTheFirstYearStillShowsIt() {
		#expect(WireloomAbout.copyrightYears(currentYear: 2001) == "2026")
	}

	@Test func copyrightLineNamesTheHolder() throws {
		var components = DateComponents()
		components.year = 2027
		components.month = 6
		components.day = 15
		let calendar = Calendar(identifier: .gregorian)
		let date = try #require(calendar.date(from: components))

		#expect(WireloomAbout.copyrightLine(date: date) == "Copyright © 2026–2027 Lionshare Technologies LLC")
	}
}
