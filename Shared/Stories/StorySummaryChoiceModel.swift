//
//  StorySummaryChoiceModel.swift
//  Wireloom
//
//  The state behind the controls that choose how AI summaries are written
//  (design 10): Local, Private Cloud Compute, Claude or Disabled; the
//  automatic-start setting; for Claude the API key and the two models; and
//  for the cloud providers the Reading Limits. Used by the introduction on
//  both platforms and by the Stories settings. It reads and writes
//  `StorySummarySettings` and `StorySummaryAPIKey`, and follows changes made
//  elsewhere. It holds no view code.
//

import Foundation
import Observation
import StorySummarizer

@MainActor @Observable final class StorySummaryChoiceModel {

	private(set) var choice = StorySummarySettings.choice
	/// Use Reader View Text. Turned on only by `acceptReaderViewTextDisclaimer()`.
	private(set) var usesReaderViewText = StorySummarySettings.usesReaderViewText
	/// Warn About Limited Source Text.
	private(set) var warnsAboutLimitedSourceText = StorySummarySettings.warnsAboutLimitedSourceText
	private(set) var startsImmediately = StorySummarySettings.startsImmediately
	private(set) var storyModel = StorySummarySettings.storyModel
	private(set) var articleModel = StorySummarySettings.articleModel
	private(set) var readingLimits = StorySummarySettings.readingLimits
	private(set) var onDeviceAvailability = StorySummarySettings.onDeviceAvailability
	private(set) var privateCloudComputeAvailability = StorySummarySettings.privateCloudComputeAvailability
	/// The text of the API key field. It is stored by `saveAPIKey()`.
	var apiKey: String
	/// Set when the key could not be stored.
	var apiKeyErrorMessage: String?

	/// The key as last read from, or written to, the keychain.
	@ObservationIgnored private var storedAPIKey: String

