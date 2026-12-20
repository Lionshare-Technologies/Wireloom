//
//  StoryIntroductionFlow.swift
//  Wireloom
//
//  One run of the introduction on iOS: the pages of this run, the pages the
//  reader has gone through (the navigation stack's path), and the steps
//  between them. A page is recorded as completed only when the reader leaves
//  it forwards (`advance`, `skip`); Back (`goBack`, or the edge swipe) never
//  records anything and never leaves the flow. Completing the last page
//  calls `finishHandler` once; whoever presented the flow closes it.
//  It holds no view code, so the screens can be redrawn without touching it
//  (StoryIntroductionScreen.swift). The Mac shows each page as its own sheet
//  and does not use it.
//

import SwiftUI
import Observation

@MainActor @Observable final class StoryIntroductionFlow {

	/// The pages of this run, in order. The first is the root of the stack.
	let pages: [StoryIntroduction.Page]

	/// The pages over the first, for `NavigationStack(path:)`. The edge swipe
	/// and the bar's back button remove the last one through the binding.
	var path = [StoryIntroduction.Page]()

	/// True once the last page has been completed.
	private(set) var isFinished = false

	/// Applies what the reader chose on `page` before it is recorded as
	/// completed, such as storing the API key and the summary choice. Returns
	/// false to stay on the page (the key could not be stored). Not called by `skip`.
	@ObservationIgnored var applyPendingChoice: (@MainActor (StoryIntroduction.Page) -> Bool)?

	/// Called once, when the last page has been completed. The presenter closes the flow.
	@ObservationIgnored var finishHandler: (@MainActor () -> Void)?

	/// False with Reduce Motion: the next page then comes in without the push's slide.
	@ObservationIgnored var animatesSteps = true

	/// False only in tests: completing a page then writes nothing to the defaults.
	@ObservationIgnored private let recordsCompletion: Bool

	init(pages: [StoryIntroduction.Page], recordsCompletion: Bool = true) {
		self.pages = pages
		self.recordsCompletion = recordsCompletion
	}

	// MARK: - Where the reader is

	/// The page on screen. Nil only when the run has no pages.
	var currentPage: StoryIntroduction.Page? {
		path.last ?? pages.first
	}

	/// The current page's place in this run, from 1. Zero when the run has no pages.
	var pageNumber: Int {
		guard let currentPage, let index = pages.firstIndex(of: currentPage) else {
			return 0
		}
		return index + 1
	}

	/// How many pages this run has. The iCloud page is not counted when it is left out.
	var pageCount: Int {
		pages.count
	}

	var canGoBack: Bool {
		!path.isEmpty && !isFinished
	}

	/// True when the current page may be skipped (`skip()`).
	var canSkip: Bool {
		guard let currentPage, !isFinished else {
			return false
		}
		return currentPage.isOptional
	}

	/// True when `page` is not the last of this run: its button reads Continue, not Done.
	func hasPage(after page: StoryIntroduction.Page) -> Bool {
		StoryIntroduction.page(after: page, in: pages) != nil
	}

	// MARK: - Steps

	/// Back one page. Records nothing. Does nothing on the first page.
	func goBack() {
		guard canGoBack else {
			return
		}
		var newPath = path
		newPath.removeLast()
		setPath(newPath)
	}

	/// Completes the current page, applying its pending choice, and goes on,
	/// or finishes after the last.
	func advance() {
		guard let currentPage else {
			return
		}
		advance(from: currentPage)
	}

	/// As `advance()`, but only while `page` is the current page, so a second
	/// tap on a page's button while the next page comes in does nothing.
	/// The pages' own buttons call this.
	func advance(from page: StoryIntroduction.Page) {
		complete(page, appliesPendingChoice: true)
	}

	/// As `advance()`, without applying the page's pending choice. Only for
	/// optional pages (`canSkip`); does nothing on the others.
	func skip() {
		guard let currentPage else {
			return
		}
		skip(from: currentPage)
	}

	/// As `skip()`, but only while `page` is the current page.
	func skip(from page: StoryIntroduction.Page) {
		guard page.isOptional else {
			return
		}
		complete(page, appliesPendingChoice: false)
	}
}

private extension StoryIntroductionFlow {

	func complete(_ page: StoryIntroduction.Page, appliesPendingChoice: Bool) {
		guard !isFinished, page == currentPage else {
			return
		}
		if appliesPendingChoice, let applyPendingChoice, !applyPendingChoice(page) {
			return
		}
		if recordsCompletion {
			StoryIntroduction.markPageCompleted(page)
		}
		guard let nextPage = StoryIntroduction.page(after: page, in: pages) else {
			isFinished = true
			finishHandler?()
			return
		}
		setPath(path + [nextPage])
	}

	func setPath(_ newPath: [StoryIntroduction.Page]) {
		guard !animatesSteps else {
			path = newPath
			return
		}
		var transaction = Transaction()
		transaction.disablesAnimations = true
		withTransaction(transaction) {
			path = newPath
		}
	}
}
