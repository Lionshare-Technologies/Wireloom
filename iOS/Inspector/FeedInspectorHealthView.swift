//
//  FeedInspectorHealthView.swift
//  Wireloom
//
//  The feed inspector’s Health section (PrePublishDesign.md section 5.3,
//  frame 2d): the feed’s health level with a sentence saying why when it is
//  not Healthy, then Activity, Feed Text and Reader View with a note each.
//  It is drawn under the feed’s icon, in the header of the inspector’s
//  first section, so the inspector’s static table keeps its own sections.
//

import SwiftUI
import Images
import StoryKit

/// What the Health section says about one feed, as plain values.
struct FeedHealthDetail {

	let level: FeedHealthLevel
	let levelName: String
	let reason: String?
	let activity: FeedHealthMeasure
	let feedText: FeedHealthMeasure
	let readerView: FeedHealthMeasure

	init(row: SubscriptionRow) {
		level = row.health
		levelName = SubscriptionsStrings.healthName(row.health)
		reason = SubscriptionsStrings.healthReason(for: row)
		activity = FeedHealthMeasure(
			title: SubscriptionsStrings.activityTitle,
			value: SubscriptionsStrings.activityOrErrorText(for: row),
			note: SubscriptionsStrings.activityNote(for: row),
			isWarning: row.isStale || row.httpErrorCode != nil,
			symbolName: nil
		)
		feedText = FeedHealthMeasure(
			title: SubscriptionsStrings.feedTextTitle,
			value: SubscriptionsStrings.feedTextName(row.feedTextTier),
			note: SubscriptionsStrings.feedTextNote(for: row),
			isWarning: false,
			symbolName: nil
		)
		var isBlocked = false
		if case .blocked = row.readerViewStatus {
			isBlocked = true
		}
		readerView = FeedHealthMeasure(
			title: SubscriptionsStrings.readerView,
			value: SubscriptionsStrings.readerViewName(row.readerViewStatus),
			note: SubscriptionsStrings.readerViewNote(for: row),
			isWarning: isBlocked,
			symbolName: isBlocked ? "lock.fill" : nil
		)
	}
}

/// One row of the Health section: a label, its value, and a line of explanation.
struct FeedHealthMeasure {
	let title: String
	let value: String
	let note: String
	/// The value is orange. Its words say what is wrong; the colour only repeats it.
	let isWarning: Bool
	let symbolName: String?
}

enum FeedInspectorHealthState {
	/// Health is being measured.
	case loading
	case loaded(FeedHealthDetail)
	/// Nothing is known about this feed, such as a feed in an account that is switched off.
	case unavailable
}

/// The inspector’s first header: the feed’s icon, then the Health section.
struct FeedInspectorHealthHeader: View {

	let iconImage: IconImage?
	let state: FeedInspectorHealthState

	private static let iconSize: CGFloat = 48

	var body: some View {
		VStack(spacing: 16) {
			FeedHealthRowIcon(iconImage: iconImage)
				.frame(width: Self.iconSize, height: Self.iconSize)
			section
		}
		.padding(.top, 20)
		.padding(.bottom, 24)
		.frame(maxWidth: .infinity)
	}

	@ViewBuilder private var section: some View {
		switch state {
		case .loading:
			FeedHealthSection {
				FeedHealthLoadingRow()
			}
		case .loaded(let detail):
			FeedHealthSection {
				FeedHealthRows(detail: detail)
			}
		case .unavailable:
			EmptyView()
		}
	}
}

/// A titled card that looks like the inspector’s own sections.
private struct FeedHealthSection<Content: View>: View {

	@ViewBuilder let content: Content

	private var cornerRadius: CGFloat {
		if #available(iOS 26, *) {
			return 26
		}
		return 10
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 7) {
			FeedHealthSectionTitle()
				.padding(.horizontal, 16)
			VStack(alignment: .leading, spacing: 0) {
				content
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
		}
	}
}

/// "Health", as the inspector’s other section titles are drawn on this system.
private struct FeedHealthSectionTitle: View {

	var body: some View {
		title
			.foregroundStyle(.secondary)
			.accessibilityAddTraits(.isHeader)
	}

	@ViewBuilder private var title: some View {
		if #available(iOS 26, *) {
			Text(SubscriptionsStrings.healthSectionTitle)
				.font(.footnote.weight(.semibold))
		} else {
			Text(SubscriptionsStrings.healthSectionTitle)
				.font(.footnote)
				.textCase(.uppercase)
		}
	}
}

private struct FeedHealthLoadingRow: View {

	var body: some View {
		HStack(spacing: 10) {
			ProgressView()
			Text(SubscriptionsStrings.healthLoading)
				.foregroundStyle(.secondary)
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
		.accessibilityElement(children: .combine)
	}
}

private struct FeedHealthRows: View {

	let detail: FeedHealthDetail

	var body: some View {
		FeedHealthLevelRow(detail: detail)
		rowDivider
		FeedHealthMeasureRow(measure: detail.activity)
		rowDivider
		FeedHealthMeasureRow(measure: detail.feedText)
		rowDivider
		FeedHealthMeasureRow(measure: detail.readerView)
	}

	private var rowDivider: some View {
		Divider()
			.padding(.leading, 16)
	}
}

/// The level’s symbol and name, and why when the feed is not Healthy.
private struct FeedHealthLevelRow: View {

	let detail: FeedHealthDetail

	var body: some View {
		HStack(alignment: .center, spacing: 12) {
			FeedHealthSymbol(level: detail.level)
				.font(.title2)
			VStack(alignment: .leading, spacing: 2) {
				Text(detail.levelName)
					.font(.body.weight(.semibold))
				reason
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 11)
		.accessibilityElement(children: .combine)
	}

	@ViewBuilder private var reason: some View {
		if let reason = detail.reason {
			Text(reason)
				.font(.footnote)
				.foregroundStyle(.secondary)
		}
	}
}

private struct FeedHealthMeasureRow: View {

	let measure: FeedHealthMeasure

	var body: some View {
		VStack(alignment: .leading, spacing: 2) {
			titleAndValue
			Text(measure.note)
				.font(.footnote)
				.foregroundStyle(.secondary)
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 11)
		.accessibilityElement(children: .combine)
	}

	/// Side by side when they fit, as in a settings row; one above the other at large text sizes.
	private var titleAndValue: some View {
		ViewThatFits(in: .horizontal) {
			HStack(alignment: .firstTextBaseline, spacing: 12) {
				Text(measure.title)
				Spacer(minLength: 0)
				value
			}
			VStack(alignment: .leading, spacing: 2) {
				Text(measure.title)
				value
			}
		}
	}

	private var value: some View {
		HStack(alignment: .firstTextBaseline, spacing: 4) {
			if let symbolName = measure.symbolName {
				Image(systemName: symbolName)
					.imageScale(.small)
					.accessibilityHidden(true)
			}
			Text(measure.value)
		}
		.foregroundStyle(measure.isWarning ? Color.orange : Color.secondary)
	}
}
