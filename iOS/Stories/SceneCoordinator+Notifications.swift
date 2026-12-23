//
//  SceneCoordinator+Notifications.swift
//  Wireloom
//
//  The Notifications list as a sheet with Done: from the bell in Stories and
//  Coverage Gaps, and from a tapped notification of several stories, where it
//  opens at that notification (Technotes/Wireloom12Design.md, section 2).
//  The gear pushes the Notifications settings inside the sheet. Before it,
//  a menu has Mark All as Read and Delete All (Wireloom12Design.md, section 7).
//

import UIKit
import SwiftUI
import UserNotifications
import StoryKit

extension SceneCoordinator {

	/// Shows the Notifications list as a sheet. With `recordID`, it scrolls to that notification and opens it to its stories.
	func showNotifications(recordID: String? = nil) {
		// The coordinator of the tab on screen presents it.
		if let router, router.presentingCoordinator !== self {
			router.presentingCoordinator.showNotifications(recordID: recordID)
			return
		}

		// Already showing in this window: the list there goes to the notification.
		let shownSheet = NotificationsSheetReference.shown
		if let controller = shownSheet.controller, let model = shownSheet.model, controller.presentingViewController != nil, !controller.isBeingDismissed,
		   let window = controller.viewIfLoaded?.window, window === frontmostPresenter.viewIfLoaded?.window {
			if let recordID {
				model.showList(highlighting: recordID)
			}
			return
		}

		let sheet = NotificationsSheetReference()
		let model = NotificationsSheetModel(highlightedRecordID: recordID)
		let notificationsView = NotificationsSheetView(
			model: model,
			onOpenStory: { [weak self] story, record in
				// The sheet closes, then the story opens in Stories, or in Coverage Gaps for a gap.
				sheet.dismiss {
					self?.showStoryFromNotifications(story, record: record)
				}
			},
			onChooseTopics: { [weak self] in
				sheet.dismiss {
					self?.showTopics()
				}
			}
		)

		// A tall sheet on iPad, as Settings is.
		let hostingController = TallSheet.hostingController(rootView: notificationsView, presenter: frontmostPresenter, phoneContentSize: nil)
		sheet.controller = hostingController
		shownSheet.controller = hostingController
		shownSheet.model = model
		present(hostingController)
	}
}

extension SceneRouter {

	/// A tapped notification of several stories, and one whose story is gone, open the
	/// Notifications list (`StoryNotificationCenter.openNotificationsList`). Called once, at the router's start.
	func installNotificationsListOpener() {
		StoryNotificationCenter.shared.openNotificationsList = { [weak self] recordID in
			self?.presentingCoordinator.showNotifications(recordID: recordID)
		}
	}
}

private extension SceneCoordinator {

	/// Opens a story the way its notification does (`SceneRouter.open(_:)`): in Stories, or in
	/// Coverage Gaps for a coverage gap's notification while the story still has the gap.
	func showStoryFromNotifications(_ story: Story, record: StoryNotificationRecord) {
		guard let router else {
			let member = story.leadMember
			handleTopStoriesWidgetLink(WidgetDeepLink.storyArticle(id: member.articleID, accountID: member.accountID).url)
			return
		}
		router.open(.story(storyID: story.id, kind: record.kind, recordID: record.id))
	}
}

// MARK: - The sheet

/// A Notifications sheet's controller, for the list's own actions to close it.
@MainActor private final class NotificationsSheetReference {

	/// The sheet presented last, and its model, for a second request while it is still up.
	static let shown = NotificationsSheetReference()

	weak var controller: UIViewController?
	weak var model: NotificationsSheetModel?

	/// Dismisses the sheet and then runs `completion`; runs it at once when the sheet is not up.
	func dismiss(then completion: @escaping @MainActor () -> Void) {
		guard let controller, controller.presentingViewController != nil else {
			completion()
			return
		}
		controller.dismiss(animated: true) {
			completion()
		}
	}
}

/// What the sheet shows: which notification the list goes to, and whether the settings are pushed over it.
@MainActor @Observable private final class NotificationsSheetModel {

	var highlightedRecordID: String?
	var isShowingSettings = false

	init(highlightedRecordID: String?) {
		self.highlightedRecordID = highlightedRecordID
	}

	func showList(highlighting recordID: String) {
		isShowingSettings = false
		highlightedRecordID = recordID
	}
}

/// The list in its own navigation stack: the large title, Done, the menu with Mark All as Read and Delete All,
/// and the gear that pushes the Notifications settings.
private struct NotificationsSheetView: View {

	let model: NotificationsSheetModel
	let onOpenStory: (Story, StoryNotificationRecord) -> Void
	let onChooseTopics: () -> Void

	@Environment(\.dismiss) private var dismiss
	@Environment(\.openURL) private var openURL
	/// What the menu's items do. The list shows Delete All's confirmation.
	@State private var listActions = StoryNotificationsListActions()

	var body: some View {
		@Bindable var model = model
		NavigationStack {
			StoryNotificationsListView(
				highlightedRecordID: model.highlightedRecordID,
				onOpenStory: onOpenStory,
				onOpenSettings: {
					openSettings()
				},
				onChooseTopics: onChooseTopics,
				actions: listActions
			)
			.navigationTitle(StoryNotificationUIStrings.title)
			.navigationBarTitleDisplayMode(.large)
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					doneButton
				}
				ToolbarItemGroup(placement: .topBarTrailing) {
					Menu {
						StoryNotificationsListMenuItems(actions: listActions)
					} label: {
						Label(StoryNotificationUIStrings.moreActions, systemImage: "ellipsis")
					}
					Button {
						model.isShowingSettings = true
					} label: {
						Label(StoryNotificationUIStrings.notificationSettings, systemImage: "gearshape")
					}
				}
			}
			.navigationDestination(isPresented: $model.isShowingSettings) {
				NotificationsSettingsView()
			}
		}
		.settingsAccentTint()
	}

	@ViewBuilder private var doneButton: some View {
		if #available(iOS 26, *) {
			Button(StoryNotificationUIStrings.done, systemImage: "checkmark") {
				dismiss()
			}
		} else {
			Button(StoryNotificationUIStrings.done) {
				dismiss()
			}
		}
	}

	/// The empty list's second button: the Notifications settings, or the system's
	/// while it has notifications turned off for the app.
	private func openSettings() {
		if StoryNotificationCenter.shared.authorizationStatus == .denied {
			NotificationsSettingsView.openSystemNotificationSettings(with: openURL)
		} else {
			model.isShowingSettings = true
		}
	}
}
