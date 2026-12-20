//
//  TroubleshootingSettingsView.swift
//  Wireloom
//
//  The Troubleshooting screen in Settings: the logs, the stats and
//  Dinosaurs, which were rows of the main Settings list.
//

import SwiftUI

struct TroubleshootingSettingsView: View {

	/// iCloud Storage Stats is listed only while there is an iCloud account.
	let showsCloudKitStats: Bool
	/// Closes Settings and shows the dinosaur’s feed.
	let dismissAndPresent: (_ dinosaur: DinosaurRow) -> Void

	var body: some View {
		List {
			NavigationLink {
				ErrorLogView()
			} label: {
				rowLabel(NSLocalizedString("Error Log", comment: "Error Log window title"), image: Assets.Images.settingsErrorLog)
			}
			NavigationLink {
				ActivityLogView()
			} label: {
				rowLabel(NSLocalizedString("Activity Log", comment: "Activity Log screen title"), image: Assets.Images.settingsActivityLog)
			}
			NavigationLink {
				AccountStatsView()
			} label: {
				rowLabel(NSLocalizedString("Account Stats", comment: "Account Stats screen title"), image: Assets.Images.settingsAccountStats)
			}
			if showsCloudKitStats {
				NavigationLink {
					CloudKitStatsView()
				} label: {
					rowLabel(NSLocalizedString("iCloud Storage Stats", comment: "iCloud Storage Stats window title"), image: Assets.Images.settingsCloudKitStats)
				}
			}
			NavigationLink {
				DinosaursView(dismissAndPresent: dismissAndPresent)
			} label: {
				rowLabel(NSLocalizedString("Dinosaurs", comment: "Dinosaurs"), image: Assets.Images.settingsDinosaurs)
			}
		}
		.navigationTitle(NSLocalizedString("Troubleshooting", comment: "Troubleshooting"))
	}
}

private extension TroubleshootingSettingsView {

	func rowLabel(_ title: String, image: UIImage) -> some View {
		Label {
			Text(verbatim: title)
				.foregroundStyle(Color.primary)
		} icon: {
			Image(uiImage: image)
				.renderingMode(isTintable(image) ? .template : .original)
				.foregroundStyle(Color(uiColor: Assets.Colors.primaryAccent))
		}
	}

	/// Matches UIKit, which tints symbol images by default. SwiftUI tints only images it’s told are templates.
	func isTintable(_ image: UIImage) -> Bool {
		image.renderingMode == .alwaysTemplate || (image.renderingMode == .automatic && image.isSymbolImage)
	}
}
