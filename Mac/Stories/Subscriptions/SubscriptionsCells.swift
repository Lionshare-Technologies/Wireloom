//
//  SubscriptionsCells.swift
//  Wireloom
//
//  The cells of the Mac Subscriptions table (Technotes/PrePublishDesign.md,
//  sections 2.1 and 2.2). Every state is a symbol or a word as well as a
//  colour, and in a selected row the colours give way to the row's own.
//

import SwiftUI
import AppKit
import Account
import StoryKit

// MARK: - Style

enum SubscriptionsMacStyle {

	static let subscriptionsSymbolName = "gauge.with.needle"
	static let blockedSymbolName = "lock.fill"
	static let iconSize = 20.0
	static let iconCornerRadius = 4.0

	static func healthSymbolName(_ level: FeedHealthLevel) -> String {
		switch level {
		case .needsAttention:
			"exclamationmark.triangle.fill"
		case .limited:
			"minus.circle.fill"
		case .healthy:
			"checkmark.circle.fill"
		}
	}

	static func healthColor(_ level: FeedHealthLevel) -> Color {
		switch level {
		case .needsAttention:
			Color.orange
		case .limited:
			Color.yellow
		case .healthy:
			Color.green
		}
	}

	/// `color`, or the row's own text colour when the row is selected.
	static func tint(_ color: Color, prominence: BackgroundProminence) -> Color {
		prominence == .increased ? Color.primary : color
	}

	/// The site's domain without "www.": the home page's, or else the feed address's.
	static func domain(for row: SubscriptionRow) -> String {
		let siteHost = host(of: row.homePageURL) ?? host(of: row.feedURL) ?? ""
		if siteHost.hasPrefix("www.") {
			return String(siteHost.dropFirst(4))
		}
		return siteHost
	}

	/// "yesterday" as "Yesterday": a cell's text starts with a capital.
	static func capitalizingFirstLetter(_ text: String) -> String {
		guard let first = text.first else {
			return text
		}
		return String(first).localizedUppercase + String(text.dropFirst())
	}

	private static func host(of urlString: String?) -> String? {
		guard let urlString, !urlString.isEmpty, let host = URLComponents(string: urlString)?.host, !host.isEmpty else {
			return nil
		}
		return host
	}
}

// MARK: - Feed

/// The feed's icon, its name and its site's domain. VoiceOver reads the whole row here.
struct SubscriptionFeedCell: View {

	let row: SubscriptionRow
	let showsAccount: Bool
	/// Changes when a feed icon arrives, so the icon is read again.
	let iconGeneration: Int

	var body: some View {
		HStack(spacing: 8.0) {
			icon
			names
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: accessibilityText))
	}

	private var icon: some View {
		Image(nsImage: IconImageCache.shared.iconImage(for: row.feed).image)
			.resizable()
			.aspectRatio(contentMode: .fit)
			.frame(width: SubscriptionsMacStyle.iconSize, height: SubscriptionsMacStyle.iconSize)
			.clipShape(RoundedRectangle(cornerRadius: SubscriptionsMacStyle.iconCornerRadius))
			.id(iconGeneration)
	}

	private var names: some View {
		VStack(alignment: .leading, spacing: 1.0) {
			Text(verbatim: row.feedName)
				.lineLimit(1)
			Text(verbatim: SubscriptionsMacStyle.domain(for: row))
				.font(.caption)
				.foregroundStyle(.secondary)
				.lineLimit(1)
		}
	}

	private var accessibilityText: String {
		SubscriptionsStrings.accessibilitySummary(for: row, includesAccount: showsAccount)
	}
}

// MARK: - Health

/// The health symbol and its name.
struct SubscriptionHealthCell: View {

	let health: FeedHealthLevel

	@Environment(\.backgroundProminence) private var backgroundProminence

	var body: some View {
		HStack(spacing: 5.0) {
			Image(systemName: SubscriptionsMacStyle.healthSymbolName(health))
				.foregroundStyle(symbolColor)
				.accessibilityHidden(true)
			Text(verbatim: SubscriptionsStrings.healthName(health))
				.lineLimit(1)
		}
	}

	private var symbolColor: Color {
		SubscriptionsMacStyle.tint(SubscriptionsMacStyle.healthColor(health), prominence: backgroundProminence)
	}
}

// MARK: - Last article

