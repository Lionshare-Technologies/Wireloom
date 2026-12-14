//
//  StorySummarySettings.swift
//  Wireloom
//
//  The AI summary settings (design 10): how summaries are written (Local,
//  Private Cloud Compute, Claude or Disabled), whether a press on the
//  toolbar's Summarize button starts at once, the two Claude models, the
//  Reading Limits, the one-time confirmation for upgraded Claude users, Use
//  Reader View Text, Warn About Limited Source Text and the warnings hidden
//  one at a time, and the user's Anthropic API key, which is kept in the
//  keychain. The words the settings show are in `StorySummaryStrings`.
//

import Foundation
import Secrets
import StorySummarizer

extension Notification.Name {
	/// Posted on the main actor when a summary's state changes (a stored
	/// summary was read, a request started, progressed, finished, failed or
	/// stopped), or a summary setting changes. Several changes in a row are
	/// posted once. Read the new state from `StorySummaryController`.
	static let StorySummaryDidChange = Notification.Name("StorySummaryDidChange")

	/// Posted on the main actor when Use Reader View Text is turned on or
	/// off, after `StorySummaryDidChange` has been scheduled, so settings
	/// screens can update their switch. Read the new value from
	/// `StorySummarySettings.usesReaderViewText`.
	static let StorySummaryReaderViewTextDidChange = Notification.Name("StorySummaryReaderViewTextDidChange")

	/// Posted on the main actor when Warn About Limited Source Text is turned
	/// on or off, after `StorySummaryDidChange` has been scheduled, so
	/// settings screens can update their switch. Read the new value from
	/// `StorySummarySettings.warnsAboutLimitedSourceText`.
	static let StorySummaryLimitedSourceTextWarningDidChange = Notification.Name("StorySummaryLimitedSourceTextWarningDidChange")
}

@MainActor enum StorySummarySettings {

	private static let choiceKey = "storySummaryProvider"
	/// The on/off switch this choice replaced. It is read, never written:
	/// on becomes Claude and off becomes Disabled, for whoever changed it.
	private static let legacyIsEnabledKey = "storySummariesEnabled"
	private static let startsImmediatelyKey = "storySummaryStartsImmediately"
	private static let storyModelKey = "storySummaryStoryModel"
	private static let articleModelKey = "storySummaryArticleModel"
	private static let sourcesPerStoryKey = "storySummarySourcesPerStory"
	private static let textPerSourceKey = "storySummaryTextPerSource"
	private static let articleLengthKey = "storySummaryArticleLength"
	/// "pending" while the one-time confirmation (design 5.1b) is owed,
	/// "settled" once it is not. Absent until worked out.
	private static let fullTextConfirmationKey = "storySummaryFullTextConfirmation"
	private static let confirmationPending = "pending"
	private static let confirmationSettled = "settled"
	private static let usesReaderViewTextKey = "storySummaryUsesReaderViewText"
	private static let readerViewTextConsentDateKey = "storySummaryReaderViewTextConsentDate"
	private static let warnsAboutLimitedSourceTextKey = "storySummaryWarnsAboutLimitedSourceText"
	private static let hiddenLimitedSourceTextWarningsKey = "storySummaryHiddenLimitedSourceTextWarnings"
	/// Read from user defaults on first use.
	private static var cachedHiddenLimitedSourceTextWarnings: HiddenLimitedSourceTextWarnings?

	// MARK: Choice

	/// How summaries are written. Until the user chooses, this is Local
	/// when the on-device model can be used and Claude when it cannot.
	/// Neither sends anything by itself: Local never does, and Claude does
	/// only with a stored key, when the user presses Summarize.
	///
	/// Setting it stores the choice, even when it is the one already in
	/// effect. Setting it to Claude records the agreement to the new wording
	/// (design 5.1b), since the settings show that wording beside the choice.
	static var choice: SummaryProviderChoice {
		get {
			settleFullTextConfirmationIfNeeded()
			return storedOrDefaultChoice
		}
		set {
			settleFullTextConfirmationIfNeeded()
			let previousChoice = storedOrDefaultChoice
			UserDefaults.standard.set(newValue.rawValue, forKey: choiceKey)
			if newValue == .claude {
				recordFullTextConfirmation()
			}
			if newValue != previousChoice {
				StorySummaryController.shared.settingsDidChange()
			}
		}
	}

