//
//  ArticleCoverageSection+Icons.swift
//  Wireloom
//
//  The icons of the Coverage section's sources. The article web view's icon
//  handler (the `nnwImageIcon` scheme) serves the icon of the article being
//  read by its article ID. A source's icon has its own address under the
//  same scheme, which names the feed:
//
//      nnwImageIcon://feed/<account ID in hex>/<feed URL in hex>
//
//  Both platforms' handlers ask here for the image. The IDs are in hex so
//  nothing in the address can match the style sheet's rules that hide
//  images by words in their address (a feed served by FeedBurner, say).
//
//  Only a feed's own icon is served. A feed with none fails to load, and
//  the page keeps the source's letter.
//

import Foundation
import RSCore
import Account
import Images

extension ArticleCoverageSection {

	private static let iconHost = "feed"

	/// The address of a source's icon, or nil when it cannot be made.
	static func iconURL(accountID: String, sourceID: String) -> String? {
		guard let encodedAccountID = Data(accountID.utf8).hexadecimalString, let encodedSourceID = Data(sourceID.utf8).hexadecimalString else {
			return nil
		}
		return "\(ArticleRenderer.imageIconScheme)://\(iconHost)/\(encodedAccountID)/\(encodedSourceID)"
	}

	/// True when `url` is the address of a source's icon, not of the icon of the article being read.
	static func isSourceIconURL(_ url: URL) -> Bool {
		url.host()?.lowercased() == iconHost
	}

	/// The account ID and feed URL a source icon's address carries.
	static func iconSource(forIconURL url: URL) -> (accountID: String, sourceID: String)? {
		guard isSourceIconURL(url) else {
			return nil
		}
		let components = url.pathComponents.filter { $0 != "/" }
		guard components.count == 2, let accountID = string(fromHexadecimal: components[0]), let sourceID = string(fromHexadecimal: components[1]) else {
			return nil
		}
		return (accountID, sourceID)
	}

	/// The source's own icon, or nil when its feed is gone or has no icon. Grayscale when the
	/// current theme asks for it, like the icon at the top of the article.
	static func sourceIconImage(forIconURL url: URL) -> IconImage? {
		guard let source = iconSource(forIconURL: url), let feed = feed(accountID: source.accountID, sourceID: source.sourceID) else {
			return nil
		}
		guard let iconImage = IconImageCache.shared.foundIconImage(for: feed) else {
			return nil
		}
		return ArticleThemesManager.shared.currentTheme.usesGrayscaleIcon ? iconImage.grayscaleIconImage : iconImage
	}
}

// MARK: - Private

private extension ArticleCoverageSection {

	static func feed(accountID: String, sourceID: String) -> Feed? {
		if let feed = AccountManager.shared.existingAccount(accountID: accountID)?.existingFeed(withURL: sourceID) {
			return feed
		}
		for account in AccountManager.shared.activeAccounts {
			if let feed = account.existingFeed(withURL: sourceID) {
				return feed
			}
		}
		return nil
	}

	static func string(fromHexadecimal hexadecimal: String) -> String? {
		guard !hexadecimal.isEmpty, hexadecimal.count.isMultiple(of: 2) else {
			return nil
		}
		var bytes = [UInt8]()
		bytes.reserveCapacity(hexadecimal.count / 2)
		var index = hexadecimal.startIndex
		while index < hexadecimal.endIndex {
			let nextIndex = hexadecimal.index(index, offsetBy: 2)
			guard let byte = UInt8(hexadecimal[index..<nextIndex], radix: 16) else {
				return nil
			}
			bytes.append(byte)
			index = nextIndex
		}
		return String(bytes: bytes, encoding: .utf8)
	}
}
