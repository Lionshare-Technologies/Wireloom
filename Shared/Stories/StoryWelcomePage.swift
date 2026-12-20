//
//  StoryWelcomePage.swift
//  Wireloom
//
//  The introduction's Welcome page (design 6.1), for both platforms: the
//  app icon, the title and the line under it, the three topics of
//  `StoryIntroduction.topics`, and the pinned button that goes on. Each
//  platform hosts it its own way (StoryIntroductionScreen.swift,
//  StoryIntroductionSheet.swift).
//

import SwiftUI

struct StoryWelcomePage: View {

	/// True when another page follows: the button reads Continue, not Done.
	var continues = true
	let done: () -> Void

	var body: some View {
		StoryIntroductionPageLayout {
			VStack(spacing: StoryWelcomePage.sectionSpacing) {
				header
				topics
			}
		} buttons: {
			StoryIntroductionPrimaryButton(title: buttonTitle, action: done)
		}
	}
}

private extension StoryWelcomePage {

	static let sectionSpacing: CGFloat = 28.0
	static let topicSpacing: CGFloat = 22.0
	static let iconSpacing: CGFloat = 16.0
	static let subtitleSpacing: CGFloat = 4.0

	var buttonTitle: String {
		if continues {
			return NSLocalizedString("Continue", comment: "Introduction: button that goes on to the next screen")
		}
		return NSLocalizedString("Done", comment: "Done")
	}

	var header: some View {
		VStack(spacing: StoryWelcomePage.iconSpacing) {
			StoryIntroductionAppIcon()
			titles
		}
		.frame(maxWidth: .infinity)
	}

	var titles: some View {
		VStack(spacing: StoryWelcomePage.subtitleSpacing) {
			Text(verbatim: StoryIntroduction.title)
				.font(.largeTitle)
				.bold()
				.accessibilityAddTraits(.isHeader)
				.storyIntroductionTitleFocus()
			Text(verbatim: StoryIntroduction.subtitle)
				.font(.title3)
				.foregroundStyle(.secondary)
		}
		.multilineTextAlignment(.center)
		.fixedSize(horizontal: false, vertical: true)
	}

	var topics: some View {
		VStack(alignment: .leading, spacing: StoryWelcomePage.topicSpacing) {
			ForEach(StoryIntroduction.topics) { topic in
				StoryWelcomeTopicRow(topic: topic)
			}
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

/// One topic of the Welcome page: a symbol in its own column, then a title
/// over a short paragraph. VoiceOver reads the row as one element.
private struct StoryWelcomeTopicRow: View {

	let topic: StoryIntroduction.Topic

	@ScaledMetric(relativeTo: .title2) private var symbolWidth: CGFloat = 36.0

	var body: some View {
		HStack(alignment: .top, spacing: 12.0) {
			Image(systemName: topic.symbolName)
				.font(.title2)
				.foregroundStyle(.tint)
				.frame(width: symbolWidth)
				.accessibilityHidden(true)
			texts
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityElement(children: .combine)
	}

	private var texts: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			Text(verbatim: topic.title)
				.font(.headline)
			Text(verbatim: topic.text)
				.font(.subheadline)
				.foregroundStyle(.secondary)
		}
		.fixedSize(horizontal: false, vertical: true)
	}
}
