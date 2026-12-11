//
//  AboutView.swift
//  NetNewsWire-iOS
//
//  Created by Stuart Breckenridge on 15/09/2025.
//  Copyright © 2025 Ranchero Software. All rights reserved.
//

import SwiftUI
import RSCore

struct AboutView: View {

	var body: some View {
		ScrollView(.vertical) {
			VStack(alignment: .center, spacing: 12) {
				header
				credits
				dedication
				copyright
			}
			.scenePadding(.horizontal)
		}
		.multilineTextAlignment(.center)
		.background(Color(uiColor: .systemBackground))
		.navigationBarTitleDisplayMode(.inline)
	}
}

private extension AboutView {

	var header: some View {
		VStack(alignment: .center, spacing: 12) {
			Image("wireloomAboutIcon")
				.resizable()
				.frame(width: 100, height: 100)
				.clipShape(RoundedRectangle(cornerRadius: 20))
				.accessibilityHidden(true)

			Text(verbatim: "Wireloom")
				.font(.largeTitle)

			Text(verbatim: "\(Bundle.main.appName) \(Bundle.main.versionNumber) (build \(Bundle.main.buildNumber))")
				.foregroundStyle(.secondary)
				.textSelection(.enabled)

			AboutLinkText(title: WireloomAbout.repositoryTitle, urlString: WireloomAbout.repositoryURLString, suffix: "")
		}
	}

	var credits: some View {
		VStack(spacing: 6) {
			AboutSectionTitle(title: WireloomAbout.creditsTitle)
			AboutCreditRow(label: WireloomAbout.forkedFromLabel, linkTitle: WireloomAbout.netNewsWireName, urlString: WireloomAbout.netNewsWireURLString, suffix: WireloomAbout.netNewsWireAuthorSuffix)
			AboutCreditRow(label: WireloomAbout.readerViewLabel, linkTitle: WireloomAbout.readabilityName, urlString: WireloomAbout.readabilityURLString, suffix: WireloomAbout.readabilityAuthorSuffix)
		}
	}

	var dedication: some View {
		VStack(spacing: 6) {
			AboutSectionTitle(title: WireloomAbout.dedicationTitle)
			Text(verbatim: WireloomAbout.dedicationQuote)
				.italic()
			Text(verbatim: WireloomAbout.dedicationQuoteAttribution)
				.foregroundStyle(.secondary)
			Text(verbatim: WireloomAbout.dedicationText)
				.padding(.top, 8)
		}
	}

	var copyright: some View {
		VStack(spacing: 4) {
			Text(verbatim: WireloomAbout.copyrightLine())
			Text(verbatim: WireloomAbout.portionsCopyrightLine)
			AboutLinkText(title: WireloomAbout.licensesTitle, urlString: WireloomAbout.licensesURLString, suffix: "")
		}
		.font(.caption)
		.foregroundStyle(.secondary)
		.padding(.top, 16)
		.padding(.bottom)
	}
}

/// The title of a section of the About screen.
private struct AboutSectionTitle: View {

	let title: String

	var body: some View {
		Text(verbatim: title)
			.bold()
			.foregroundStyle(.secondary)
			.padding(.top, 16)
	}
}

/// A link followed by plain text, such as “NetNewsWire by Brent Simmons”.
private struct AboutLinkText: View {

	let title: String
	let urlString: String
	let suffix: String

	var body: some View {
		Text(attributedText)
	}

	private var attributedText: AttributedString {
		var link = AttributedString(title)
		if let url = URL(string: urlString) {
			link.link = url
		}
		return link + AttributedString(suffix)
	}
}

/// One credit: what it is for on the left, and who it is by on the right.
private struct AboutCreditRow: View {

	let label: String
	let linkTitle: String
	let urlString: String
	let suffix: String

	var body: some View {
		HStack(alignment: .top) {
			Text(verbatim: label)
				.foregroundStyle(.secondary)
				.frame(maxWidth: .infinity, alignment: .trailing)
				.multilineTextAlignment(.trailing)
			AboutLinkText(title: linkTitle, urlString: urlString, suffix: suffix)
				.frame(maxWidth: .infinity, alignment: .leading)
				.multilineTextAlignment(.leading)
		}
	}
}

#Preview {
	AboutView()
}
