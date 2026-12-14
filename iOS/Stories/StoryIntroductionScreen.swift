//
//  StoryIntroductionScreen.swift
//  Wireloom
//
//  The introduction on iOS: a form sheet with the three topics and a link
//  to the Feed Lean Labels screen, then, after Continue, the screen where
//  the user chooses how AI summaries are written, then Choose Your Sources
//  (the source picker). It is shown once, the first time a scene becomes
//  active, and can be opened again from Settings > Stories. People who saw
//  the introduction before it had the summary screen are shown that screen
//  once, by itself; people who saw it before it had the source picker are
//  shown the picker once, by itself, and only if they follow no feeds.
//

import UIKit
import SwiftUI
import RSCore

struct StoryIntroductionScreen: View {

	/// Where the introduction starts.
	enum FirstPage {
		/// The three topics, then the summary screen, then the source picker.
		case topics
		/// The summary screen, then the source picker if `showsSources` is true.
		case summaries
		/// The source picker only.
		case sources
	}

	var firstPage = FirstPage.topics
	/// Whether Choose Your Sources follows the summary screen.
	var showsSources = true

	@Environment(\.dismiss) private var dismiss
	@State private var summaryChoiceModel = StorySummaryChoiceModel()
	@State private var isShowingSummaries = false
	@State private var isShowingSources = false

	var body: some View {
		NavigationStack {
			switch firstPage {
			case .topics:
				topicsPage
			case .summaries:
				summariesPage
			case .sources:
				sourcesPage
			}
		}
		.settingsAccentTint()
	}
}

private extension StoryIntroductionScreen {

	var topicsPage: some View {
		List {
			Section {
				ForEach(StoryIntroduction.topics) { topic in
					StoryIntroductionTopicView(topic: topic)
				}
			}
			Section {
				NavigationLink {
					FeedLeanLabelsView()
						.settingsAccentTint()
				} label: {
					Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
				}
			} footer: {
				Text("See every feed’s lean label, confirm the ones Wireloom suggested, and change or clear any of them.", comment: "Stories preferences: explains the Label Feeds button")
			}
		}
		.navigationTitle(Text(verbatim: StoryIntroduction.title))
		.navigationBarTitleDisplayMode(.inline)
		.toolbar {
			ToolbarItem(placement: .confirmationAction) {
				Button {
					isShowingSummaries = true
				} label: {
					Text("Continue", comment: "Introduction: button that goes on to the next screen")
				}
			}
		}
		.navigationDestination(isPresented: $isShowingSummaries) {
			summariesPage
		}
	}

	var summariesPage: some View {
		StorySummaryIntroductionPage(model: summaryChoiceModel, continues: showsSources, done: {
			if showsSources {
				isShowingSources = true
			} else {
				dismiss()
			}
		})
		.navigationDestination(isPresented: $isShowingSources) {
			sourcesPage
		}
	}

	/// Choose Your Sources: its own header is the title, so the bar has none.
	var sourcesPage: some View {
		SourcePickerView(mode: .onboarding, close: {
			dismiss()
		})
		.navigationBarTitleDisplayMode(.inline)
		.toolbar(firstPage == .sources ? .hidden : .visible, for: .navigationBar)
		.onAppear {
			SourcePickerIntroduction.wasShown = true
		}
	}
}

// MARK: - StorySummaryIntroductionPage

/// The introduction's screen for AI summaries: the choices this build offers
/// with their subtitles, what the selected one means, the API key field
/// when Claude is chosen, and where the same settings can be changed later.
/// The two models and the Reading Limits keep their defaults here.
struct StorySummaryIntroductionPage: View {

	@Bindable var model: StorySummaryChoiceModel
	/// True when another screen follows: the button reads Continue, not Done.
	var continues = false
	let done: () -> Void

