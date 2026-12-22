//
//  StoryNotificationsListView.swift
//  Wireloom
//
//  The Notifications list (Technotes/Wireloom12Design.md, section 2): every
//  story notification of the last 30 days, newest first, by day. On iPhone
//  and iPad it is a sheet opened by the bell; on the Mac a popover. It makes
//  no navigation stack, title or toolbar of its own: whoever shows it does.
//
//  A notification of one story opens that story. One of several (a combined
//  notification, the digest) opens in place to its stories. Showing the list
//  marks everything seen; the dots of what was unseen stay for this showing.
//

import SwiftUI
import UserNotifications
import StoryKit

struct StoryNotificationsListView: View {

	private let highlightedRecordID: String?
	private let onOpenStory: (Story, StoryNotificationRecord) -> Void
	private let onOpenSettings: () -> Void
	private let onChooseTopics: () -> Void

	/// What was unseen when this showing of the list first had it.
	@State private var unseenRecordIDs = Set<String>()
	@State private var expandedRecordIDs = Set<String>()

	/// `highlightedRecordID`: the list scrolls to that notification and opens it to its stories.
	/// `onOpenStory`: a story was chosen; the caller closes the list and shows the story.
	/// `onOpenSettings`: the empty list's second button. It reads Notification Settings and the
	/// caller shows the Notifications settings; while the system has notifications off for the app
	/// (`StoryNotificationCenter.authorizationStatus` is `.denied`) it reads Open Settings and the
	/// caller opens the system's settings for the app.
	/// `onChooseTopics`: the empty list's first button; the caller shows the Topics screen.
	init(highlightedRecordID: String? = nil, onOpenStory: @escaping (Story, StoryNotificationRecord) -> Void, onOpenSettings: @escaping () -> Void, onChooseTopics: @escaping () -> Void) {
		self.highlightedRecordID = highlightedRecordID
		self.onOpenStory = onOpenStory
		self.onOpenSettings = onOpenSettings
		self.onChooseTopics = onChooseTopics
	}

	var body: some View {
		let center = StoryNotificationCenter.shared
		let records = center.records
		Group {
			if records.isEmpty {
				StoryNotificationsEmptyView(isDenied: center.authorizationStatus == .denied, onOpenSettings: onOpenSettings, onChooseTopics: onChooseTopics)
			} else {
				list(of: records)
			}
		}
		.onAppear {
			markAllSeen()
		}
		.onChange(of: center.unseenCount) {
			// One that arrives while the list is showing is seen too, and keeps its dot.
			markAllSeen()
		}
	}
}

// MARK: - Private

private extension StoryNotificationsListView {

	static let rowInsets = EdgeInsets(top: 12.0, leading: 22.0, bottom: 12.0, trailing: 16.0)

	func list(of records: [StoryNotificationRecord]) -> some View {
		let now = Date()
		return ScrollViewReader { proxy in
			List {
				ForEach(StoryNotificationDay.days(of: records, now: now)) { day in
					Section {
						ForEach(day.records) { record in
							rows(for: record, now: now)
						}
					} header: {
						StoryNotificationDayHeader(title: day.title)
					}
				}
			}
			.listStyle(.plain)
			.task(id: highlightedRecordID) {
				await showHighlightedRecord(with: proxy)
			}
		}
	}

	/// The notification's row and, while it is open, a row for each of its stories.
	@ViewBuilder func rows(for record: StoryNotificationRecord, now: Date) -> some View {
		let stories = StoryNotificationCenter.shared.stories(for: record)
		let isExpandable = record.storyIDs.count > 1 && !stories.isEmpty
		let isExpanded = isExpandable && expandedRecordIDs.contains(record.id)

		StoryNotificationRow(
			record: record,
			timeText: StoryNotificationDay.timeText(for: record.date, now: now),
			isUnseen: !record.isSeen || unseenRecordIDs.contains(record.id),
			isAvailable: !stories.isEmpty,
			isExpanded: isExpandable ? isExpanded : nil
		) {
			if isExpandable {
				toggleExpanded(record)
			} else if let story = stories.first {
				onOpenStory(story, record)
			}
		}
		.listRowInsets(Self.rowInsets)
		.id(record.id)

		if isExpanded {
			ForEach(stories) { story in
				StoryNotificationStoryRow(headline: story.listHeadline) {
					onOpenStory(story, record)
				}
			}
		}
	}

