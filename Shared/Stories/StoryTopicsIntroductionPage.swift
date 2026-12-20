//
//  StoryTopicsIntroductionPage.swift
//  Wireloom
//
//  A placeholder for the planned Follow Topics page of the introduction
//  (`StoryIntroduction.Page.topics`). It is never shown while
//  `StoryIntroduction.includesTopicsPage` is false; the design pass
//  replaces it. It has only the pinned button that goes on.
//

import SwiftUI

struct StoryTopicsIntroductionPage: View {

	/// True when another page follows: the button reads Continue, not Done.
	var continues = false
	let done: () -> Void

	var body: some View {
		StoryIntroductionPageLayout {
			EmptyView()
		} buttons: {
			StoryIntroductionPrimaryButton(title: buttonTitle, action: done)
		}
	}

	private var buttonTitle: String {
		if continues {
			return NSLocalizedString("Continue", comment: "Introduction: button that goes on to the next screen")
		}
		return NSLocalizedString("Done", comment: "Done")
	}
}
