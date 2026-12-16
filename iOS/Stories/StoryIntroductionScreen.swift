//
//  StoryIntroductionScreen.swift
//  Wireloom
//
//  The introduction on iOS: one form sheet whose navigation stack shows the
//  pages it is given, in order (see `StoryIntroduction.Page`): Welcome, AI
//  Summaries, iCloud, Choose Your Sources. At launch it shows the pages not
//  shown yet, once, the first time a scene becomes active; Settings >
//  Stories > How Stories Work shows them all. Each page records that it was
//  shown when it appears.
//
//  On iPad the sheet is taller than the app's other form sheets: as tall as
//  the window allows, up to a limit (`StoryIntroductionHostingController`).
//

import UIKit
import SwiftUI
import RSCore

struct StoryIntroductionScreen: View {

	/// The pages to show, in order. The first is the root of the stack;
	/// each page's button pushes the next, and the last one's closes the sheet.
	let pages: [StoryIntroduction.Page]

	@Environment(\.dismiss) private var dismiss
	@State private var summaryChoiceModel = StorySummaryChoiceModel()
	@State private var cloudModel = CloudIntroductionModel()
	@State private var path = [StoryIntroduction.Page]()

	var body: some View {
		NavigationStack(path: $path) {
			page(pages.first ?? .welcome)
				.navigationDestination(for: StoryIntroduction.Page.self) { page in
					self.page(page)
				}
		}
		.settingsAccentTint()
	}
}

private extension StoryIntroductionScreen {

	func page(_ page: StoryIntroduction.Page) -> some View {
		pageContent(page)
			.onAppear {
				StoryIntroduction.markPageShown(page)
			}
	}

	@ViewBuilder func pageContent(_ page: StoryIntroduction.Page) -> some View {
		switch page {
		case .welcome:
			welcomePage
		case .summaries:
			StorySummaryIntroductionPage(model: summaryChoiceModel, continues: hasPage(after: .summaries), done: {
				showPage(after: .summaries)
			})
		case .cloud:
			CloudIntroductionPage(model: cloudModel, done: { showPage(after: .cloud) })
		case .sources:
			sourcesPage
		}
	}

	func hasPage(after page: StoryIntroduction.Page) -> Bool {
		StoryIntroduction.page(after: page, in: pages) != nil
	}

	/// Pushes the page after `page`, or closes the sheet after the last.
	func showPage(after page: StoryIntroduction.Page) {
		if let nextPage = StoryIntroduction.page(after: page, in: pages) {
			path.append(nextPage)
		} else {
			dismiss()
		}
	}

	/// Welcome is always the first page, so it has no bar: nothing to go back to.
	var welcomePage: some View {
		StoryWelcomePage(continues: hasPage(after: .welcome), done: {
			showPage(after: .welcome)
		})
		.toolbar(.hidden, for: .navigationBar)
	}

	/// Choose Your Sources: its own header is the title, so the bar has none
	/// when it is the first page.
	var sourcesPage: some View {
		SourcePickerView(mode: .onboarding, close: {
			showPage(after: .sources)
		})
		.navigationBarTitleDisplayMode(.inline)
		.toolbar(pages.first == .sources ? .hidden : .visible, for: .navigationBar)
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

/// Shows, once, the pages of the introduction that have not been shown.
@MainActor final class StoryIntroductionPresenter {

	static let shared = StoryIntroductionPresenter()

	private var isObservingScenes = false

	/// True when there is still something to show.
	private static var needsPresenting: Bool {
		!StoryIntroduction.pagesForLaunch().isEmpty
	}

	/// Call at launch. Does nothing once everything has been shown.
	func start() {
		guard !isObservingScenes, !Platform.isRunningUnitTests, Self.needsPresenting else {
			return
		}
		isObservingScenes = true
		NotificationCenter.default.addObserver(self, selector: #selector(sceneDidActivate(_:)), name: UIScene.didActivateNotification, object: nil)
	}

	/// Shows `pages` of the introduction, in order, over `viewController`.
	static func present(from viewController: UIViewController, pages: [StoryIntroduction.Page]) {
		if UIDevice.current.userInterfaceIdiom == .pad {
			// A tall sheet, sized to the window. At compact width the system shows its usual sheet.
			let hostingController = StoryIntroductionHostingController(rootView: StoryIntroductionScreen(pages: pages))
			hostingController.modalPresentationStyle = .formSheet
			let windowSize = viewController.view.window?.bounds.size ?? viewController.view.bounds.size
			hostingController.preferredContentSize = StoryIntroductionHostingController.sheetSize(forWindowSize: windowSize)
			viewController.present(hostingController, animated: true)
			return
		}
		let hostingController = UIHostingController(rootView: StoryIntroductionScreen(pages: pages))
		hostingController.modalPresentationStyle = .formSheet
		if pages.first != .sources {
			// The picker by itself gets the system's form sheet size, which is taller.
			hostingController.preferredContentSize = UIViewController.formSheetSize
		}
		viewController.present(hostingController, animated: true)
	}

	// MARK: - Notifications

	/// Presents on the first active scene that has nothing else presented.
	/// When something is in the way, the next activation tries again.
	@objc func sceneDidActivate(_ notification: Notification) {
		// The pages not shown yet, in order. Each marks itself as shown when it appears.
		let pages = StoryIntroduction.pagesForLaunch()
		guard !pages.isEmpty else {
			stopObservingScenes()
			return
		}
		guard let windowScene = notification.object as? UIWindowScene,
			  let window = windowScene.keyWindow ?? windowScene.windows.first,
			  let rootViewController = window.rootViewController,
			  rootViewController.presentedViewController == nil else {
			return
		}
		stopObservingScenes()
		Self.present(from: rootViewController, pages: pages)
	}
}

/// The introduction's sheet on iPad: about 620 pt wide and as tall as its window allows, up to 900 pt,
/// leaving a margin of dimmed background above and below. The size follows the window when it rotates
/// or is resized. A size the window can't fit is cut down by the system, and at compact width (Split
/// View, Stage Manager) the system shows its usual sheet and ignores the size.
private final class StoryIntroductionHostingController: UIHostingController<StoryIntroductionScreen> {

	private static let sheetWidth: CGFloat = 620.0
	private static let maxSheetHeight: CGFloat = 900.0
	/// The dimmed background left above and below the sheet.
	private static let verticalMargin: CGFloat = 40.0

	static func sheetSize(forWindowSize windowSize: CGSize) -> CGSize {
		let availableHeight = windowSize.height - (verticalMargin * 2.0)
		let height = min(maxSheetHeight, max(UIViewController.formSheetSize.height, availableHeight))
		return CGSize(width: sheetWidth, height: height)
	}

	override func viewIsAppearing(_ animated: Bool) {
		super.viewIsAppearing(animated)
		updateSheetSize()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updateSheetSize()
	}

	override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
		super.viewWillTransition(to: size, with: coordinator)
		coordinator.animate(alongsideTransition: nil) { [weak self] _ in
			Task { @MainActor [weak self] in
				self?.updateSheetSize()
			}
		}
	}

	/// Depends only on the window's size, so setting it from layout settles at once.
	private func updateSheetSize() {
		guard let windowSize = view.window?.bounds.size else {
			return
		}
		let sheetSize = Self.sheetSize(forWindowSize: windowSize)
		guard preferredContentSize != sheetSize else {
			return
		}
		preferredContentSize = sheetSize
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
