//
//  StoryTopicsIntroductionPage.swift
//  Wireloom
//
//  The Mac's stand-in for the introduction's Follow Topics page
//  (`StoryIntroduction.Page.topics`). The Mac's introduction does not have
//  the page (`StoryIntroduction.includesTopicsPage` is false there), so this
//  is never shown; it is here so the Mac's switch over the pages has
//  something for the case. The page itself, on iPhone and iPad, is
//  StoryIntroductionTopicsPage.swift.
//

#if os(macOS)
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
#endif