	/// Whether Apple's on-device model can be used right now, and if not, why.
	static var onDeviceAvailability: OnDeviceModelAvailability {
		OnDeviceSummaryModel.availability
	}

	/// Whether Private Cloud Compute can be used right now, and if not, why.
	/// Always unavailable in this build (see `PrivateCloudSummaryClient`).
	static var privateCloudComputeAvailability: PrivateCloudComputeAvailability {
		PrivateCloudComputeSupport.availability
	}

	// MARK: Starting

	/// "Start Summarizing Immediately when the AI Summary button is pressed."
	/// On by default. It governs only what a press on the toolbar's
	/// Summarize button does; named commands always start (decision I).
	static var startsImmediately: Bool {
		get {
			UserDefaults.standard.object(forKey: startsImmediatelyKey) as? Bool ?? true
		}
		set {
			guard newValue != startsImmediately else {
				return
			}
			UserDefaults.standard.set(newValue, forKey: startsImmediatelyKey)
			StorySummaryController.shared.settingsDidChange()
		}
	}

	// MARK: Models

	/// Model for Stories. Claude Opus 5.5 until the user chooses another.
	static var storyModel: SummaryModel {
		get {
			storedModel(forKey: storyModelKey) ?? SummaryModel.standardForStories
		}
		set {
			setModel(newValue, forKey: storyModelKey, current: storyModel)
		}
	}

	/// Model for Articles. Claude Sonnet 5.5 until the user chooses another.
	static var articleModel: SummaryModel {
		get {
			storedModel(forKey: articleModelKey) ?? SummaryModel.standardForArticles
		}
		set {
			setModel(newValue, forKey: articleModelKey, current: articleModel)
		}
	}

	/// The Claude model for a scope.
	static func model(for scope: SummaryScope) -> SummaryModel {
		switch scope {
		case .article:
			articleModel
		case .story:
			storyModel
		}
	}

	// MARK: Reading Limits

	/// The three Reading Limits, for Claude and Private Cloud Compute.
	static var readingLimits: SummaryReadingLimits {
		get {
			let defaults = UserDefaults.standard
			let standard = SummaryReadingLimits.defaults
			let sources = defaults.object(forKey: sourcesPerStoryKey) as? Int ?? standard.sourcesPerStory
			let text = defaults.object(forKey: textPerSourceKey) as? Int ?? standard.textPerSource
			let article = defaults.object(forKey: articleLengthKey) as? Int ?? standard.articleLength
			return SummaryReadingLimits(sourcesPerStory: sources, textPerSource: text, articleLength: article).normalized
		}
		set {
			let limits = newValue.normalized
			guard limits != readingLimits else {
				return
			}
			let defaults = UserDefaults.standard
			defaults.set(limits.sourcesPerStory, forKey: sourcesPerStoryKey)
			defaults.set(limits.textPerSource, forKey: textPerSourceKey)
			defaults.set(limits.articleLength, forKey: articleLengthKey)
			StorySummaryController.shared.settingsDidChange()
		}
	}

	/// Reset to Defaults is disabled while this is true.
	static var readingLimitsAreDefault: Bool {
		readingLimits.isDefault
	}

	/// Reset to Defaults: acts at once, with no confirmation.
	static func resetReadingLimits() {
		readingLimits = SummaryReadingLimits.defaults
	}

	// MARK: One-time confirmation

