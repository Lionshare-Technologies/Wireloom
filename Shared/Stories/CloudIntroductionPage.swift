//
//  CloudIntroductionPage.swift
//  Wireloom
//
//  The introduction's iCloud page (design 6.3), for both platforms. This is
//  a plain stand-in that shows everything `CloudIntroductionModel` offers;
//  the designed page replaces this view and keeps its initializer. The flow
//  creates it in one line on each platform (StoryIntroductionScreen.swift,
//  StoryIntroductionSheet.swift) and moves on when `done` is called.
//

import SwiftUI

struct CloudIntroductionPage: View {

	@Bindable var model: CloudIntroductionModel
	/// Called once the page is done: iCloud was added, or the user went on without it.
	let done: () -> Void

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 16.0) {
				Text(verbatim: CloudIntroductionStrings.title)
					.font(.title2)
					.bold()
				Text(verbatim: CloudIntroductionStrings.subtitle)
				content
			}
			.padding(20.0)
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

	@ViewBuilder var content: some View {
		switch model.availability {
		case .checking:
			ProgressView()
		case .available:
			Text(verbatim: CloudIntroductionStrings.cardTitle)
				.font(.headline)
			Text(verbatim: CloudIntroductionStrings.protectionText)
			Text(verbatim: CloudIntroductionStrings.ownershipText)
			Text(verbatim: CloudIntroductionStrings.staysOnDeviceText)
			Text(verbatim: CloudIntroductionStrings.termsText)
			if model.showsLocalAccountSwitch {
				Toggle(isOn: $model.turnsOffLocalAccount) {
					Text(verbatim: model.localAccountSwitchLabel)
				}
				.disabled(model.isWorking)
				Text(verbatim: model.localAccountFooter)
					.foregroundStyle(.secondary)
			}
			if let errorMessage = model.errorMessage {
				Text(verbatim: errorMessage)
					.foregroundStyle(.red)
			}
			Button {
				Task {
					await model.useICloud()
				}
			} label: {
				Text(verbatim: CloudIntroductionStrings.useICloudButton)
			}
			.disabled(model.isWorking)
			Button {
				model.notNow()
			} label: {
				Text(verbatim: CloudIntroductionStrings.notNowButton)
			}
			.disabled(model.isWorking)
		case .unavailable:
			Text(verbatim: CloudIntroductionStrings.unavailableText)
			Button {
				model.openSystemSettings()
			} label: {
				Text(verbatim: CloudIntroductionStrings.openSettingsButton)
			}
			Button {
				model.notNow()
			} label: {
				Text(verbatim: CloudIntroductionStrings.continueButton)
			}
		}
	}
}
