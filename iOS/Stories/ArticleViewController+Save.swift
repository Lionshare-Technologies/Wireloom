//
//  ArticleViewController+Save.swift
//  Wireloom
//
//  Save in the article’s bottom bar (Technotes/Wireloom12Design.md 3). While
//  the article in view was opened from Stories or Coverage Gaps and belongs
//  to a story, the bar’s second button is Save, a bookmark, instead of Star:
//  a tap saves or unsaves the story, and holding it offers Saved, Notify Me
//  of Updates and Star This Article. Saving with a tap shows a short message
//  above the bar (StorySavedMessageView). For any other article the button
//  is Star, as it always was.
//

import UIKit
import Articles
import StoryKit

extension ArticleViewController {

	/// The story the Save button saves, or nil while the button is Star.
	var storyForSaveButton: Story? {
		guard let article, let coordinator, coordinator.showsCoverageSourcesInPlace else {
			return nil
		}
		return StoryCoordinator.shared.story(for: article)
	}

	/// The bar’s second button: Save for a story’s article opened from Stories or Coverage Gaps, Star otherwise.
	@objc func toggleStarOrSave(_ sender: Any?) {
		guard let story = storyForSaveButton else {
			coordinator?.toggleStarredForCurrentArticle()
			return
		}
		let savedStories = SavedStories.shared
		let wasSaved = savedStories.isSaved(story)
		storySavedMessageView?.dismiss()
		savedStories.setSaved(!wasSaved, for: story)
		if !wasSaved && savedStories.isSaved(story) {
			showStorySavedMessage(for: story)
		}
	}

	/// Sets the button’s symbol, colour, names and menu for the article now showing.
	func updateStarOrSaveButton() {
		guard isViewLoaded else {
			return
		}
		if let story = storyForSaveButton {
			updateSaveButton(isSaved: SavedStories.shared.isSaved(story))
		} else {
			updateStarButton()
		}
	}

	@objc func handleSavedStoriesDidChange(_ notification: Notification) {
		updateStarOrSaveButton()
	}

	/// Another article is showing: the message was about the previous one, and a story opened
	/// from Stories or Coverage Gaps has had its sources seen, so its Updated tag goes.
	func savedStoryArticleDidChange() {
		storySavedMessageView?.dismiss()
		if let story = storyForSaveButton {
			SavedStories.shared.markUpdateSeen(story)
		}
	}
}

private extension ArticleViewController {

	func updateSaveButton(isSaved: Bool) {
		let symbolName = isSaved ? StorySavingStrings.savedSymbolName : StorySavingStrings.saveSymbolName
		setToolbarImage(UIImage(systemName: symbolName), on: starButton)
		starButton.tintColor = isSaved ? Assets.Colors.primaryAccent : Self.toolbarButtonTintColor
		starButton.accessibilityLabel = StorySavingStrings.saveStoryTitle
		starButton.accessibilityValue = isSaved ? StorySavingStrings.savedTitle : StorySavingStrings.notSavedTitle
		starButton.largeContentTitle = StorySavingStrings.saveTitle
		if starButton.menu == nil {
			// Shown when the button is held: the tap saves.
			let menuElement = UIDeferredMenuElement.uncached { [weak self] completion in
				completion(self?.saveMenuElements() ?? [])
			}
			starButton.menu = UIMenu(children: [menuElement])
		}
	}

	func updateStarButton() {
		let isStarred = article?.status.starred ?? false
		if isStarred {
			setToolbarImage(Assets.Images.starClosed, on: starButton)
			starButton.accessibilityLabel = NSLocalizedString("Selected - Star Article", comment: "Selected - Star Article")
			starButton.largeContentTitle = NSLocalizedString("Unstar", comment: "Unstar")
		} else {
			setToolbarImage(Assets.Images.starOpen, on: starButton)
			starButton.accessibilityLabel = NSLocalizedString("Star Article", comment: "Star Article")
			starButton.largeContentTitle = NSLocalizedString("Star", comment: "Star")
		}
		starButton.tintColor = Self.toolbarButtonTintColor
		starButton.accessibilityValue = nil
		if starButton.menu != nil {
			starButton.menu = nil
		}
	}

	/// Saved and Notify Me of Updates, each with a checkmark while on, then Star This Article
	/// for the article showing. Built each time the menu opens.
	func saveMenuElements() -> [UIMenuElement] {
		guard let article, let story = storyForSaveButton else {
			return []
		}
		let savedStories = SavedStories.shared
		let isSaved = savedStories.isSaved(story)
		let notifiesOfUpdates = isSaved && savedStories.notifiesOfUpdates(story)

		let savedAction = UIAction(title: StorySavingStrings.savedTitle, image: UIImage(systemName: StorySavingStrings.savedSymbolName), state: isSaved ? .on : .off) { [weak self] _ in
			self?.storySavedMessageView?.dismiss()
			SavedStories.shared.setSaved(!isSaved, for: story)
		}
		let notifyAction = UIAction(title: StorySavingStrings.notifyMeOfUpdatesTitle, image: UIImage(systemName: StorySavingStrings.notifySymbolName), attributes: isSaved ? [] : [.disabled], state: notifiesOfUpdates ? .on : .off) { _ in
			SavedStories.shared.setNotifiesOfUpdates(!notifiesOfUpdates, for: story)
		}
		let starTitle = article.status.starred ? StorySavingStrings.unstarThisArticleTitle : StorySavingStrings.starThisArticleTitle
		let starAction = UIAction(title: starTitle) { [weak self] _ in
			// The same path as the Star button and the keyboard’s Toggle Starred Status.
			self?.coordinator?.toggleStarredForCurrentArticle()
		}
		let starSection = UIMenu(options: .displayInline, children: [starAction])
		return [savedAction, notifyAction, starSection]
	}

	func showStorySavedMessage(for story: Story) {
		guard isViewLoaded, view.window != nil else {
			return
		}
		let container: UIView = navigationController?.view ?? view
		storySavedMessageView = StorySavedMessageView.show(in: container, above: toolbarButtonRowView, story: story)
	}
}