	func toggleExpanded(_ record: StoryNotificationRecord) {
		withAnimation {
			if expandedRecordIDs.contains(record.id) {
				expandedRecordIDs.remove(record.id)
			} else {
				expandedRecordIDs.insert(record.id)
			}
		}
	}

	/// Remembers what is unseen, so its dots stay while the list is showing, and marks everything seen.
	func markAllSeen() {
		let center = StoryNotificationCenter.shared
		let unseenIDs = center.records.filter { !$0.isSeen }.map(\.id)
		guard !unseenIDs.isEmpty else {
			return
		}
		unseenRecordIDs.formUnion(unseenIDs)
		center.markAllSeen()
	}

	func showHighlightedRecord(with proxy: ScrollViewProxy) async {
		guard let highlightedRecordID else {
			return
		}
		guard let record = StoryNotificationCenter.shared.records.first(where: { $0.id == highlightedRecordID }) else {
			return
		}
		if record.storyIDs.count > 1 {
			expandedRecordIDs.insert(record.id)
		}
		// The list lays its rows out first.
		try? await Task.sleep(for: .milliseconds(300))
		guard !Task.isCancelled else {
			return
		}
		withAnimation {
			proxy.scrollTo(record.id, anchor: .top)
		}
	}
}

// MARK: - Days

/// The notifications of one day, newest first.
private struct StoryNotificationDay: Identifiable {

	/// The start of the day.
	let id: Date
	let title: String
	let records: [StoryNotificationRecord]

	/// `records`, which are newest first, by day: Today, Yesterday, then each day by its date.
	static func days(of records: [StoryNotificationRecord], now: Date, calendar: Calendar = .current) -> [StoryNotificationDay] {
		var days = [StoryNotificationDay]()
		var dayStart: Date?
		var dayRecords = [StoryNotificationRecord]()

		func finishDay() {
			if let dayStart, !dayRecords.isEmpty {
				days.append(StoryNotificationDay(id: dayStart, title: title(forDayStarting: dayStart, now: now, calendar: calendar), records: dayRecords))
			}
			dayRecords = []
		}

		for record in records {
			let recordDayStart = calendar.startOfDay(for: record.date)
			if recordDayStart != dayStart {
				finishDay()
				dayStart = recordDayStart
			}
			dayRecords.append(record)
		}
		finishDay()
		return days
	}

	static func title(forDayStarting dayStart: Date, now: Date, calendar: Calendar) -> String {
		let today = calendar.startOfDay(for: now)
		if dayStart >= today {
			return StoryNotificationUIStrings.today
		}
		if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), dayStart >= yesterday {
			return StoryNotificationUIStrings.yesterday
		}
		return dayStart.formatted(.dateTime.weekday(.wide).month(.wide).day())
	}

	/// Today, how long ago: "48m", "4h". On an earlier day, the time of day, since the header gives the day.
	static func timeText(for date: Date, now: Date, calendar: Calendar = .current) -> String {
		guard calendar.isDate(date, inSameDayAs: now) else {
			return date.formatted(date: .omitted, time: .shortened)
		}
		let seconds = Int(now.timeIntervalSince(date))
		guard seconds >= 60 else {
			return StoryNotificationUIStrings.now
		}
		let style = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes], width: .narrow, maximumUnitCount: 1)
		return Duration.seconds(seconds).formatted(style)
	}
}

/// A day's header, in the secondary style: not bold, not in capitals.
private struct StoryNotificationDayHeader: View {

	let title: String

	@ScaledMetric(relativeTo: .footnote) private var fontSize: CGFloat = 13.0

	var body: some View {
		Text(verbatim: title)
			.font(.system(size: fontSize))
			.foregroundStyle(Color.secondary)
			.textCase(nil)
			.accessibilityAddTraits(.isHeader)
	}
}