	init() {
		let storedAPIKey = StorySummaryAPIKey.current ?? ""
		self.storedAPIKey = storedAPIKey
		self.apiKey = storedAPIKey
		NotificationCenter.default.addObserver(self, selector: #selector(handleStorySummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)
		// Both can change in the AI Summary and Coverage Gap panels while Settings is open.
		NotificationCenter.default.addObserver(self, selector: #selector(handleStorySummaryDidChange(_:)), name: .StorySummaryReaderViewTextDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStorySummaryDidChange(_:)), name: .StorySummaryLimitedSourceTextWarningDidChange, object: nil)
	}

	// MARK: Choices

	/// The choices to list, in order: Local, Private Cloud Compute (only in
	/// builds that have it), Claude, Disabled.
	var choices: [SummaryProviderChoice] {
		SummaryProviderChoice.allCases
	}

	/// Why Local cannot be chosen right now. Nil when it can.
	var localUnavailableText: String? {
		onDeviceAvailability.unavailableReason.map { StorySummaryStrings.text(for: $0) }
	}

	/// Why Private Cloud Compute cannot be chosen right now. Nil when it can.
	var privateCloudComputeUnavailableText: String? {
		privateCloudComputeAvailability.unavailableReason.map { StorySummaryStrings.text(for: $0) }
	}

	/// Why `option` cannot be chosen, for the dimmed row's subtitle. Nil when it can.
	func unavailableText(for option: SummaryProviderChoice) -> String? {
		switch option {
		case .local:
			localUnavailableText
		case .privateCloudCompute:
			privateCloudComputeUnavailableText
		case .claude, .disabled:
			nil
		}
	}

	/// Local and Private Cloud Compute can be chosen only while they can be used.
	func canChoose(_ option: SummaryProviderChoice) -> Bool {
		switch option {
		case .local:
			onDeviceAvailability.isAvailable
		case .privateCloudCompute:
			PrivateCloudComputeSupport.isBuilt && privateCloudComputeAvailability.isAvailable
		case .claude, .disabled:
			true
		}
	}

	// MARK: What shows

	/// Use Reader View Text is hidden when summaries are Disabled.
	var showsReaderViewText: Bool {
		choice != .disabled
	}

	/// Warn About Limited Source Text is hidden when summaries are Disabled
	/// and while Use Reader View Text is on, when there is nothing to warn about.
	var showsLimitedSourceTextWarning: Bool {
		choice != .disabled && !usesReaderViewText
	}

	/// The automatic-start setting is hidden when summaries are Disabled.
	var showsStartsImmediately: Bool {
		choice != .disabled
	}

	/// The Claude section (key and models) shows only for Claude.
	var showsClaudeSettings: Bool {
		choice == .claude
	}

	/// Reading Limits show for Claude and Private Cloud Compute.
	var showsReadingLimits: Bool {
		choice.usesReadingLimits
	}

	/// Reset to Defaults is disabled while all three are at their defaults.
	var canResetReadingLimits: Bool {
		!readingLimits.isDefault
	}

	// MARK: Actions

	/// Stores the user's choice. Does nothing for a choice that cannot be made.
	func choose(_ option: SummaryProviderChoice) {
		guard canChoose(option) else {
			return
		}
		choice = option
		StorySummarySettings.choice = option
	}

	/// Stores the choice now showing, so that it stays the user's choice
	/// even if the on-device model becomes available, or stops being so, later.
	func confirmChoice() {
		StorySummarySettings.choice = choice
	}

	func setStartsImmediately(_ isOn: Bool) {
		startsImmediately = isOn
		StorySummarySettings.startsImmediately = isOn
	}

	/// The disclaimer's I Understand, Turn On: the only way Use Reader View Text is turned on.
	func acceptReaderViewTextDisclaimer() {
		StorySummarySettings.acceptReaderViewTextDisclaimer()
		usesReaderViewText = StorySummarySettings.usesReaderViewText
	}

	/// Turns Use Reader View Text off, at once and with no confirmation.
	func turnOffReaderViewText() {
		StorySummarySettings.turnOffReaderViewText()
		usesReaderViewText = StorySummarySettings.usesReaderViewText
	}

	func setWarnsAboutLimitedSourceText(_ isOn: Bool) {
		warnsAboutLimitedSourceText = isOn
		StorySummarySettings.warnsAboutLimitedSourceText = isOn
	}

	func chooseStoryModel(_ model: SummaryModel) {
		storyModel = model
		StorySummarySettings.storyModel = model
	}

	func chooseArticleModel(_ model: SummaryModel) {
		articleModel = model
		StorySummarySettings.articleModel = model
	}

	/// Sources per Story, from 2 to 20.
	func setSourcesPerStory(_ count: Int) {
		var limits = readingLimits
		limits.sourcesPerStory = count
		setReadingLimits(limits)
	}

	/// Text per Source, one of `SummaryReadingLimits.textPerSourceOptions`.
	func setTextPerSource(_ characters: Int) {
		var limits = readingLimits
		limits.textPerSource = characters
		setReadingLimits(limits)
	}

	/// Article Length, one of `SummaryReadingLimits.articleLengthOptions`.
	func setArticleLength(_ characters: Int) {
		var limits = readingLimits
		limits.articleLength = characters
		setReadingLimits(limits)
	}

	/// Reset to Defaults: at once, with no confirmation.
	func resetReadingLimits() {
		setReadingLimits(SummaryReadingLimits.defaults)
	}

	/// Stores the key in the keychain, or removes it when the field is
	/// empty. Does nothing when the field has not been edited.
	func saveAPIKey() {
		guard apiKey != storedAPIKey else {
			return
		}
		do {
			try StorySummaryAPIKey.set(apiKey)
			storedAPIKey = StorySummaryAPIKey.current ?? ""
		} catch {
			apiKeyErrorMessage = error.localizedDescription
		}
	}

	/// Reads the settings again. A key that is being edited is left alone.
	/// Only values that changed are set, since the notification it follows
	/// also comes while summaries are written.
	func update() {
		let currentChoice = StorySummarySettings.choice
		if choice != currentChoice {
			choice = currentChoice
		}
		let currentStartsImmediately = StorySummarySettings.startsImmediately
		if startsImmediately != currentStartsImmediately {
			startsImmediately = currentStartsImmediately
		}
		let currentUsesReaderViewText = StorySummarySettings.usesReaderViewText
		if usesReaderViewText != currentUsesReaderViewText {
			usesReaderViewText = currentUsesReaderViewText
		}
		let currentWarnsAboutLimitedSourceText = StorySummarySettings.warnsAboutLimitedSourceText
		if warnsAboutLimitedSourceText != currentWarnsAboutLimitedSourceText {
			warnsAboutLimitedSourceText = currentWarnsAboutLimitedSourceText
		}
		let currentStoryModel = StorySummarySettings.storyModel
		if storyModel != currentStoryModel {
			storyModel = currentStoryModel
		}
		let currentArticleModel = StorySummarySettings.articleModel
		if articleModel != currentArticleModel {
			articleModel = currentArticleModel
		}
		let currentReadingLimits = StorySummarySettings.readingLimits
		if readingLimits != currentReadingLimits {
			readingLimits = currentReadingLimits
		}
		let currentOnDeviceAvailability = StorySummarySettings.onDeviceAvailability
		if onDeviceAvailability != currentOnDeviceAvailability {
			onDeviceAvailability = currentOnDeviceAvailability
		}
		let currentPrivateCloudComputeAvailability = StorySummarySettings.privateCloudComputeAvailability
		if privateCloudComputeAvailability != currentPrivateCloudComputeAvailability {
			privateCloudComputeAvailability = currentPrivateCloudComputeAvailability
		}

		let currentAPIKey = StorySummaryAPIKey.current ?? ""
		if apiKey == storedAPIKey && apiKey != currentAPIKey {
			apiKey = currentAPIKey
		}
		storedAPIKey = currentAPIKey
	}

	// MARK: Notifications

	@objc func handleStorySummaryDidChange(_ notification: Notification) {
		update()
	}
}

private extension StorySummaryChoiceModel {

	func setReadingLimits(_ limits: SummaryReadingLimits) {
		let normalizedLimits = limits.normalized
		readingLimits = normalizedLimits
		StorySummarySettings.readingLimits = normalizedLimits
	}
}