	/// True while the one-time confirmation (design 5.1b) is owed: the user's
	/// choice was already Claude, with a key stored, before summaries read
	/// full pages, and they have not agreed to the new wording since. Only
	/// when the choice is Claude now.
	static var needsFullTextConfirmation: Bool {
		settleFullTextConfirmationIfNeeded()
		guard storedOrDefaultChoice == .claude else {
			return false
		}
		return UserDefaults.standard.string(forKey: fullTextConfirmationKey) == confirmationPending
	}

	/// Records the agreement: the confirmation's primary button, or choosing
	/// Claude again in Settings.
	static func recordFullTextConfirmation() {
		guard UserDefaults.standard.string(forKey: fullTextConfirmationKey) != confirmationSettled else {
			return
		}
		UserDefaults.standard.set(confirmationSettled, forKey: fullTextConfirmationKey)
		StorySummaryController.shared.settingsDidChange()
	}

	// MARK: Use Reader View Text

	/// "Use Reader View Text". Off by default: AI Summary and the Coverage
	/// Gap AI section then load no pages and work only from the text in each
	/// feed. It is turned on only by `acceptReaderViewTextDisclaimer()`, the
	/// disclaimer's I Understand, Turn On button.
	static var usesReaderViewText: Bool {
		UserDefaults.standard.bool(forKey: usesReaderViewTextKey)
	}

	/// When the user last accepted the disclaimer, or nil if they never have.
	/// Kept when the setting is turned off.
	static var readerViewTextConsentDate: Date? {
		UserDefaults.standard.object(forKey: readerViewTextConsentDateKey) as? Date
	}

	/// The disclaimer's I Understand, Turn On button: records the date of
	/// the agreement and turns Use Reader View Text on. Nothing is rewritten:
	/// a summary written from feed text offers Update instead.
	static func acceptReaderViewTextDisclaimer() {
		let defaults = UserDefaults.standard
		defaults.set(Date(), forKey: readerViewTextConsentDateKey)
		guard !usesReaderViewText else {
			return
		}
		defaults.set(true, forKey: usesReaderViewTextKey)
		readerViewTextDidChange()
	}

	/// Turns Use Reader View Text off. Needs no confirmation. The date of the
	/// agreement is kept. Pages still loading for a summary are stopped.
	static func turnOffReaderViewText() {
		guard usesReaderViewText else {
			return
		}
		UserDefaults.standard.set(false, forKey: usesReaderViewTextKey)
		readerViewTextDidChange()
	}

	// MARK: Warn About Limited Source Text

	/// "Warn About Limited Source Text" (design 5.2). On by default. When
	/// off, no "Limited source text." warning is shown anywhere: article,
	/// story or Coverage Gap. Turned off by the warning's For All Articles and
	/// Stories, and back on only here. It does not change whether Use Reader
	/// View Text… can be offered.
	static var warnsAboutLimitedSourceText: Bool {
		get {
			UserDefaults.standard.object(forKey: warnsAboutLimitedSourceTextKey) as? Bool ?? true
		}
		set {
			guard newValue != warnsAboutLimitedSourceText else {
				return
			}
			UserDefaults.standard.set(newValue, forKey: warnsAboutLimitedSourceTextKey)
			StorySummaryController.shared.settingsDidChange()
			NotificationCenter.default.post(name: .StorySummaryLimitedSourceTextWarningDidChange, object: nil)
		}
	}

	/// Whether the user hid the warning for this article or story with Just This One.
	static func isLimitedSourceTextWarningHidden(for target: SummaryTarget) -> Bool {
		hiddenLimitedSourceTextWarnings.contains(target.hiddenWarningKey)
	}

	/// Just This One: hides the warning for this article or story, and keeps
	/// it hidden. Only the most recent 500 are remembered. Posts nothing:
	/// call through `StorySummaryController.hideLimitedSourceTextWarning(for:)`,
	/// which refreshes the panel.
	static func hideLimitedSourceTextWarning(for target: SummaryTarget) {
		var hidden = hiddenLimitedSourceTextWarnings
		hidden.insert(target.hiddenWarningKey)
		cachedHiddenLimitedSourceTextWarnings = hidden
		UserDefaults.standard.set(hidden.keys, forKey: hiddenLimitedSourceTextWarningsKey)
	}
}

