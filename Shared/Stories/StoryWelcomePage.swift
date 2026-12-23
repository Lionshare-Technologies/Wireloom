//
//  StoryWelcomePage.swift
//  Wireloom
//
//  The introduction's Welcome page, for both platforms: the app icon, the
//  title and the line under it, the three points of
//  `StoryIntroduction.points`, and the pinned button that goes on. Each
//  platform hosts it its own way (StoryIntroductionScreen.swift,
//  StoryIntroductionSheet.swift). The sizes on iPhone and iPad are those of
//  Technotes/Wireloom11Design.md 1.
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
				points
			}
		} buttons: {
			StoryIntroductionPrimaryButton(title: buttonTitle, action: done)
		}
	}
}

private extension StoryWelcomePage {

	#if os(macOS)
	static let sectionSpacing: CGFloat = 28.0
	static let pointSpacing: CGFloat = 22.0
	static let iconSpacing: CGFloat = 16.0
	static let subtitleSpacing: CGFloat = 4.0
	#else
	static let sectionSpacing: CGFloat = 26.0
	static let pointSpacing: CGFloat = 20.0
	static let iconSpacing: CGFloat = 18.0
	static let subtitleSpacing: CGFloat = 6.0
	#endif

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

	#if os(macOS)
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
	#else
	var titles: some View {
		VStack(spacing: StoryWelcomePage.subtitleSpacing) {
			StoryIntroductionPageTitle(title: StoryIntroduction.title)
			Text(verbatim: StoryIntroduction.subtitle)
				.font(.body)
				.foregroundStyle(.secondary)
		}
		.multilineTextAlignment(.center)
		.fixedSize(horizontal: false, vertical: true)
	}
	#endif

	var points: some View {
		VStack(alignment: .leading, spacing: StoryWelcomePage.pointSpacing) {
			ForEach(StoryIntroduction.points) { point in
				StoryWelcomePointRow(point: point)
			}
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

/// One point of the Welcome page: a symbol in its own column, then a title
/// over a short paragraph. VoiceOver reads the row as one element.
private struct StoryWelcomePointRow: View {

	let point: StoryIntroduction.Point

	@ScaledMetric(relativeTo: .title2) private var symbolWidth: CGFloat = 36.0
	#if os(iOS)
	@ScaledMetric(relativeTo: .title2) private var symbolSize: CGFloat = 28.0
	#endif

	var body: some View {
		HStack(alignment: .top, spacing: StoryWelcomePointRow.symbolSpacing) {
			symbol
				.foregroundStyle(.tint)
				.frame(width: symbolWidth)
				.accessibilityHidden(true)
			texts
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityElement(children: .combine)
	}

	#if os(macOS)
	private static let symbolSpacing: CGFloat = 12.0

	private var symbol: some View {
		Image(systemName: point.symbolName)
			.font(.title2)
	}
	#else
	private static let symbolSpacing: CGFloat = 14.0

	private var symbol: some View {
		Image(systemName: point.symbolName)
			.font(.system(size: symbolSize))
	}
	#endif

	private var texts: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			Text(verbatim: point.title)
				.font(.headline)
			Text(verbatim: point.text)
				.font(.subheadline)
				.foregroundStyle(.secondary)
		}
		.fixedSize(horizontal: false, vertical: true)
	}
}
