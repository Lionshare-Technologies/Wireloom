//
//  CloudIntroductionModel.swift
//  Wireloom
//
//  The state behind the introduction's iCloud page (design 6.3), for both
//  platforms. Nothing is turned on by showing the page: the iCloud account
//  is added only by `useICloud()`, with the same calls as Settings > Add
//  Account > iCloud. With the switch on, the account on this device (On My
//  iPhone, On My Mac) is turned off once the iCloud account exists, and new
//  feeds then go to iCloud. It holds no view code.
//

import Foundation
import Observation
import Account
import RSCore

@MainActor @Observable final class CloudIntroductionModel {

	enum Availability: Sendable {
		/// Not known yet: `refreshAvailability()` has not finished.
		case checking
		case available
		/// iCloud cannot be used on this device right now (not signed in, or restricted).
		case unavailable
	}

	/// Whether the introduction has an iCloud page: only while Wireloom has
	/// no iCloud account, active or not.
	static var shouldShowPage: Bool {
		!AccountManager.shared.hasiCloudAccount
	}

	/// The switch's default: on when the local account has no feeds.
	static func turnsOffLocalAccountByDefault(localFeedCount: Int) -> Bool {
		localFeedCount == 0
	}

	private(set) var availability = Availability.checking

	/// The local account's name as the app shows it, such as On My iPhone.
	let localAccountName: String
	let localFeedCount: Int
	/// False when the local account is already off: there is nothing to turn off, so the switch is not shown.
	let showsLocalAccountSwitch: Bool
	/// Whether `useICloud()` turns off the local account.
	var turnsOffLocalAccount: Bool

	/// True while `useICloud()` runs.
	private(set) var isWorking = false
	/// Why the iCloud account could not be added. Shown on the page, not in an alert.
	private(set) var errorMessage: String?
	/// True once the page is done, by Use iCloud, Not Now or Continue. The page then moves on.
	private(set) var didFinish = false

	/// How long Use iCloud waits to learn whether iCloud can be used. A check
	/// that takes longer counts as iCloud not being available, so the buttons
	/// work again and the reader is never held on the page.
	static let availabilityTimeout: Duration = .seconds(15)

	init() {
		let localAccount = AccountManager.shared.defaultAccount
		localAccountName = localAccount.nameForDisplay
		localFeedCount = localAccount.flattenedFeeds().count
		showsLocalAccountSwitch = localAccount.isActive
		turnsOffLocalAccount = Self.turnsOffLocalAccountByDefault(localFeedCount: localFeedCount)
		// Someone who signs in to iCloud in Settings comes back to the page.
		NotificationCenter.default.addObserver(self, selector: #selector(handleAppDidBecomeActive(_:)), name: .appDidBecomeActive, object: nil)
	}

	var localAccountSwitchLabel: String {
		CloudIntroductionStrings.localAccountSwitchLabel(accountName: localAccountName)
	}

	var localAccountFooter: String {
		CloudIntroductionStrings.localAccountFooter(turnsOffLocalAccount: turnsOffLocalAccount, accountName: localAccountName, feedCount: localFeedCount)
	}

	/// Checks whether iCloud can be used, as Add Account does. The page calls
	/// this when it appears; it is called again whenever the app becomes active.
	func refreshAvailability() async {
		let isAvailable = await AccountManager.shared.isiCloudAvailable()
		availability = isAvailable ? .available : .unavailable
		if isAvailable {
			errorMessage = nil
		}
	}

	/// Adds the iCloud account, as Settings > Add Account > iCloud does. Then,
	/// if `turnsOffLocalAccount`, turns off the local account and makes iCloud
	/// where new feeds go. When iCloud cannot be used, nothing changes and
	/// `errorMessage` says why.
	func useICloud() async {
		guard !isWorking, !didFinish else {
			return
		}
		isWorking = true
		errorMessage = nil
		defer {
			isWorking = false
		}

		guard await Self.isiCloudAvailable(timeout: Self.availabilityTimeout) else {
			let error = AddCloudKitAccountError.iCloudUnavailable
			availability = .unavailable
			errorMessage = error.recoverySuggestion ?? error.localizedDescription
			return
		}

		let iCloudAccount = AccountManager.shared.createAccount(type: .cloudKit)
		iCloudAccount.isActive = true

		if turnsOffLocalAccount && showsLocalAccountSwitch && iCloudAccount.isActive {
			let localAccount = AccountManager.shared.defaultAccount
			// Feeds added from now on, including on Choose Your Sources, go to iCloud.
			if AppDefaults.addFeedAccountID == nil || AppDefaults.addFeedAccountID == localAccount.accountID {
				AddFeedDefaultContainer.saveDefaultContainer(iCloudAccount)
			}
			localAccount.isActive = false
		}

		finish()
	}

	/// Not Now, or Continue when iCloud cannot be used: the page ends and nothing changes.
	func notNow() {
		finish()
	}

	/// The page is on screen again, after the reader went back to it from a
	/// later page: its buttons work again, and finishing moves on again.
	func pageDidAppear() {
		guard didFinish, !isWorking else {
			return
		}
		didFinish = false
	}

	func openSystemSettings() {
		AddCloudKitAccountUtilities.openiCloudSettings()
	}

	// MARK: - Notifications

	@objc func handleAppDidBecomeActive(_ notification: Notification) {
		guard !didFinish else {
			return
		}
		Task {
			await refreshAvailability()
		}
	}
}

private extension CloudIntroductionModel {

	func finish() {
		CloudIntroduction.wasShown = true
		didFinish = true
	}

	/// `AccountManager.isiCloudAvailable()`, or false when it has not answered
	/// within `timeout`. The check itself is left to finish on its own.
	static func isiCloudAvailable(timeout: Duration) async -> Bool {
		let answer = CloudAvailabilityAnswer()
		return await withCheckedContinuation { continuation in
			answer.continuation = continuation
			Task { @MainActor in
				let isAvailable = await AccountManager.shared.isiCloudAvailable()
				answer.resume(returning: isAvailable)
			}
			Task { @MainActor in
				try? await Task.sleep(for: timeout)
				answer.resume(returning: false)
			}
		}
	}
}

/// The first of two answers wins: the availability check or its timeout.
@MainActor private final class CloudAvailabilityAnswer {

	var continuation: CheckedContinuation<Bool, Never>?

	func resume(returning isAvailable: Bool) {
		guard let continuation else {
			return
		}
		self.continuation = nil
		continuation.resume(returning: isAvailable)
	}
}