// MARK: - Rows

private extension StoryNotificationKind {

	var listSymbolName: String {
		switch self {
		case .savedStoryUpdate:
			"bookmark"
		case .followedTopics:
			"number"
		case .coverageGap:
			"circle.lefthalf.filled"
		case .bigStory:
			"square.stack.3d.up"
		case .digest:
			"sun.max"
		}
	}
}

/// The sizes the rows share. They follow Dynamic Type.
private enum StoryNotificationRowMetrics {
	static let tileSize: CGFloat = 36.0
	static let tileSpacing: CGFloat = 12.0
	static let dotSize: CGFloat = 8.0
}

/// A notification: its kind's tile, why it was sent with the time trailing, the headline and a line of context.
private struct StoryNotificationRow: View {

	let record: StoryNotificationRecord
	let timeText: String
	let isUnseen: Bool
	/// False when none of its stories exists any more: the row is dimmed and does nothing.
	let isAvailable: Bool
	/// Nil for a notification of one story, which has nothing to open in place.
	let isExpanded: Bool?
	let action: () -> Void

	@ScaledMetric(relativeTo: .footnote) private var whyFontSize: CGFloat = 13.0
	@ScaledMetric(relativeTo: .callout) private var headlineFontSize: CGFloat = 16.0
	@ScaledMetric(relativeTo: .subheadline) private var detailFontSize: CGFloat = 14.0
	@ScaledMetric(relativeTo: .callout) private var tileSize: CGFloat = StoryNotificationRowMetrics.tileSize
	@ScaledMetric(relativeTo: .callout) private var symbolSize: CGFloat = 17.0

	var body: some View {
		Button(action: action) {
			HStack(alignment: .top, spacing: StoryNotificationRowMetrics.tileSpacing) {
				tile
				VStack(alignment: .leading, spacing: 1.0) {
					whyLine
					Text(verbatim: record.headline)
						.font(.system(size: headlineFontSize, weight: .semibold))
						.foregroundStyle(Color.primary)
					if let detail = record.detail, !detail.isEmpty {
						Text(verbatim: detail)
							.font(.system(size: detailFontSize))
							.foregroundStyle(Color.secondary)
					}
				}
				.multilineTextAlignment(.leading)
				.frame(maxWidth: .infinity, alignment: .leading)
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.disabled(!isAvailable)
		.opacity(isAvailable ? 1.0 : 0.45)
		.overlay(alignment: .topLeading) {
			if isUnseen {
				unseenDot
			}
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: accessibilityLabel))
		.accessibilityValue(Text(verbatim: accessibilityValue))
		.accessibilityAddTraits(.isButton)
		.accessibilityAction {
			if isAvailable {
				action()
			}
		}
	}

	private var tile: some View {
		RoundedRectangle(cornerRadius: 10.0, style: .continuous)
			.fill(TintShapeStyle().opacity(0.13))
			.frame(width: tileSize, height: tileSize)
			.overlay {
				Image(systemName: record.kind.listSymbolName)
					.font(.system(size: symbolSize, weight: .medium))
					.foregroundStyle(TintShapeStyle())
			}
			.accessibilityHidden(true)
	}

	private var whyLine: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			Text(verbatim: record.title)
				.frame(maxWidth: .infinity, alignment: .leading)
			Text(verbatim: timeText)
				.monospacedDigit()
				.lineLimit(1)
				.layoutPriority(1.0)
			if let isExpanded {
				Image(systemName: "chevron.forward")
					.font(.system(size: whyFontSize * 0.85, weight: .semibold))
					.rotationEffect(.degrees(isExpanded ? 90.0 : 0.0))
			}
		}
		.font(.system(size: whyFontSize))
		.foregroundStyle(Color.secondary)
	}

	/// In the row's leading margin, level with the middle of the tile.
	private var unseenDot: some View {
		let dotSize = StoryNotificationRowMetrics.dotSize
		return Circle()
			.fill(TintShapeStyle())
			.frame(width: dotSize, height: dotSize)
			.offset(x: -14.0, y: (tileSize - dotSize) / 2.0)
			.accessibilityHidden(true)
	}

	/// The kind, why, the headline, the context line, the time, and "Unseen".
	private var accessibilityLabel: String {
		var parts = [StoryNotificationUIStrings.accessibilityKind(record.kind), record.title, record.headline]
		if let detail = record.detail, !detail.isEmpty {
			parts.append(detail)
		}
		parts.append(timeText)
		if isUnseen {
			parts.append(StoryNotificationUIStrings.accessibilityUnseen)
		}
		if !isAvailable {
			parts.append(StoryNotificationUIStrings.accessibilityNoLongerAvailable)
		}
		return parts.joined(separator: ", ")
	}

	private var accessibilityValue: String {
		guard let isExpanded else {
			return ""
		}
		return isExpanded ? StoryNotificationUIStrings.accessibilityExpanded : StoryNotificationUIStrings.accessibilityCollapsed
	}
}

