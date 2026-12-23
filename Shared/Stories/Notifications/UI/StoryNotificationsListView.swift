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
//  notification, the digest) opens in place to its stories.
//
//  Seen and read are two states (Technotes/Wireloom12Design.md, section 7).
//  Showing the list marks everything seen, which clears the bell's dot and
//  the badge. A row is unread, with its dot and a semibold headline, until
//  its story is opened, it is opened in place, or the reader marks it read.
//  Rows are deleted and marked by swipe and from their context menu. Mark All
//  as Read and Delete All belong to a menu whoever shows the list places:
//  see `StoryNotificationsListActions`.
//

import SwiftUI
import UserNotifications
import RSCore
import Articles
import Account
import Images
import StoryKit

// MARK: - The list's menu

/// Mark All as Read and Delete All, for the menu button that whoever shows the
/// list puts in its toolbar or header. Make one, give it to the list
/// (`StoryNotificationsListView(…, actions:)`), and call it from the menu's
/// items; `StoryNotificationsListMenuItems` is those items in SwiftUI.
/// Delete All asks first: the list shows the confirmation.
@MainActor @Observable final class StoryNotificationsListActions {

	/// True while the list is asking whether to delete every notification.
	var isConfirmingDeleteAll = false

	init() {
	}

	/// False when nothing is unread: Mark All as Read is disabled.
	var canMarkAllRead: Bool {
		StoryNotificationCenter.shared.unreadCount > 0
	}

	/// False when there are no notifications: Delete All is disabled.
	var canDeleteAll: Bool {
		!StoryNotificationCenter.shared.records.isEmpty
	}

	func markAllRead() {
		StoryNotificationCenter.shared.markAllRead()
	}

	/// Asks first, in the list: "Delete All Notifications?" with Delete All and Cancel.
	func deleteAll() {
		guard canDeleteAll else {
			return
		}
		isConfirmingDeleteAll = true
	}
}

/// The items of the list's menu, for a SwiftUI `Menu`: Mark All as Read, and Delete All.
struct StoryNotificationsListMenuItems: View {

	let actions: StoryNotificationsListActions

	var body: some View {
		Button {
			actions.markAllRead()
		} label: {
			Label(StoryNotificationUIStrings.markAllAsRead, systemImage: "checkmark")
		}
		.disabled(!actions.canMarkAllRead)
		Button(role: .destructive) {
			actions.deleteAll()
		} label: {
			Label(StoryNotificationUIStrings.deleteAll, systemImage: "trash")
		}
		.disabled(!actions.canDeleteAll)
	}
}

// MARK: - The list

struct StoryNotificationsListView: View {

	private let highlightedRecordID: String?
	private let onOpenStory: (Story, StoryNotificationRecord) -> Void
	private let onOpenSettings: () -> Void
	private let onChooseTopics: () -> Void
	private let suppliedActions: StoryNotificationsListActions?

	/// Used when the caller supplies no actions, so the list is the same either way.
	@State private var ownActions = StoryNotificationsListActions()
	@State private var expandedRecordIDs = Set<String>()

	/// `highlightedRecordID`: the list scrolls to that notification and opens it to its stories.
	/// `onOpenStory`: a story was chosen; the caller closes the list and shows the story.
	/// `onOpenSettings`: the empty list's second button. It reads Notification Settings and the
	/// caller shows the Notifications settings; while the system has notifications off for the app
	/// (`StoryNotificationCenter.authorizationStatus` is `.denied`) it reads Open Settings and the
	/// caller opens the system's settings for the app.
	/// `onChooseTopics`: the empty list's first button; the caller shows the Topics screen.
	/// `actions`: what the caller's menu button calls for Mark All as Read and Delete All. The
	/// list shows Delete All's confirmation. Without it the list has no such menu.
	init(highlightedRecordID: String? = nil, onOpenStory: @escaping (Story, StoryNotificationRecord) -> Void, onOpenSettings: @escaping () -> Void, onChooseTopics: @escaping () -> Void, actions: StoryNotificationsListActions? = nil) {
		self.highlightedRecordID = highlightedRecordID
		self.onOpenStory = onOpenStory
		self.onOpenSettings = onOpenSettings
		self.onChooseTopics = onChooseTopics
		self.suppliedActions = actions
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
			// One that arrives while the list is showing is seen too. It stays unread.
			markAllSeen()
		}
		.confirmationDialog(StoryNotificationUIStrings.deleteAllConfirmationTitle, isPresented: isConfirmingDeleteAll, titleVisibility: .visible) {
			Button(StoryNotificationUIStrings.deleteAll, role: .destructive) {
				StoryNotificationCenter.shared.deleteAll()
			}
			Button(StoryNotificationUIStrings.cancel, role: .cancel) {
			}
		}
	}
}

