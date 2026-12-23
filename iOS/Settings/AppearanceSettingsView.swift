//
//  AppearanceSettingsView.swift
//  Wireloom
//
//  The Appearance screen in Settings: the color palette and the two
//  settings for feed icons in the Feeds list.
//

import SwiftUI

struct AppearanceSettingsView: View {

	@State private var model = AppearanceSettingsModel()

	var body: some View {
		List {
			Section {
				Picker(String(localized: "Color Palette", comment: "Color Palette"), selection: Binding(get: { model.colorPalette }, set: { AppDefaults.userInterfaceColorPalette = $0 })) {
					ForEach(UserInterfaceColorPalette.allCases, id: \.self) { colorPalette in
						Text(String(describing: colorPalette))
					}
				}
				.pickerStyle(.menu)
				Toggle(String(localized: "Show Feed Icons", comment: "Show Feed Icons"), isOn: Binding(get: { model.showFeedIcons }, set: { AppDefaults.sidebarShowsIcons = $0 }))
				Toggle(String(localized: "Grayscale Feed Icons", comment: "Grayscale Feed Icons"), isOn: Binding(get: { model.grayscaleIcons }, set: { AppDefaults.grayscaleIcons = $0 }))
			}
		}
		.settingsAccentTint()
		.navigationTitle(String(localized: "Appearance", comment: "Preferences"))
	}
}

/// Tracks the Appearance settings in AppDefaults, updating when they change.
@MainActor @Observable final class AppearanceSettingsModel {

	private(set) var colorPalette = AppDefaults.userInterfaceColorPalette
	private(set) var showFeedIcons = AppDefaults.sidebarShowsIcons
	private(set) var grayscaleIcons = AppDefaults.grayscaleIcons

	init() {
		NotificationCenter.default.addObserver(self, selector: #selector(handleUserInterfaceColorPaletteDidUpdate(_:)), name: .userInterfaceColorPaletteDidUpdate, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSidebarShowsIconsDidChange(_:)), name: .sidebarShowsIconsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleGrayscaleIconsDidChange(_:)), name: .grayscaleIconsDidChange, object: nil)
	}

	@objc func handleUserInterfaceColorPaletteDidUpdate(_ notification: Notification) {
		colorPalette = AppDefaults.userInterfaceColorPalette
	}

	@objc func handleSidebarShowsIconsDidChange(_ notification: Notification) {
		showFeedIcons = AppDefaults.sidebarShowsIcons
	}

	@objc func handleGrayscaleIconsDidChange(_ notification: Notification) {
		grayscaleIcons = AppDefaults.grayscaleIcons
	}
}
