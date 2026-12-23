//
//  CloudIntroductionPage.swift
//  Wireloom
//
//  The introduction's iCloud page, for both platforms: the header (on
//  iPhone and iPad the frame's, Technotes/Wireloom11Design.md 1), then what
//  `CloudIntroductionModel` says to show. While iCloud is
//  being checked, a progress view. When it can be used, the What to know
//  card, the switch for the account on this device, and Use iCloud over Not
//  Now. When it cannot, one line with a button that opens Settings, and
//  Continue. The flow creates the page in one line on each platform
//  (StoryIntroductionScreen.swift, StoryIntroductionSheet.swift) and moves
//  on when `done` is called.
//

import SwiftUI

struct CloudIntroductionPage: View {

	@Bindable var model: CloudIntroductionModel
	/// Called once the page is done: iCloud was added, or the user went on without it.
	let done: () -> Void

	var body: some View {
		StoryIntroductionPageLayout {
			#if os(macOS)
			VStack(spacing: CloudIntroductionPage.sectionSpacing) {
				CloudIntroductionHeader()
				content
			}
			#else
			VStack(spacing: 0.0) {
				StoryIntroductionPageHeader(symbolName: "icloud", title: CloudIntroductionStrings.title, text: CloudIntroductionStrings.subtitle)
				content
			}
			#endif
		} buttons: {
			buttons
		}
		.onAppear {
			// Back from a later page: the buttons go on again.
			model.pageDidAppear()
		}
		.task {
			await model.refreshAvailability()
		}
		.onChange(of: model.didFinish) { _, didFinish in
			if didFinish {
				done()
			}
		}
	}
}

private extension CloudIntroductionPage {

	#if os(macOS)
	static let sectionSpacing: CGFloat = 24.0
	#endif
	static let cardSpacing: CGFloat = 20.0
	static let unavailableSpacing: CGFloat = 16.0

	// MARK: Content

	@ViewBuilder var content: some View {
		switch model.availability {
		case .checking:
			ProgressView()
				.frame(maxWidth: .infinity)
		case .available:
			availableContent
		case .unavailable:
			unavailableContent
		}
	}

	var availableContent: some View {
		VStack(alignment: .leading, spacing: CloudIntroductionPage.cardSpacing) {
			CloudIntroductionFactsCard()
			if model.showsLocalAccountSwitch {
				CloudIntroductionLocalAccountCard(model: model)
			}
			if let errorMessage = model.errorMessage {
				errorText(errorMessage)
			}
		}
	}

	/// The one line, or in its place the reason Use iCloud failed, over the
	/// button that opens Settings.
	var unavailableContent: some View {
		VStack(spacing: CloudIntroductionPage.unavailableSpacing) {
			if let errorMessage = model.errorMessage {
				errorText(errorMessage)
			} else {
				unavailableText
			}
			openSettingsButton
		}
		.frame(maxWidth: .infinity)
	}

	var unavailableText: some View {
		Text(verbatim: CloudIntroductionStrings.unavailableText)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
	}

	var openSettingsButton: some View {
		Button {
			model.openSystemSettings()
		} label: {
			Text(verbatim: CloudIntroductionStrings.openSettingsButton)
		}
		.buttonStyle(.bordered)
	}

	func errorText(_ message: String) -> some View {
		Text(verbatim: message)
			.font(.subheadline)
			.foregroundStyle(Color.red)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity)
	}

	// MARK: Buttons

	@ViewBuilder var buttons: some View {
		if model.availability == .unavailable {
			StoryIntroductionPrimaryButton(title: CloudIntroductionStrings.continueButton) {
				model.notNow()
			}
		} else {
			useICloudButton
			notNowButton
		}
	}

	/// Not enabled until it is known that iCloud can be used.
	var useICloudButton: some View {
		StoryIntroductionPrimaryButton(title: CloudIntroductionStrings.useICloudButton, isWorking: model.isWorking) {
			Task {
				await model.useICloud()
			}
		}
		.disabled(model.isWorking || model.availability != .available)
	}

	var notNowButton: some View {
		StoryIntroductionPlainButton(title: CloudIntroductionStrings.notNowButton) {
			model.notNow()
		}
		.disabled(model.isWorking)
	}
}

