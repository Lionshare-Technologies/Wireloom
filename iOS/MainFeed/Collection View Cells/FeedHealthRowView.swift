//
//  FeedHealthRowView.swift
//  Wireloom
//
//  The three-line row of the Feeds tab’s filtered list (PrePublishDesign.md
//  sections 2.3 and 5.3): the feed’s name with its health symbol, its
//  activity, then capsules for feed text and Reader View and the lean dot.
//  Also the line above that list, with its Show All button.
//
//  The filtered list is short, so its rows are SwiftUI in list cells.
//

import SwiftUI
import Account
import Images
import StoryKit

/// What a filtered row shows, as plain values.
struct FeedHealthRowModel {

	let name: String
	let iconImage: IconImage?
	let showsIcon: Bool
	let health: FeedHealthLevel?
	let activityText: String?
	/// Stale, no articles, or a feed error. The text says so; the colour only repeats it.
	let isActivityWarning: Bool
	/// Both nil for a feed with no articles, as well as when the health isn’t known: the row then has no capsules.
	let feedTextName: String?
	let readerViewName: String?
	let leanPosition: LeanScalePosition?
	let accessibilityLabel: String

	/// `row` is nil when the feed’s health isn’t known yet: the row then has only the name.
	@MainActor init(feed: Feed, row: SubscriptionRow?, iconImage: IconImage?, showsIcon: Bool) {
		self.name = feed.nameForDisplay
		self.iconImage = iconImage
		self.showsIcon = showsIcon
		self.health = row?.health
		self.leanPosition = row?.leanState.position
		guard let row else {
			self.activityText = nil
			self.isActivityWarning = false
			self.feedTextName = nil
			self.readerViewName = nil
			self.accessibilityLabel = feed.nameForDisplay
			return
		}
		self.activityText = SubscriptionsStrings.activityOrErrorText(for: row)
		self.isActivityWarning = row.isActivityWarning
		// A feed with no articles has nothing to measure: no capsules, and VoiceOver leaves them out too.
		let showsMeasures = !row.hasNoArticles
		self.feedTextName = showsMeasures ? SubscriptionsStrings.feedTextName(row.feedTextTier) : nil
		self.readerViewName = showsMeasures ? SubscriptionsStrings.readerViewName(row.readerViewStatus) : nil
		self.accessibilityLabel = SubscriptionsStrings.accessibilitySummary(for: row, includesAccount: false, includesMeasures: showsMeasures)
	}
}

struct FeedHealthRowView: View {

	let model: FeedHealthRowModel

	private static let iconSize: CGFloat = 32

	var body: some View {
		HStack(alignment: .center, spacing: 12) {
			if model.showsIcon {
				FeedHealthRowIcon(iconImage: model.iconImage)
					.frame(width: Self.iconSize, height: Self.iconSize)
			}
			details
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(model.accessibilityLabel)
		.accessibilityAddTraits(.isButton)
	}

	private var details: some View {
		VStack(alignment: .leading, spacing: 3) {
			nameLine
			activityLine
			measuresLine
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}

	private var nameLine: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8) {
			Text(model.name)
				.font(.body)
				.lineLimit(1)
				.frame(maxWidth: .infinity, alignment: .leading)
			if let health = model.health {
				FeedHealthSymbol(level: health)
			}
		}
	}

	@ViewBuilder private var activityLine: some View {
		if let activityText = model.activityText {
			Text(activityText)
				.font(.subheadline)
				.foregroundStyle(model.isActivityWarning ? Color.orange : Color.secondary)
		}
	}

	@ViewBuilder private var measuresLine: some View {
		if let feedTextName = model.feedTextName, let readerViewName = model.readerViewName {
			FeedHealthMeasures(feedTextName: feedTextName, readerViewName: readerViewName, leanPosition: model.leanPosition)
				.padding(.top, 2)
		} else if let leanPosition = model.leanPosition {
			// No capsules (a feed with no articles): the lean dot alone, where they would start.
			SummaryLeanDot(position: leanPosition)
				.padding(.top, 2)
		}
	}
}

/// A health level’s symbol in its colour. Decorative: the level’s name is in the row’s VoiceOver label.
struct FeedHealthSymbol: View {

	let level: FeedHealthLevel

	var body: some View {
		Image(systemName: level.symbolName)
			.foregroundStyle(Color(uiColor: level.symbolColor))
			.accessibilityHidden(true)
	}
}

/// The capsules for feed text and Reader View, then the lean dot. On one line when it fits, else on two.
private struct FeedHealthMeasures: View {

	let feedTextName: String
	let readerViewName: String
	let leanPosition: LeanScalePosition?

	var body: some View {
		ViewThatFits(in: .horizontal) {
			HStack(spacing: 6) {
				feedTextCapsule
				readerViewCapsule
				leanDot
			}
			VStack(alignment: .leading, spacing: 4) {
				feedTextCapsule
				HStack(spacing: 6) {
					readerViewCapsule
					leanDot
				}
			}
		}
	}

	private var feedTextCapsule: some View {
		FeedHealthCapsule(symbolName: "text.alignleft", text: feedTextName)
	}

	private var readerViewCapsule: some View {
		FeedHealthCapsule(symbolName: "doc.plaintext", text: readerViewName)
	}

	@ViewBuilder private var leanDot: some View {
		if let leanPosition {
			SummaryLeanDot(position: leanPosition)
		}
	}
}

private struct FeedHealthCapsule: View {

	let symbolName: String
	let text: String

	var body: some View {
		HStack(spacing: 4) {
			Image(systemName: symbolName)
			Text(text)
		}
		.font(.caption)
		.foregroundStyle(.secondary)
		.padding(.horizontal, 8)
		.padding(.vertical, 2)
		.background(Color(uiColor: .secondarySystemFill), in: Capsule())
	}
}

/// The feed’s icon, drawn by the same view the feeds list uses.
struct FeedHealthRowIcon: UIViewRepresentable {

	let iconImage: IconImage?

	func makeUIView(context: Context) -> IconView {
		let iconView = IconView()
		iconView.isAccessibilityElement = false
		return iconView
	}

	func updateUIView(_ iconView: IconView, context: Context) {
		iconView.iconImage = iconImage
		iconView.tintColor = iconImage?.preferredColor ?? Assets.Colors.secondaryAccent
	}
}

// MARK: - Header

/// The line above the filtered list: what is shown, and Show All at the trailing edge.
struct FeedHealthFilterHeaderView: View {

	let text: String
	let showAll: () -> Void

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 12) {
			Text(text)
				.foregroundStyle(.secondary)
				.frame(maxWidth: .infinity, alignment: .leading)
			Button(SubscriptionsStrings.showAll, action: showAll)
		}
		.font(.footnote)
	}
}
