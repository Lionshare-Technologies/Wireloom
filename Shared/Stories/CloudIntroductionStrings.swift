//
//  CloudIntroductionStrings.swift
//  Wireloom
//
//  Every word the introduction's iCloud page shows (design 6.3), for both
//  platforms. The four sentences under What to know describe what the app
//  stores in iCloud and how Apple describes iCloud's protection; keep them
//  in step with the code and with Apple's published pages.
//

import Foundation

@MainActor enum CloudIntroductionStrings {

	static var title: String {
		NSLocalizedString("Sync with iCloud", comment: "Introduction: title of the iCloud page")
	}

	static var subtitle: String {
		NSLocalizedString("Keep your feeds and what you have read the same on your iPhone, iPad and Mac.", comment: "Introduction: the line under the title of the iCloud page")
	}

	// MARK: - What to know

	static var cardTitle: String {
		NSLocalizedString("What to know", comment: "Introduction, iCloud page: title of the card that explains iCloud")
	}

	/// How Apple protects the data. Shown with `lock.fill`.
	static var protectionText: String {
		NSLocalizedString("Apple encrypts your iCloud data in transit and on its servers. Apple holds the keys for this data, so it is not end-to-end encrypted.", comment: "Introduction, iCloud page: how Apple protects the data")
	}

	/// Whose account the data is in. Shown with `person.crop.circle.badge.checkmark`.
	static var ownershipText: String {
		NSLocalizedString("Your feed list, your read and starred status, your starred articles, your topics and your saved stories are stored in your own iCloud account, not on any Wireloom server.", comment: "Introduction, iCloud page: whose account the data is stored in")
	}

	/// That iCloud is Apple's service. Shown with `exclamationmark.circle`.
	static var termsText: String {
		NSLocalizedString("iCloud is Apple’s service. Apple controls it and its terms, and can change either at any time.", comment: "Introduction, iCloud page: that iCloud is Apple’s service under Apple’s terms")
	}

	/// What does not go to iCloud. Shown with `iphone` (`laptopcomputer` on the Mac).
	static var staysOnDeviceText: String {
		NSLocalizedString("Lean labels, your AI summary choice and your API key are not synced. They stay on this device.", comment: "Introduction, iCloud page: what is not stored in iCloud")
	}

	// MARK: - The local account

	/// The switch that turns off the local account, such as Turn Off “On My iPhone”.
	static func localAccountSwitchLabel(accountName: String) -> String {
		let format = NSLocalizedString("Turn Off “%@”", comment: "Introduction, iCloud page: switch that turns off the account on this device. The argument is the account’s name, such as On My iPhone")
		return String.localizedStringWithFormat(format, accountName)
	}

	/// The line under the switch. With the switch on, that the feeds will be
	/// kept in iCloud only; with it off, how many feeds stay on this device.
	static func localAccountFooter(turnsOffLocalAccount: Bool, accountName: String, feedCount: Int) -> String {
		if turnsOffLocalAccount {
			return NSLocalizedString("Your feeds will be kept in iCloud only. You can turn the account back on in Settings.", comment: "Introduction, iCloud page: footer of the switch that turns off the account on this device, when it is on")
		}
		if feedCount == 1 {
			let format = NSLocalizedString("“%@” has 1 feed. It stays on this device and is not moved to iCloud.", comment: "Introduction, iCloud page: footer of the switch that turns off the account on this device, when it is off and the account has one feed. The argument is the account’s name")
			return String.localizedStringWithFormat(format, accountName)
		}
		let format = NSLocalizedString("“%@” has %lld feeds. They stay on this device and are not moved to iCloud.", comment: "Introduction, iCloud page: footer of the switch that turns off the account on this device, when it is off. The arguments are the account’s name and its number of feeds")
		return String.localizedStringWithFormat(format, accountName, feedCount)
	}

	// MARK: - Buttons

	static var useICloudButton: String {
		NSLocalizedString("Use iCloud", comment: "Use iCloud button")
	}

	static var notNowButton: String {
		NSLocalizedString("Not Now", comment: "Introduction, iCloud page: button that goes on without iCloud")
	}

	/// The bottom button when iCloud cannot be used.
	static var continueButton: String {
		NSLocalizedString("Continue", comment: "Introduction: button that goes on to the next screen")
	}

	static var openSettingsButton: String {
		#if os(macOS)
		NSLocalizedString("Open System Settings", comment: "Open System Settings button")
		#else
		NSLocalizedString("Open Settings", comment: "Open Settings button")
		#endif
	}

	// MARK: - iCloud not available

	static var unavailableText: String {
		#if os(macOS)
		NSLocalizedString("Sign in to iCloud in System Settings to sync with iCloud.", comment: "Introduction, iCloud page: shown when iCloud cannot be used on this Mac")
		#else
		NSLocalizedString("Sign in to iCloud in Settings to sync with iCloud.", comment: "Introduction, iCloud page: shown when iCloud cannot be used on this device")
		#endif
	}
}