private extension StorySummarySettings {

	static var storedOrDefaultChoice: SummaryProviderChoice {
		let defaults = UserDefaults.standard
		return SummaryProviderChoice.resolved(
			storedChoice: defaults.string(forKey: choiceKey),
			legacyIsEnabled: defaults.object(forKey: legacyIsEnabledKey) as? Bool,
			isOnDeviceModelAvailable: onDeviceAvailability.isAvailable
		)
	}

	/// Works out, once, whether the confirmation is owed. This runs on the
	/// first read or change of a summary setting in this version, before
	/// anything in this version can have changed the choice or the key, so
	/// it sees the settings the earlier version left: someone with Claude
	/// chosen and a key stored agreed only to headlines and excerpts.
	static func settleFullTextConfirmationIfNeeded() {
		let defaults = UserDefaults.standard
		guard defaults.string(forKey: fullTextConfirmationKey) == nil else {
			return
		}
		let wasClaudeWithKey = storedOrDefaultChoice == .claude && StorySummaryAPIKey.exists
		defaults.set(wasClaudeWithKey ? confirmationPending : confirmationSettled, forKey: fullTextConfirmationKey)
	}

	static var hiddenLimitedSourceTextWarnings: HiddenLimitedSourceTextWarnings {
		if let cachedHiddenLimitedSourceTextWarnings {
			return cachedHiddenLimitedSourceTextWarnings
		}
		let keys = UserDefaults.standard.stringArray(forKey: hiddenLimitedSourceTextWarningsKey) ?? []
		let hidden = HiddenLimitedSourceTextWarnings(keys: keys)
		cachedHiddenLimitedSourceTextWarnings = hidden
		return hidden
	}

	static func readerViewTextDidChange() {
		StorySummaryController.shared.settingsDidChange()
		NotificationCenter.default.post(name: .StorySummaryReaderViewTextDidChange, object: nil)
	}

	static func storedModel(forKey key: String) -> SummaryModel? {
		UserDefaults.standard.string(forKey: key).flatMap(SummaryModel.init(rawValue:))
	}

	static func setModel(_ model: SummaryModel, forKey key: String, current: SummaryModel) {
		guard model != current else {
			return
		}
		UserDefaults.standard.set(model.rawValue, forKey: key)
		StorySummaryController.shared.settingsDidChange()
	}
}

/// The user's Anthropic API key. It is stored only in the keychain, through
/// `CredentialsManager`, and kept in memory once read. It is never written to
/// user defaults or files, and never logged.
@MainActor enum StorySummaryAPIKey {

	private static let server = "api.anthropic.com"
	private static let username = "Wireloom Story Summaries"
	private static var cachedKey: String?
	private static var hasReadKeychain = false

	/// The stored key, or nil when there is none.
	static var current: String? {
		if !hasReadKeychain {
			hasReadKeychain = true
			let credentials = try? CredentialsManager.retrieveCredentials(type: .basic, server: server, username: username)
			cachedKey = credentials?.secret
		}
		guard let cachedKey, !cachedKey.isEmpty else {
			return nil
		}
		return cachedKey
	}

	static var exists: Bool {
		current != nil
	}

	/// Stores `key`, or removes the stored key when `key` is blank.
	static func set(_ key: String) throws {
		let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
		guard trimmedKey != (current ?? "") else {
			return
		}
		// Work out the confirmation from the settings as they were, before the key changes.
		_ = StorySummarySettings.choice
		if trimmedKey.isEmpty {
			try CredentialsManager.removeCredentials(type: .basic, server: server, username: username)
			cachedKey = nil
		} else {
			let credentials = Credentials(type: .basic, username: username, secret: trimmedKey)
			try CredentialsManager.storeCredentials(credentials, server: server)
			cachedKey = trimmedKey
		}
		StorySummaryController.shared.settingsDidChange()
	}
}