// MARK: - Header

#if os(macOS)
/// The iCloud symbol, the title and the line under it, centred.
private struct CloudIntroductionHeader: View {

	var body: some View {
		VStack(spacing: 12.0) {
			Image(systemName: "icloud.fill")
				.font(.system(size: 56.0))
				.foregroundStyle(.tint)
				.accessibilityHidden(true)
			titles
		}
		.frame(maxWidth: .infinity)
	}

	private var titles: some View {
		VStack(spacing: 6.0) {
			Text(verbatim: CloudIntroductionStrings.title)
				.font(.largeTitle)
				.bold()
				.accessibilityAddTraits(.isHeader)
				.storyIntroductionTitleFocus()
			Text(verbatim: CloudIntroductionStrings.subtitle)
				.font(.body)
				.foregroundStyle(.secondary)
		}
		.multilineTextAlignment(.center)
		.fixedSize(horizontal: false, vertical: true)
	}
}
#endif

// MARK: - What to know

/// The card titled What to know: four short rows.
private struct CloudIntroductionFactsCard: View {

	#if os(macOS)
	private static let deviceSymbolName = "laptopcomputer"
	private static let contentPadding: CGFloat = 6.0
	#else
	private static let deviceSymbolName = "iphone"
	private static let contentPadding: CGFloat = 0.0
	#endif

	var body: some View {
		GroupBox {
			rows
				.padding(CloudIntroductionFactsCard.contentPadding)
		} label: {
			Text(verbatim: CloudIntroductionStrings.cardTitle)
				.accessibilityAddTraits(.isHeader)
		}
	}

	private var rows: some View {
		VStack(alignment: .leading, spacing: 12.0) {
			CloudIntroductionFactRow(symbolName: "lock.fill", text: CloudIntroductionStrings.protectionText)
			CloudIntroductionFactRow(symbolName: "person.crop.circle.badge.checkmark", text: CloudIntroductionStrings.ownershipText)
			CloudIntroductionFactRow(symbolName: CloudIntroductionFactsCard.deviceSymbolName, text: CloudIntroductionStrings.staysOnDeviceText)
			CloudIntroductionFactRow(symbolName: "exclamationmark.circle", symbolColor: .orange, text: CloudIntroductionStrings.termsText)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

/// One row of the card: a symbol and one sentence. VoiceOver reads the row
/// as one element.
private struct CloudIntroductionFactRow: View {

	let symbolName: String
	var symbolColor = Color.secondary
	let text: String

	@ScaledMetric(relativeTo: .subheadline) private var symbolWidth: CGFloat = 24.0

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 10.0) {
			Image(systemName: symbolName)
				.font(.subheadline)
				.foregroundStyle(symbolColor)
				.frame(width: symbolWidth)
				.accessibilityHidden(true)
			Text(verbatim: text)
				.font(.subheadline)
				.foregroundStyle(.primary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityElement(children: .combine)
	}
}

// MARK: - The local account

/// The card with the switch that turns off the account on this device, and
/// the line under it that says what the switch's position means.
private struct CloudIntroductionLocalAccountCard: View {

	@Bindable var model: CloudIntroductionModel

	#if os(macOS)
	private static let contentPadding: CGFloat = 6.0
	#else
	private static let contentPadding: CGFloat = 0.0
	#endif

	var body: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			GroupBox {
				toggle
					.padding(CloudIntroductionLocalAccountCard.contentPadding)
			}
			footer
		}
	}

	private var toggle: some View {
		Toggle(isOn: $model.turnsOffLocalAccount) {
			Text(verbatim: model.localAccountSwitchLabel)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
		.toggleStyle(.switch)
		.disabled(model.isWorking)
	}

	private var footer: some View {
		Text(verbatim: model.localAccountFooter)
			.font(.footnote)
			.foregroundStyle(.secondary)
			.fixedSize(horizontal: false, vertical: true)
			.padding(.horizontal, 4.0)
	}
}
