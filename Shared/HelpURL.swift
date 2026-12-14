//
//  HelpURL.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 9/29/25.
//  Copyright © 2025 Ranchero Software. All rights reserved.
//

import Foundation

enum HelpURL: String {

	// Wireloom: Help opens Wireloom’s own user guide, which links to NetNewsWire’s
	// help for the features the two apps share. The themes gallery is NetNewsWire’s.
	// Supporting NetNewsWire is deliberately left pointing upstream.
	// `discourse` is not shown in the Help menu or iOS Settings, because the
	// repository has no Discussions yet; add the menu item and row back when it does.
	case helpHome = "https://github.com/Lionshare-Technologies/Wireloom/blob/wireloom/Technotes/UserGuide.md"
	case website = "https://github.com/Lionshare-Technologies/Wireloom#readme"
	case releaseNotes = "https://github.com/Lionshare-Technologies/Wireloom/releases/"
	case howToSupportNetNewsWire = "https://github.com/Ranchero-Software/NetNewsWire/blob/main/Technotes/HowToSupportNetNewsWire.markdown"
	case githubRepo = "https://github.com/Lionshare-Technologies/Wireloom"
	case bugTracker = "https://github.com/Lionshare-Technologies/Wireloom/issues"
	case discourse = "https://github.com/Lionshare-Technologies/Wireloom/discussions"
	case themesGallery = "https://dave-atx.github.io/nnw-theme-marketplace/"
	case technotes = "https://github.com/Lionshare-Technologies/Wireloom/tree/wireloom/Technotes"
	case privacyPolicy = "https://github.com/Lionshare-Technologies/Wireloom/blob/wireloom/Technotes/privacypolicy.markdown"

#if os(macOS)
	@MainActor func open() {
		Browser.open(self.rawValue, inBackground: false)
	}
#endif
}