/// One story of an open notification, under the notification's text.
private struct StoryNotificationStoryRow: View {

	let headline: String
	let action: () -> Void

	@ScaledMetric(relativeTo: .subheadline) private var fontSize: CGFloat = 15.0
	@ScaledMetric(relativeTo: .callout) private var tileSize: CGFloat = StoryNotificationRowMetrics.tileSize

	var body: some View {
		Button(action: action) {
			HStack(spacing: 8.0) {
				Text(verbatim: headline)
					.font(.system(size: fontSize))
					.foregroundStyle(Color.primary)
					.multilineTextAlignment(.leading)
					.lineLimit(3)
					.frame(maxWidth: .infinity, alignment: .leading)
				Image(systemName: "chevron.forward")
					.font(.footnote.weight(.semibold))
					.foregroundStyle(.tertiary)
					.accessibilityHidden(true)
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.listRowInsets(EdgeInsets(top: 10.0, leading: 22.0 + tileSize + StoryNotificationRowMetrics.tileSpacing, bottom: 10.0, trailing: 16.0))
	}
}

// MARK: - The empty list

private struct StoryNotificationsEmptyView: View {

	/// The system has notifications turned off for the app.
	let isDenied: Bool
	let onOpenSettings: () -> Void
	let onChooseTopics: () -> Void

	@ScaledMetric(relativeTo: .title2) private var symbolSize: CGFloat = 54.0

	var body: some View {
		ScrollView {
			VStack(spacing: 8.0) {
				Image(systemName: "bell")
					.font(.system(size: symbolSize, weight: .light))
					.foregroundStyle(.tertiary)
					.padding(.bottom, 6.0)
					.accessibilityHidden(true)
				Text(verbatim: StoryNotificationUIStrings.emptyTitle)
					.font(.title2.bold())
					.accessibilityAddTraits(.isHeader)
				Text(verbatim: StoryNotificationUIStrings.emptyMessage)
					.font(.subheadline)
					.foregroundStyle(Color.secondary)
				if isDenied {
					Text(verbatim: StoryNotificationUIStrings.notificationsAreOff)
						.font(.subheadline)
						.foregroundStyle(Color.secondary)
				}
				Button(action: onChooseTopics) {
					Text(verbatim: StoryNotificationUIStrings.chooseTopics)
						.fontWeight(.semibold)
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.buttonBorderShape(.capsule)
				.controlSize(.large)
				.padding(.top, 12.0)
				Button(action: onOpenSettings) {
					Text(verbatim: isDenied ? StoryNotificationUIStrings.openSettings : StoryNotificationUIStrings.notificationSettings)
						.frame(minHeight: 44.0)
						.contentShape(Rectangle())
				}
				.buttonStyle(.borderless)
			}
			.multilineTextAlignment(.center)
			.frame(maxWidth: 420.0)
			.padding(.horizontal, 36.0)
			.padding(.top, 48.0)
			.padding(.bottom, 24.0)
			.frame(maxWidth: .infinity)
		}
	}
}
