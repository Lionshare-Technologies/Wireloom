//
//  NotificationsPreferencesView.swift
//  Wireloom
//
//  The Notifications pane in Settings (Technotes/Wireloom12Design.md,
//  section 6): a form with, when the system has notifications off for
//  Wireloom, a line saying so and a button to System Settings; a checkbox
//  and a waiting time for each kind of notification; the Morning Digest and
//  its time; and Feeds That Always Notify, chosen in a sheet.
//

import SwiftUI
import Account
import Images

struct NotificationsPreferencesView: View {

	@Bindable var model: NotificationsPreferencesModel

	var body: some View {
		Form {
			if model.notificationsAreOff {
				Section {
					HStack {
						Text(verbatim: NotificationsPreferencesStrings.notificationsOff)
						Spacer()
						Button(NotificationsPreferencesStrings.openSystemSettings) {
							model.openSystemSettings()
						}
					}
				}
			}

			Section {
				ForEach(NotificationsPreferencesModel.kinds, id: \.self) { kind in
					kindRow(kind)
				}
			} header: {
				Text(verbatim: NotificationsPreferencesStrings.kindsHeader)
			} footer: {
				footer(NotificationsPreferencesStrings.kindsFooter)
			}

			Section {
				digestRow
			} header: {
				Text(verbatim: NotificationsPreferencesStrings.digestHeader)
			} footer: {
				footer(NotificationsPreferencesStrings.digestFooter)
			}

			Section {
				feedsRow
			} footer: {
				footer(NotificationsPreferencesStrings.feedsFooter)
			}
		}
		.formStyle(.grouped)
		.sheet(isPresented: $model.isShowingFeeds) {
			NotifyingFeedsSheetView(model: model)
		}
	}
}

private extension NotificationsPreferencesView {

	func footer(_ text: String) -> some View {
		Text(verbatim: text)
			.frame(maxWidth: .infinity, alignment: .leading)
	}

	/// A checkbox with the kind's name and, trailing, its waiting time.
	func kindRow(_ kind: StoryNotificationKind) -> some View {
		let name = NotificationsPreferencesStrings.name(for: kind)
		return HStack {
			Toggle(isOn: isEnabled(kind)) {
				Text(verbatim: name)
			}
			.toggleStyle(.checkbox)
			Spacer()
			Picker(selection: cooldown(for: kind)) {
				ForEach(StoryNotificationCooldown.allCases, id: \.self) { cooldown in
					Text(verbatim: NotificationsPreferencesStrings.name(for: cooldown))
						.tag(cooldown)
				}
			} label: {
				Text(verbatim: name)
			}
			.labelsHidden()
			.fixedSize()
			.disabled(!model.isEnabled(kind))
		}
	}

	var digestRow: some View {
		HStack {
			Toggle(isOn: digestIsOn) {
				Text(verbatim: NotificationsPreferencesStrings.digest)
			}
			.toggleStyle(.checkbox)
			Spacer()
			DatePicker(selection: digestDate, displayedComponents: .hourAndMinute) {
				Text(verbatim: NotificationsPreferencesStrings.digestTime)
			}
			.datePickerStyle(.stepperField)
			.labelsHidden()
			.fixedSize()
			.disabled(!model.digestIsOn)
		}
	}

	var feedsRow: some View {
		HStack {
			Text(verbatim: NotificationsPreferencesStrings.feeds)
			Spacer()
			Text(verbatim: model.alwaysNotifyingFeedCount.formatted())
				.foregroundStyle(.secondary)
				.monospacedDigit()
				.accessibilityLabel(Text(verbatim: NotificationsPreferencesStrings.feeds))
				.accessibilityValue(Text(verbatim: model.alwaysNotifyingFeedCount.formatted()))
			Button(NotificationsPreferencesStrings.chooseFeeds) {
				model.showFeeds()
			}
			.accessibilityLabel(Text(verbatim: NotificationsPreferencesStrings.chooseFeedsAccessibilityLabel))
		}
	}

	func isEnabled(_ kind: StoryNotificationKind) -> Binding<Bool> {
		Binding {
			model.isEnabled(kind)
		} set: { isEnabled in
			model.setEnabled(isEnabled, for: kind)
		}
	}

	func cooldown(for kind: StoryNotificationKind) -> Binding<StoryNotificationCooldown> {
		Binding {
			model.cooldown(for: kind)
		} set: { cooldown in
			model.setCooldown(cooldown, for: kind)
		}
	}

	var digestIsOn: Binding<Bool> {
		Binding {
			model.digestIsOn
		} set: { isOn in
			model.setDigestIsOn(isOn)
		}
	}

	var digestDate: Binding<Date> {
		Binding {
			model.digestDate
		} set: { date in
			model.setDigestDate(date)
		}
	}
}

// MARK: - NotifyingFeedsSheetView

/// Feeds That Always Notify: every feed, grouped by account, with a checkbox each.
struct NotifyingFeedsSheetView: View {

	@Bindable var model: NotificationsPreferencesModel

	private static let iconSize: CGFloat = 16.0

	var body: some View {
		VStack(spacing: 0.0) {
			Text(verbatim: NotificationsPreferencesStrings.feeds)
				.font(.headline)
				.padding(12.0)
			List {
				ForEach(model.feedSections) { section in
					Section {
						ForEach(section.rows) { row in
							feedRow(row)
						}
					} header: {
						Text(verbatim: section.accountName)
					}
				}
			}
			Divider()
			HStack {
				Spacer()
				Button(NotificationsPreferencesStrings.done) {
					model.isShowingFeeds = false
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 480.0, height: 520.0)
		.alert(Text(verbatim: NotificationsPreferencesStrings.notificationsOff), isPresented: $model.isShowingNotificationsOffAlert) {
			Button(NotificationsPreferencesStrings.openSystemSettings) {
				model.openSystemSettings()
			}
			Button(NotificationsPreferencesStrings.cancel, role: .cancel) {
			}
		}
	}
}

private extension NotifyingFeedsSheetView {

	func feedRow(_ row: NotifyingFeedRow) -> some View {
		Toggle(isOn: notifies(row)) {
			HStack(spacing: 6.0) {
				if let icon = icon(for: row) {
					Image(nsImage: icon)
						.resizable()
						.aspectRatio(contentMode: .fit)
						.frame(width: Self.iconSize, height: Self.iconSize)
						.clipShape(RoundedRectangle(cornerRadius: 3.0))
						.accessibilityHidden(true)
				}
				Text(verbatim: row.name)
					.lineLimit(1)
					.truncationMode(.tail)
			}
		}
		.toggleStyle(.checkbox)
	}

	/// The feed's icon when the cache has it; rows are made as they scroll into view.
	func icon(for row: NotifyingFeedRow) -> NSImage? {
		guard let feed = AccountManager.shared.existingAccount(accountID: row.accountID)?.existingFeed(withFeedID: row.feedID) else {
			return nil
		}
		return IconImageCache.shared.imageForFeed(feed)?.image
	}

	func notifies(_ row: NotifyingFeedRow) -> Binding<Bool> {
		Binding {
			row.isOn
		} set: { notifies in
			model.setNotifies(notifies, for: row)
		}
	}
}