/// When the feed last published. A stale feed, a feed with no articles and a feed error are orange, and say so in words.
struct SubscriptionLastArticleCell: View {

	let row: SubscriptionRow

	@Environment(\.backgroundProminence) private var backgroundProminence

	var body: some View {
		Text(verbatim: text)
			.foregroundStyle(textColor)
			.lineLimit(1)
			.help(Text(verbatim: helpText))
	}

	private var text: String {
		if let fetchErrorText = SubscriptionsStrings.fetchErrorText(for: row) {
			return fetchErrorText
		}
		switch row.activity {
		case .active(let date):
			return SubscriptionsMacStyle.capitalizingFirstLetter(SubscriptionsStrings.relativeDate(date))
		case .stale(let date):
			return SubscriptionsStrings.staleSince(date)
		case .couldNotBeFetched, .waitingToSync, .noArticles, .notFetchedYet:
			return SubscriptionsStrings.activityText(row.activity)
		}
	}

	/// The tooltip gives the activity in full, which a feed error otherwise hides;
	/// for a feed with no articles, why it has none.
	private var helpText: String {
		if row.newestArticleDate == nil, let reason = SubscriptionsStrings.healthReason(for: row) {
			return reason
		}
		return SubscriptionsStrings.activityText(row.activity)
	}

	private var isWarning: Bool {
		row.isActivityWarning
	}

	private var textColor: Color {
		isWarning ? SubscriptionsMacStyle.tint(Color.orange, prominence: backgroundProminence) : Color.primary
	}
}

// MARK: - Feed text

/// How much text the feed carries, with the words per article under it. In a
/// narrow pane the second line is the Reader View status instead, and the
/// words per article move to the tooltip.
struct SubscriptionFeedTextCell: View {

	let row: SubscriptionRow
	let showsReaderView: Bool

	var body: some View {
		VStack(alignment: .leading, spacing: 1.0) {
			Text(verbatim: SubscriptionsStrings.feedTextName(row.feedTextTier))
				.lineLimit(1)
			secondLine
		}
		.help(Text(verbatim: helpText))
		.accessibilityElement(children: .combine)
	}

	@ViewBuilder private var secondLine: some View {
		if showsReaderView {
			SubscriptionReaderViewCell(status: row.readerViewStatus, showsTitle: true)
				.font(.caption)
		} else if let wordsText {
			Text(verbatim: wordsText)
				.font(.caption)
				.foregroundStyle(.secondary)
				.lineLimit(1)
		}
	}

	private var wordsText: String? {
		row.averageWordCount.map { SubscriptionsStrings.averageWords($0) }
	}

	private var helpText: String {
		wordsText ?? SubscriptionsStrings.feedTextName(row.feedTextTier)
	}
}

// MARK: - Reader View

/// "Works", "Blocked" with a lock, in orange, or "Not tried yet".
struct SubscriptionReaderViewCell: View {

	let status: ReaderViewStatus
	/// True where the column title is not there to say what the word is about.
	var showsTitle = false

	@Environment(\.backgroundProminence) private var backgroundProminence

	var body: some View {
		HStack(spacing: 4.0) {
			if isBlocked {
				Image(systemName: SubscriptionsMacStyle.blockedSymbolName)
					.accessibilityHidden(true)
			}
			Text(verbatim: text)
				.lineLimit(1)
		}
		.foregroundStyle(textColor)
	}

	private var text: String {
		showsTitle ? SubscriptionsStrings.readerViewWithStatus(status) : SubscriptionsStrings.readerViewName(status)
	}

	private var isBlocked: Bool {
		if case .blocked = status {
			return true
		}
		return false
	}

	private var textColor: Color {
		if isBlocked {
			return SubscriptionsMacStyle.tint(Color.orange, prominence: backgroundProminence)
		}
		return showsTitle ? Color.secondary : Color.primary
	}
}

// MARK: - Lean

/// The lean swatch and label. Empty for a feed with no label.
struct SubscriptionLeanCell: View {

	let state: FeedLeanState

	var body: some View {
		if state.position != nil {
			LeanStateBadge(state: state)
				.lineLimit(1)
		}
	}
}

// MARK: - Account

struct SubscriptionAccountCell: View {

	let name: String

	var body: some View {
		Text(verbatim: name)
			.lineLimit(1)
	}
}
