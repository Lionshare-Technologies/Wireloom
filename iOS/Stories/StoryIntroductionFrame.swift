//
//  StoryIntroductionFrame.swift
//  Wireloom
//
//  The one frame every page of the introduction is shown in on iPhone and
//  iPad (Technotes/Wireloom11Design.md 1): a top bar with Back, the
//  progress capsules and Skip in place of the system navigation bar, and
//  under it the page. The page brings its own scrolling content and pinned
//  buttons (`StoryIntroductionPageLayout`, or `StoryIntroductionButtonBar`
//  for a page with a list of its own). The frame is drawn from a
//  `StoryIntroductionFlow` and the page it holds, so a page going out and
//  the one coming in each show their own step.
//

import SwiftUI

struct StoryIntroductionFrame<Content: View>: View {

	private let flow: StoryIntroductionFlow
	private let page: StoryIntroduction.Page
	private let isBusy: Bool
	private let content: Content

	/// - Parameter isBusy: True while the page is doing something that must
	///   finish first (adding sources): Back and Skip are then disabled.
	init(flow: StoryIntroductionFlow, page: StoryIntroduction.Page, isBusy: Bool = false, @ViewBuilder content: () -> Content) {
		self.flow = flow
		self.page = page
		self.isBusy = isBusy
		self.content = content()
	}

	var body: some View {
		VStack(spacing: 0.0) {
			StoryIntroductionTopBar(flow: flow, page: page, isBusy: isBusy)
			content
				.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.background(Color(uiColor: UIColor.systemBackground))
		.toolbar(.hidden, for: .navigationBar)
	}
}

extension StoryIntroduction.Page {

	/// True when the frame's top bar offers Skip on this page: Choose Your
	/// Sources and Follow Topics only. AI Summaries has none, although the
	/// flow would let it be skipped (`isOptional`): its Continue keeps the
	/// choice showing.
	var showsSkipInFrame: Bool {
		switch self {
		case .sources, .topics:
			true
		case .welcome, .summaries, .cloud:
			false
		}
	}
}

// MARK: - Top bar

/// Back, the progress capsules and Skip: 44 points high, 16 points from
/// each side. VoiceOver reads them in that order.
private struct StoryIntroductionTopBar: View {

	let flow: StoryIntroductionFlow
	let page: StoryIntroduction.Page
	let isBusy: Bool

	private static let height: CGFloat = 44.0
	private static let horizontalMargin: CGFloat = 16.0

	var body: some View {
		ZStack {
			StoryIntroductionProgressBar(pageNumber: pageNumber, pageCount: flow.pageCount)
				.accessibilitySortPriority(2.0)
			HStack(spacing: 0.0) {
				if showsBack {
					backButton
						.accessibilitySortPriority(3.0)
				}
				Spacer(minLength: 0.0)
				if showsSkip {
					skipButton
						.accessibilitySortPriority(1.0)
				}
			}
		}
		.frame(height: StoryIntroductionTopBar.height)
		.padding(.horizontal, StoryIntroductionTopBar.horizontalMargin)
		// A bar's controls keep their size, as the system's do; the pages scale.
		.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
		.accessibilityElement(children: .contain)
	}

	/// This page's place in the run, from 1.
	private var pageNumber: Int {
		guard let index = flow.pages.firstIndex(of: page) else {
			return 0
		}
		return index + 1
	}

	/// From the second page on.
	private var showsBack: Bool {
		pageNumber > 1
	}

	private var showsSkip: Bool {
		page.showsSkipInFrame
	}

	private var backButton: some View {
		Button {
			flow.goBack()
		} label: {
			Image(systemName: "chevron.left")
				.font(.system(size: 17.0, weight: .semibold))
				.frame(width: StoryIntroductionTopBar.height, height: StoryIntroductionTopBar.height)
				.modifier(StoryIntroductionBarButtonBackground(shape: Circle()))
				.contentShape(Circle())
		}
		.buttonStyle(.plain)
		.foregroundStyle(.tint)
		.disabled(isBusy)
		.accessibilityLabel(Text("Back", comment: "Introduction: accessibility label of the button that goes back one page"))
	}

	private var skipButton: some View {
		Button {
			flow.skip(from: page)
		} label: {
			Text("Skip", comment: "Introduction: button in the top bar that goes on without choosing anything on the page")
				.font(.body.weight(.medium))
				.lineLimit(1)
				.padding(.horizontal, 16.0)
				.frame(height: StoryIntroductionTopBar.height)
				.modifier(StoryIntroductionBarButtonBackground(shape: Capsule(style: .continuous)))
				.contentShape(Capsule(style: .continuous))
		}
		.buttonStyle(.plain)
		.foregroundStyle(.tint)
		.disabled(isBusy)
	}
}

/// Glass behind a top bar button on iOS 26 and later; nothing before.
private struct StoryIntroductionBarButtonBackground<ButtonShape: Shape>: ViewModifier {

	let shape: ButtonShape

	func body(content: Content) -> some View {
		if #available(iOS 26, *) {
			content.glassEffect(.regular.interactive(), in: shape)
		} else {
			content
		}
	}
}

// MARK: - Progress

/// One capsule per page of the run; those up to and including the current
/// page are in the accent colour. VoiceOver reads it as "Step 2 of 5".
private struct StoryIntroductionProgressBar: View {

	let pageNumber: Int
	let pageCount: Int

	private static let capsuleWidth: CGFloat = 22.0
	private static let capsuleHeight: CGFloat = 5.0
	private static let spacing: CGFloat = 6.0

	var body: some View {
		HStack(spacing: StoryIntroductionProgressBar.spacing) {
			ForEach(0..<pageCount, id: \.self) { index in
				Capsule(style: .continuous)
					.fill(index < pageNumber ? SummaryPanelColors.accent : Color(uiColor: UIColor.quaternarySystemFill))
					.frame(width: StoryIntroductionProgressBar.capsuleWidth, height: StoryIntroductionProgressBar.capsuleHeight)
			}
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: accessibilityText))
	}

	private var accessibilityText: String {
		let format = NSLocalizedString("Step %1$d of %2$d", comment: "Introduction: accessibility label of the progress bar; the numbers are the current page and the number of pages")
		return String.localizedStringWithFormat(format, pageNumber, pageCount)
	}
}
