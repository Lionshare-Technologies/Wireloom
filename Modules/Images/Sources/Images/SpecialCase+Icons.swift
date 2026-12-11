//
//  SpecialCase+Icons.swift
//  Images
//
//  Created by Brent Simmons on 11/3/26.
//

import Foundation
import RSWeb

extension SpecialCase {
	/// Matched anywhere in the feed URL or home page URL. A match means neither the feed icon nor the home page icon is used.
	static let hostNamesWithoutFeedOrHomePageIcons = ["macsparky.com", "xkcd.com", SpecialCase.rachelByTheBayHostName, SpecialCase.openRSSOrgHostName]

	/// Wireloom: whether a feed’s own icon, or its home page’s icon, is left unused because of the list above.
	///
	/// openrss.org serves feeds for other sites, and is on the list so that it gets no extra requests.
	/// An icon or home page on another host sends it none, so for its feeds only one on a listed host is left unused.
	/// For every other listed host, a match in the feed URL is enough, as before.
	static func skipsIcon(feedURL: String, iconOrHomePageURL: String) -> Bool {
		if urlStringContainSpecialCase(iconOrHomePageURL, hostNamesWithoutFeedOrHomePageIcons) {
			return true
		}
		guard urlStringContainSpecialCase(feedURL, hostNamesWithoutFeedOrHomePageIcons) else {
			return false
		}
		let otherHostNames: [String] = hostNamesWithoutFeedOrHomePageIcons.filter { $0 != openRSSOrgHostName }
		return urlStringContainSpecialCase(feedURL, otherHostNames)
	}
}