	var body: some View {
		List {
			Section {
				Text(verbatim: StorySummaryStrings.introductionText)
			} footer: {
				Text(verbatim: StorySummaryStrings.introductionSettingsNote)
			}
			StorySummaryChoiceSections(model: model, isIntroduction: true)
		}
		.navigationTitle(Text(verbatim: StorySummaryStrings.introductionTitle))
		.navigationBarTitleDisplayMode(.inline)
		.toolbar {
			ToolbarItem(placement: .confirmationAction) {
				Button {
					finish()
				} label: {
					if continues {
						Text("Continue", comment: "Introduction: button that goes on to the next screen")
					} else {
						Text("Done", comment: "Done")
					}
				}
			}
		}
		.onAppear {
			StorySummaryIntroduction.wasShown = true
			model.update()
		}
		.onDisappear {
			// Also when the sheet is swiped away.
			model.saveAPIKey()
			model.confirmChoice()
		}
		.storySummaryAPIKeyAlert(model)
	}
}

private extension StorySummaryIntroductionPage {

	/// Stores the key, if one was typed, and the choice. The screen stays
	/// open when the key could not be stored. No key is needed to finish.
	func finish() {
		model.saveAPIKey()
		guard model.apiKeyErrorMessage == nil else {
			return
		}
		model.confirmChoice()
		done()
	}
}

/// Shows the introduction once, the summary screen once, and the source
/// picker once to people who follow no feeds.
@MainActor final class StoryIntroductionPresenter {

	static let shared = StoryIntroductionPresenter()

	private var isObservingScenes = false

	/// True when there is still something to show.
	private static var needsPresenting: Bool {
		!StoryIntroduction.wasShown || !StorySummaryIntroduction.wasShown || SourcePickerIntroduction.needsShowingByItself()
	}

	/// Call at launch. Does nothing once everything has been shown.
	func start() {
		guard !isObservingScenes, Self.needsPresenting, !Platform.isRunningUnitTests else {
			return
		}
		isObservingScenes = true
		NotificationCenter.default.addObserver(self, selector: #selector(sceneDidActivate(_:)), name: UIScene.didActivateNotification, object: nil)
	}

	/// Shows the introduction over `viewController`.
	static func present(from viewController: UIViewController, firstPage: StoryIntroductionScreen.FirstPage = .topics, showsSources: Bool = true) {
		let hostingController = UIHostingController(rootView: StoryIntroductionScreen(firstPage: firstPage, showsSources: showsSources))
		hostingController.modalPresentationStyle = .formSheet
		if firstPage != .sources {
			// The picker by itself gets the system's form sheet size, which is taller.
			hostingController.preferredContentSize = UIViewController.formSheetSize
		}
		viewController.present(hostingController, animated: true)
	}

	// MARK: - Notifications

	/// Presents on the first active scene that has nothing else presented.
	/// When something is in the way, the next activation tries again.
	@objc func sceneDidActivate(_ notification: Notification) {
		guard Self.needsPresenting else {
			stopObservingScenes()
			return
		}
		guard let windowScene = notification.object as? UIWindowScene,
			  let window = windowScene.keyWindow ?? windowScene.windows.first,
			  let rootViewController = window.rootViewController,
			  rootViewController.presentedViewController == nil else {
			return
		}
		// Whoever has seen the topics already gets the summary screen only,
		// and whoever has seen both gets the source picker only. After the
		// summary screen by itself, the picker follows only for someone who
		// follows no feeds. Those two screens mark themselves as shown when
		// they appear.
		let firstPage: StoryIntroductionScreen.FirstPage
		var showsSources = true
		if !StoryIntroduction.wasShown {
			firstPage = .topics
		} else if !StorySummaryIntroduction.wasShown {
			firstPage = .summaries
			showsSources = SourcePickerIntroduction.needsShowingByItself()
		} else {
			firstPage = .sources
		}
		StoryIntroduction.wasShown = true
		stopObservingScenes()
		Self.present(from: rootViewController, firstPage: firstPage, showsSources: showsSources)
	}
}

private extension StoryIntroductionPresenter {

	func stopObservingScenes() {
		guard isObservingScenes else {
			return
		}
		isObservingScenes = false
		NotificationCenter.default.removeObserver(self, name: UIScene.didActivateNotification, object: nil)
	}
}