// MARK: - Private

private extension StoryNotificationsListView {

	static let rowInsets = EdgeInsets(top: 12.0, leading: 22.0, bottom: 12.0, trailing: 16.0)

	var actions: StoryNotificationsListActions {
		suppliedActions ?? ownActions
	}

	var isConfirmingDeleteAll: Binding<Bool> {
		let listActions = actions
		return Binding {
			listActions.isConfirmingDeleteAll
		} set: { isPresented in
			listActions.isConfirmingDeleteAll = isPresented
		}
	}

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
		// A notification of one story has that story's picture.
		let singleStory = record.storyIDs.count == 1 ? stories.first : nil

		StoryNotificationRow(
			record: record,
			timeText: StoryNotificationDay.timeText(for: record.date, now: now),
			isAvailable: !stories.isEmpty,
			isExpanded: isExpandable ? isExpanded : nil,
			pictureStory: singleStory
		) {
			open(record, stories: stories, isExpandable: isExpandable)
		}
		.swipeActions(edge: .trailing, allowsFullSwipe: true) {
			Button(role: .destructive) {
				delete(record)
			} label: {
				Label(StoryNotificationUIStrings.delete, systemImage: "trash")
			}
		}
		.swipeActions(edge: .leading, allowsFullSwipe: true) {
			Button {
				StoryNotificationCenter.shared.setRead(!record.isRead, recordID: record.id)
			} label: {
				Label(record.isRead ? StoryNotificationUIStrings.markAsUnread : StoryNotificationUIStrings.markAsRead, systemImage: record.isRead ? "envelope.badge" : "envelope.open")
			}
			.tint(Color.accentColor)
		}
		.contextMenu {
			contextMenuItems(for: record, stories: stories, isExpandable: isExpandable, singleStory: singleStory)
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

	/// Open; Mark as Read or Unread; Save Story, for one story; Delete; and for a topic's notification, turning the topic's notifications off.
	@ViewBuilder func contextMenuItems(for record: StoryNotificationRecord, stories: [Story], isExpandable: Bool, singleStory: Story?) -> some View {
		Button {
			open(record, stories: stories, isExpandable: isExpandable)
		} label: {
			Label(StoryNotificationUIStrings.open, systemImage: "arrow.up.forward.square")
		}
		.disabled(stories.isEmpty)
		Button {
			StoryNotificationCenter.shared.setRead(!record.isRead, recordID: record.id)
		} label: {
			Label(record.isRead ? StoryNotificationUIStrings.markAsUnread : StoryNotificationUIStrings.markAsRead, systemImage: record.isRead ? "envelope.badge" : "envelope.open")
		}
		if let singleStory {
			let isSaved = SavedStories.shared.isSaved(singleStory)
			Button {
				SavedStories.shared.setSaved(!isSaved, for: singleStory)
			} label: {
				Label(isSaved ? StoryReadingStrings.removeFromSavedTitle : StoryReadingStrings.saveStoryTitle, systemImage: isSaved ? StoryReadingStrings.removeFromSavedSymbolName : StoryReadingStrings.notSavedSymbolName)
			}
		}
		Button(role: .destructive) {
			delete(record)
		} label: {
			Label(StoryNotificationUIStrings.delete, systemImage: "trash")
		}
		if let topicID = record.topicID, let topic = TopicStore.shared.topic(withID: topicID) {
			Divider()
			Button {
				StoryNotificationCenter.shared.setNotificationLevel(.none, forTopicID: topicID)
			} label: {
				Label(StoryNotificationUIStrings.turnOffNotifications(forTopicNamed: topic.name), systemImage: "bell.slash")
			}
			.disabled(StoryNotificationCenter.shared.notificationLevel(forTopicID: topicID) == .none)
		}
	}

	/// A notification of one story is read and its story opens. One of several opens in place, which reads it, or closes.
	func open(_ record: StoryNotificationRecord, stories: [Story], isExpandable: Bool) {
		if isExpandable {
			toggleExpanded(record)
		} else if let story = stories.first {
			StoryNotificationCenter.shared.setRead(true, recordID: record.id)
			onOpenStory(story, record)
		}
	}

	func toggleExpanded(_ record: StoryNotificationRecord) {
		let isExpanding = !expandedRecordIDs.contains(record.id)
		withAnimation {
			if isExpanding {
				expandedRecordIDs.insert(record.id)
			} else {
				expandedRecordIDs.remove(record.id)
			}
		}
		if isExpanding && !record.isRead {
			StoryNotificationCenter.shared.setRead(true, recordID: record.id)
		}
	}

	func delete(_ record: StoryNotificationRecord) {
		expandedRecordIDs.remove(record.id)
		withAnimation {
			StoryNotificationCenter.shared.delete(recordID: record.id)
		}
	}

	/// Marks everything seen, which clears the bell's dot and the badge. What is unread stays unread.
	func markAllSeen() {
		let center = StoryNotificationCenter.shared
		guard center.unseenCount > 0 else {
			return
		}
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
			// Opened in place, so it is read.
			expandedRecordIDs.insert(record.id)
			if !record.isRead {
				StoryNotificationCenter.shared.setRead(true, recordID: record.id)
			}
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
	static let pictureSize: CGFloat = 52.0
	static let pictureCornerRadius: CGFloat = 9.0
	/// The opacity of a read notification's text.
	static let readTextOpacity = 0.62
}

/// A notification: its kind's tile, why it was sent with the time trailing, the headline, a line of context,
/// and its story's picture trailing. Unread, it has a dot and a semibold headline; read, its text is quieter.
private struct StoryNotificationRow: View {

	let record: StoryNotificationRecord
	let timeText: String
	/// False when none of its stories exists any more: the row is dimmed and does nothing.
	let isAvailable: Bool
	/// Nil for a notification of one story, which has nothing to open in place.
	let isExpanded: Bool?
	/// The story whose picture the row shows when it has one. Nil for a notification of several stories.
	let pictureStory: Story?
	let action: () -> Void

	@ScaledMetric(relativeTo: .footnote) private var whyFontSize: CGFloat = 13.0
	@ScaledMetric(relativeTo: .callout) private var headlineFontSize: CGFloat = 16.0
	@ScaledMetric(relativeTo: .subheadline) private var detailFontSize: CGFloat = 14.0
	@ScaledMetric(relativeTo: .callout) private var tileSize: CGFloat = StoryNotificationRowMetrics.tileSize
	@ScaledMetric(relativeTo: .callout) private var symbolSize: CGFloat = 17.0
	/// Where the story's picture is. Nil until it is looked up, and when the story has none.
	@State private var picture: StoryNotificationPictureSource?

	var body: some View {
		Button(action: action) {
			HStack(alignment: .top, spacing: StoryNotificationRowMetrics.tileSpacing) {
				tile
				VStack(alignment: .leading, spacing: 1.0) {
					whyLine
					Text(verbatim: record.headline)
						.font(.system(size: headlineFontSize, weight: isUnread ? .semibold : .regular))
						.foregroundStyle(Color.primary)
					if let detail = record.detail, !detail.isEmpty {
						Text(verbatim: detail)
							.font(.system(size: detailFontSize))
							.foregroundStyle(Color.secondary)
					}
				}
				.multilineTextAlignment(.leading)
				.frame(maxWidth: .infinity, alignment: .leading)
				.opacity(isUnread ? 1.0 : StoryNotificationRowMetrics.readTextOpacity)
				if let picture {
					StoryNotificationPicture(source: picture) {
						// It cannot be loaded: the row is as one with no picture.
						self.picture = nil
					}
				}
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.disabled(!isAvailable)
		.opacity(isAvailable ? 1.0 : 0.45)
		.overlay(alignment: .topLeading) {
			if isUnread {
				unreadDot
			}
		}
		.task(id: pictureStory?.id) {
			if let pictureStory {
				picture = StoryNotificationPictureSource(story: pictureStory)
			} else {
				picture = nil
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

	private var isUnread: Bool {
		!record.isRead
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
	private var unreadDot: some View {
		let dotSize = StoryNotificationRowMetrics.dotSize
		return Circle()
			.fill(TintShapeStyle())
			.frame(width: dotSize, height: dotSize)
			.offset(x: -14.0, y: (tileSize - dotSize) / 2.0)
			.accessibilityHidden(true)
	}

	/// The kind, why, the headline, the context line, the time, and "Unread".
	private var accessibilityLabel: String {
		var parts = [StoryNotificationUIStrings.accessibilityKind(record.kind), record.title, record.headline]
		if let detail = record.detail, !detail.isEmpty {
			parts.append(detail)
		}
		parts.append(timeText)
		if isUnread {
			parts.append(StoryNotificationUIStrings.accessibilityUnread)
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

/// Where the picture of a notification's story is: the timeline thumbnail of the article the Stories list
/// shows for the story, or of another of its articles (`StoryRowImageProvider`, as in the Stories list).
private struct StoryNotificationPictureSource: Equatable {

	let url: String
	/// For the activity log, as the timeline gives them.
	let feedName: String?
	let articleTitle: String?

	/// Nil when no article of the story has a picture.
	@MainActor init?(story: Story) {
		guard let article = StoryNotificationCenter.shared.listedArticle(for: story), let url = StoryRowImageProvider.shared.imageURL(for: article, mode: Self.mode) else {
			return nil
		}
		self.url = url
		self.feedName = article.feed?.nameForDisplay
		self.articleTitle = article.title
	}

	static let mode = ThumbnailMode.small
}

/// The picture of a notification's story, trailing in its row. `ThumbnailDownloader` loads it, as it
/// loads every timeline thumbnail, and says when it is ready; until then the picture's place is filled.
private struct StoryNotificationPicture: View {

	let source: StoryNotificationPictureSource
	/// The picture could not be downloaded or decoded.
	let onFailure: () -> Void

	@State private var image: RSImage?

	var body: some View {
		let size = StoryNotificationRowMetrics.pictureSize
		let shape = RoundedRectangle(cornerRadius: StoryNotificationRowMetrics.pictureCornerRadius, style: .continuous)
		ZStack {
			shape.fill(.quaternary)
			if let image {
				Self.picture(image)
					.resizable()
					.scaledToFill()
					.frame(width: size, height: size)
			}
		}
		.frame(width: size, height: size)
		.clipShape(shape)
		.accessibilityHidden(true)
		.task(id: source.url) {
			loadPicture()
		}
		.onReceive(NotificationCenter.default.publisher(for: .thumbnailDidBecomeAvailable)) { notification in
			if Self.url(of: notification) == source.url {
				loadPicture()
			}
		}
		.onReceive(NotificationCenter.default.publisher(for: .thumbnailDownloadDidFail)) { notification in
			if Self.url(of: notification) == source.url, image == nil {
				onFailure()
			}
		}
	}

	private static func url(of notification: Notification) -> String? {
		notification.userInfo?[ThumbnailDownloader.urlKey] as? String
	}

	private static func picture(_ image: RSImage) -> Image {
		#if os(macOS)
		Image(nsImage: image)
		#else
		Image(uiImage: image)
		#endif
	}

	/// The picture when it is ready. When it is not, the downloader fetches it and posts `.thumbnailDidBecomeAvailable`.
	private func loadPicture() {
		image = ThumbnailDownloader.shared.thumbnail(url: source.url, mode: StoryNotificationPictureSource.mode, feedName: source.feedName, articleTitle: source.articleTitle)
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
