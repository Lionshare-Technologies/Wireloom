//
//  StorySummaryController.swift
//  Wireloom
//
//  AI summaries of the article being read and of its story (design
//  Technotes/AISummaryDesign.md). Summaries are written on this device by
//  Apple's on-device model (Local), by Apple's Private Cloud Compute (not
//  built yet), or by Claude with the user's own Anthropic API key, as the
//  user chose in the Stories settings. They are stored in the stories
//  database: one per story, one per article.
//
//  A summary starts only when the user asks for one (design 3): the
//  toolbar's Summarize button, a command or button named Summarize Article
//  or Summarize Story, Summarize Again, Update or Try Again. All of them go
//  through `press(_:scope:article:)` to `requestSummary(for:plan:)`, the one
//  place a request starts. It sends text to Anthropic only when the choice
//  is Claude, a key is stored and the one-time confirmation is not owed; a
//  Local request never falls back to any network provider; and nothing here
//  logs the API key, a request or a response.
//
//  Unless the user has accepted the disclaimer and turned on Use Reader View
//  Text, no page is loaded: every source is read from its feed text
//  (PrePublishPlan B), and the panel warns when that text is short.
//

import Foundation
import os
import RSCore
import Articles
import Account
import StoryKit
import StoriesDatabase
import StorySummarizer

@MainActor final class StorySummaryController {

	static let shared = StorySummaryController()

	/// What the database holds for a target, once read.
	fileprivate enum Stored<Record> {
		case absent
		case record(Record)
	}

	/// The provider a request runs with, and what it needs.
	fileprivate enum JobProvider: Sendable {
		case onDevice
		case privateCloudCompute
		case claude(model: SummaryModel, apiKey: String)

		var provider: SummaryProvider {
			switch self {
			case .onDevice:
				.onDevice
			case .privateCloudCompute:
				.privateCloudCompute
			case .claude:
				.claude
			}
		}

		var writer: SummaryWriter {
			switch self {
			case .onDevice:
				.onDevice
			case .privateCloudCompute:
				.privateCloudCompute
			case .claude(let model, _):
				.claude(modelName: model.displayName)
			}
		}

		var modelIdentifier: String {
			switch self {
			case .onDevice:
				OnDeviceSummaryModel.modelIdentifier
			case .privateCloudCompute:
				PrivateCloudComputeSupport.modelIdentifier
			case .claude(let model, _):
				model.rawValue
			}
		}
	}

	/// Everything a request needs that is known when it starts.
	fileprivate struct SummaryPlan: Sendable {
		let target: SummaryTarget
		/// One per source, in credited order, without text yet.
		let articles: [SummaryArticle]
		/// Each article's source ID (`feedID`).
		let sourceIDs: [ArticleKey: String]
		/// The article being read, when known.
		let currentArticleKey: ArticleKey?
		/// Article scope: the article itself.
		let article: Article?
		/// Story scope: every member, and the number of sources, now.
		let storyArticleKeys: Set<ArticleKey>
		let storySourceCount: Int
		/// Story scope: the story's coverage gap, when it has a listed one
		/// and Coverage Gaps is unlocked (Technotes/CoverageGapsDesign.md 9.3).
		let gap: SummaryGapContext?
	}

	/// The feed-text warning for a target, and the story members it was
	/// worked out for, so it is worked out again when they change.
	fileprivate struct FeedTextCheck {
		let memberKeys: Set<ArticleKey>
		let warning: SummaryIncompleteDataWarning?
	}

	fileprivate struct Job {
		let id: UUID
		let provider: JobProvider
		/// "Summarize on This Device" from a Private Cloud Compute error.
		let isOnDeviceByRequest: Bool
		/// Whether its pages may be loaded. Such a job is stopped if Use
		/// Reader View Text is turned off before it starts writing.
		let loadsPages: Bool
		var rows: [SummarySourceRow]
		var condensingProgress: SummaryStageProgress?
		var isWriting = false
		var parser = SummaryOutputParser()
		var task: Task<Void, Never>?
	}

	private var jobs = [SummaryTarget: Job]()
	private var failures = [SummaryTarget: SummaryFailure]()
	private var stopNotes = [SummaryTarget: SummaryStopNote]()
	private var newlyWritten = Set<SummaryTarget>()
	private var storedStorySummaries = [String: Stored<StorySummaryRecord>]()
	private var storedArticleSummaries = [ArticleKey: Stored<ArticleSummaryRecord>]()
	private var lookupsInFlight = Set<SummaryTarget>()
	/// "Limited source text." before anything is written, by target, worked
	/// out from the feed text already stored. Cleared when a setting changes.
	private var feedTextChecks = [SummaryTarget: FeedTextCheck]()
	private var feedTextChecksInFlight = Set<SummaryTarget>()
	private var isChangeNotificationPending = false
	/// Made on first use, so nothing network-related exists until a request is sent to Anthropic.
	private lazy var claudeSummarizer = StorySummarizer()
	/// Uses only the model on this device. It has no network client.
	private lazy var onDeviceSummarizer = StorySummarizer.onDevice()
	/// A stub that always fails until Private Cloud Compute is built.
	private lazy var privateCloudSummarizer = StorySummarizer.privateCloudCompute()

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "StorySummaryController")

	// MARK: - Availability

	/// False when summaries are Disabled: there are no entry points on iOS,
	/// and on Mac the toolbar item and menu commands are dimmed.
	var isEnabled: Bool {
		StorySummarySettings.choice != .disabled
	}

	/// Whether the article can be summarized: it has a web link or text.
	/// Summarize is disabled otherwise.
	func canSummarize(_ article: Article) -> Bool {
		if let link = article.preferredLink, !link.isEmpty {
			return true
		}
		let text = article.contentHTML ?? article.contentText ?? article.summary ?? ""
		return !text.isEmpty
	}

	/// The article's story when it has two or more sources, so it can have a
	/// story summary; nil otherwise. Summarize Story and the scope switch
	/// appear only when this is not nil.
	func summarizableStory(for article: Article) -> Story? {
		guard let story = StoryCoordinator.shared.story(for: article), SummaryScope.canSummarizeStory(sourceCount: story.sourceCount) else {
			return nil
		}
		return story
	}

	// MARK: - Scope

	/// The scope a press on the toolbar's Summarize button opens on (design
	/// 3.1): the scope of a request running for this article; otherwise
	/// Story from Stories and Coverage Gaps (`isShownFromStoryList`, from
	/// `SmartFeedsController.isStoryFeed` for the window's sidebar
	/// selection), unless the story has dropped to one source; otherwise Article.
	func scopeForToolbarPress(article: Article, isShownFromStoryList: Bool) -> SummaryScope {
		let storySourceCount = summarizableStory(for: article)?.sourceCount ?? 0
		return SummaryScope.scopeForToolbarPress(isShownFromStoryList: isShownFromStoryList, storySourceCount: storySourceCount, runningScope: runningScope(for: article))
	}

	/// The scope of a request running for the article or its story, if any.
	func runningScope(for article: Article) -> SummaryScope? {
		if let story = summarizableStory(for: article), jobs[.story(story.id)] != nil {
			return .story
		}
		if jobs[.article(Self.articleKey(for: article))] != nil {
			return .article
		}
		return nil
	}

	/// True while a summary of the article or its story is being made: the
	/// toolbar symbol animates and its accessibility value is "Summarizing".
	func isWorking(for article: Article) -> Bool {
		runningScope(for: article) != nil
	}

	/// True when a summary is stored for the article or its story: the
	/// toolbar symbol takes the accent colour, and its accessibility value is
	/// "Summary available". Reads the database the first time; a change
	/// notification follows when the answer changes.
	func hasStoredSummary(for article: Article) -> Bool {
		if hasStoredSummary(for: .article(Self.articleKey(for: article))) {
			return true
		}
		guard let story = summarizableStory(for: article) else {
			return false
		}
		return hasStoredSummary(for: .story(story.id))
	}

	/// The Coverage section's link: "Show Story Summary" when a story
	/// summary is stored, "Summarize Story" otherwise.
	func hasStoredStorySummary(storyID: String) -> Bool {
		hasStoredSummary(for: .story(storyID))
	}

	// MARK: - State

	/// What the panel shows for one scope of the article. Reads only the
	/// local database; never starts a request.
	func state(for scope: SummaryScope, article: Article) -> SummaryScopeState {
		guard isEnabled else {
			return .disabled
		}
		switch scope {
		case .article:
			return state(for: .article(Self.articleKey(for: article)), article: article, story: nil)
		case .story:
			guard let story = summarizableStory(for: article) else {
				return .idle(idleState(for: .story, story: nil, stopNote: nil))
			}
			return state(for: .story(story.id), article: article, story: story)
		}
	}

	// MARK: - Pressing

	/// A press on the toolbar's Summarize button: works out the scope (design
	/// 3.1), acts on it, and returns it, so the panel can open on it.
	@discardableResult
	func pressToolbarButton(article: Article, isShownFromStoryList: Bool) -> SummaryScope {
		let scope = scopeForToolbarPress(article: article, isShownFromStoryList: isShownFromStoryList)
		press(.toolbarButton, scope: scope, article: article)
		return scope
	}

	/// The user asked for a summary of `scope`: with the toolbar button
	/// (`.toolbarButton`), with a command or button named Summarize Article
	/// or Summarize Story (`.namedCommand`), or with Summarize Again, Update
	/// or Try Again (`.summarizeAgain`). What happens follows
	/// `SummaryPressRule`: a stored summary is shown and nothing is sent; the
	/// toolbar button waits when the automatic start is off; the one-time
	/// confirmation comes first when it is owed.
	func press(_ trigger: SummaryTrigger, scope: SummaryScope, article: Article) {
		switch scope {
		case .article:
			press(trigger, target: .article(Self.articleKey(for: article)), article: article)
		case .story:
			guard let story = summarizableStory(for: article) else {
				return
			}
			press(trigger, target: .story(story.id), article: article)
		}
	}

	/// The confirmation's primary button (design 5.1b): records the
	/// agreement, then starts the scope it is shown for.
	func confirmFullTextAndSummarize(scope: SummaryScope, article: Article) {
		StorySummarySettings.recordFullTextConfirmation()
		press(.namedCommand, scope: scope, article: article)
	}

	/// "Summarize on This Device" on a Private Cloud Compute error: this one
	/// request on the on-device model. The stored choice does not change.
	/// Does nothing unless the choice is Private Cloud Compute and Local can
	/// be used: nothing ever moves away from the device.
	func summarizeOnThisDevice(scope: SummaryScope, article: Article) {
		guard let summaryTarget = target(for: scope, article: article), let plan = makePlan(for: summaryTarget, article: article) else {
			return
		}
		requestSummary(for: summaryTarget, plan: plan, isOnDeviceByRequest: true)
	}

	/// Stop: cancels the scope's request. Nothing it wrote is kept, and the
	/// scope returns to its stored summary or its idle state.
	func stop(scope: SummaryScope, article: Article) {
		guard let summaryTarget = target(for: scope, article: article), let job = jobs[summaryTarget] else {
			return
		}
		job.task?.cancel()
		jobs[summaryTarget] = nil
		let isCloud = job.provider.provider != .onDevice
		stopNotes[summaryTarget] = isCloud && !job.isWriting ? .stoppedBeforeSent : .nothingWritten
		postSummaryDidChange()
	}

	// MARK: - Settings

	/// Call when a summary setting changes, or the API key is stored or
	/// removed. Requests under way for a provider that is no longer the
	/// user's choice are cancelled, and so are requests to Anthropic once
	/// the key is gone, and requests still loading pages once Use Reader
	/// View Text is turned off.
	func settingsDidChange() {
		let choice = StorySummarySettings.choice
		for (target, job) in jobs where !Self.mayContinue(job, choice: choice) {
			job.task?.cancel()
			jobs[target] = nil
		}
		failures.removeAll()
		feedTextChecks.removeAll()
		postSummaryDidChange()
	}

	// MARK: - Use Reader View Text

	/// True while Use Reader View Text is off, so the "Limited source text."
	/// warning can offer Use Reader View Text…, which shows the disclaimer.
	var canOfferReaderViewText: Bool {
		!StorySummarySettings.usesReaderViewText
	}

	// MARK: - Hiding the limited-text warning (PrePublishDesign 5.2)

	/// Just This One: hides the "Limited source text." warning for this
	/// article or story only, and keeps it hidden. The panel refreshes at once.
	func hideLimitedSourceTextWarning(for target: SummaryTarget) {
		StorySummarySettings.hideLimitedSourceTextWarning(for: target)
		postSummaryDidChange()
	}

	/// Just This One in the AI Summary panel, for the scope shown.
	func hideLimitedSourceTextWarning(scope: SummaryScope, article: Article) {
		guard let summaryTarget = target(for: scope, article: article) else {
			return
		}
		hideLimitedSourceTextWarning(for: summaryTarget)
	}

	/// Just This One in the Coverage Gap panel's AI section: hides it for the
	/// article's story, in this section and in the AI Summary panel's Story scope.
	func hideCoverageGapLimitedSourceTextWarning(article: Article) {
		hideLimitedSourceTextWarning(scope: .story, article: article)
	}

	/// For All Articles and Stories: turns Warn About Limited Source Text off.
	func hideLimitedSourceTextWarningEverywhere() {
		StorySummarySettings.warnsAboutLimitedSourceText = false
	}
}

// MARK: - Coverage Gap comparison

extension StorySummaryController {

	/// True when the summary choice can't be used until it is set up: Claude without an API key, or Local or
	/// Private Cloud Compute unavailable. The AI Summary panel then opens on a note that leads to Stories
	/// settings, and on iPad it is a popover from the Summarize button, not a sheet (SummaryPanelPresenter).
	var summaryChoiceNeedsSetup: Bool {
		unavailableFailure(for: .article) != nil
	}


	/// What the Coverage Gap panel's What the Coverage Emphasises section
	/// shows for the article's story (Technotes/CoverageGapsDesign.md 9.5).
	/// Reads only the local database; never starts a request.
	func coverageGapAIState(for article: Article) -> CoverageGapAIState {
		let scopeState = state(for: .story, article: article)
		switch scopeState {
		case .disabled:
			return .hidden
		case .checking:
			return .checking
		case .idle(let idle):
			if idle.isConfirmation {
				return .confirmation(idle)
			}
			let modelName = idle.choice == .claude ? idle.modelName : nil
			return .notStarted(CoverageGapAIIdle(choice: idle.choice, modelName: modelName, stopNote: idle.stopNote, incompleteDataWarning: idle.incompleteDataWarning, canOfferReaderViewText: idle.canOfferReaderViewText))
		case .reading(let reading):
			return .reading(reading)
		case .writing(let writing):
			return .writing(writing)
		case .done(let display):
			if let gapText = display.output.gap {
				return .done(gap: gapText, display: display)
			}
			if display.isNew {
				return .noComparisonWritten
			}
			return .writtenWithoutComparison(display)
		case .failed(let failure):
			return Self.gapAIState(for: failure)
		}
	}

	/// Compare Coverage with AI, and Try Again: starts the story summary in
	/// place, because the control names the action, as Summarize Story does.
	/// A stored summary without a comparison is replaced, as Summarize Again
	/// does; one with a comparison is only shown. The usual rules apply: the
	/// one-time confirmation comes first where it is owed, nothing is sent to
	/// Anthropic unless the choice is Claude and a key is stored, and Local
	/// never falls back to a network provider.
	func compareCoverage(article: Article) {
		guard isEnabled, let story = summarizableStory(for: article) else {
			return
		}
		let target = SummaryTarget.story(story.id)
		if storedStorySummaries[story.id] == nil && StoryCoordinator.shared.storiesDatabase != nil {
			// Find out what is stored first.
			Task {
				await self.loadStoredSummary(for: target)
				if self.storedStorySummaries[story.id] != nil {
					self.compareCoverage(article: article)
				}
			}
			return
		}
		let trigger: SummaryTrigger = storedSummaryLacksComparison(storyID: story.id) ? .summarizeAgain : .namedCommand
		press(trigger, target: target, article: article)
	}

	/// The confirmation's primary button when it is shown in the Coverage
	/// Gap panel: records the agreement, then compares.
	func confirmFullTextAndCompareCoverage(article: Article) {
		StorySummarySettings.recordFullTextConfirmation()
		compareCoverage(article: article)
	}

	/// Stop in the Coverage Gap panel: stops the story summary.
	func stopCoverageComparison(article: Article) {
		stop(scope: .story, article: article)
	}
}

private extension StorySummaryController {

	/// True when a story summary is stored and has no `GAP:` line,
	/// including one stored by an earlier version.
	func storedSummaryLacksComparison(storyID: String) -> Bool {
		guard case .some(.record(let record)) = storedStorySummaries[storyID] else {
			return false
		}
		if record.isLegacyFormat {
			return true
		}
		return SummaryOutputParser.parse(record.summary).gap == nil
	}

	static func gapAIState(for failure: SummaryFailure) -> CoverageGapAIState {
		switch failure.error {
		case .contextWindowExceeded:
			// The story did not fit the on-device model even shortened.
			return .noComparisonWritten
		case .noAPIKey, .onDeviceModelUnavailable, .privateCloudComputeUnavailable:
			return .unavailable(failure)
		default:
			return .failed(failure)
		}
	}
}

// MARK: - Starting

private extension StorySummaryController {

	func press(_ trigger: SummaryTrigger, target: SummaryTarget, article: Article?) {
		guard isEnabled else {
			return
		}
		guard let hasStored = knownHasStoredSummary(for: target) else {
			// Find out what is stored first.
			Task {
				await self.loadStoredSummary(for: target)
				self.press(trigger, target: target, article: article)
			}
			return
		}

		let action = SummaryPressRule.action(trigger: trigger, hasStoredSummary: hasStored, isRunning: jobs[target] != nil, startsImmediately: StorySummarySettings.startsImmediately, needsConfirmation: StorySummarySettings.needsFullTextConfirmation)
		switch action {
		case .start:
			guard let plan = makePlan(for: target, article: article) else {
				return
			}
			requestSummary(for: target, plan: plan, isOnDeviceByRequest: false)
		case .showIdle, .askForConfirmation:
			failures[target] = nil
			stopNotes[target] = nil
			postSummaryDidChange()
		case .showStored, .showRunning:
			break
		}
	}

	/// The only place a summary request starts.
	///
	/// Text is sent off the device only in two cases below: Claude, when the
	/// choice is Claude right now, a key is stored and the one-time
	/// confirmation is not owed; and Private Cloud Compute, which is a stub
	/// that sends nothing. With Local, the summary is made on the device or,
	/// when the on-device model cannot be used, not at all: nothing falls
	/// back to a network provider. `isOnDeviceByRequest` is the labelled
	/// "Summarize on This Device" button, which only ever moves a Private
	/// Cloud Compute request onto the device.
	func requestSummary(for target: SummaryTarget, plan: SummaryPlan, isOnDeviceByRequest: Bool) {
		guard jobs[target] == nil else {
			return
		}
		let choice = StorySummarySettings.choice
		let provider: JobProvider
		if isOnDeviceByRequest {
			guard choice == .privateCloudCompute, StorySummarySettings.onDeviceAvailability.isAvailable else {
				return
			}
			provider = .onDevice
		} else {
			switch choice {
			case .disabled:
				return
			case .local:
				if let reason = StorySummarySettings.onDeviceAvailability.unavailableReason {
					fail(target, error: .onDeviceModelUnavailable(reason), provider: .onDevice, modelName: nil)
					return
				}
				provider = .onDevice
			case .privateCloudCompute:
				if let reason = StorySummarySettings.privateCloudComputeAvailability.unavailableReason {
					fail(target, error: .privateCloudComputeUnavailable(reason), provider: .privateCloudCompute, modelName: nil)
					return
				}
				provider = .privateCloudCompute
			case .claude:
				let model = StorySummarySettings.model(for: target.scope)
				guard let apiKey = StorySummaryAPIKey.current else {
					fail(target, error: .noAPIKey, provider: .claude, modelName: model.displayName)
					return
				}
				// Upgraded Claude users agree to full page text first (design 5.1b).
				guard !StorySummarySettings.needsFullTextConfirmation else {
					return
				}
				provider = .claude(model: model, apiKey: apiKey)
			}
		}

		let pageLoading = SummarySourceReader.shared.pageLoading
		let rows = plan.articles.map { summaryArticle in
			var sourceRow = self.row(for: summaryArticle, plan: plan, state: .waiting)
			sourceRow.isFromFeedTextOnly = pageLoading == .feedTextOnly
			return sourceRow
		}
		jobs[target] = Job(id: UUID(), provider: provider, isOnDeviceByRequest: isOnDeviceByRequest, loadsPages: pageLoading.loadsPages, rows: rows)
		guard let jobID = jobs[target]?.id else {
			return
		}
		failures[target] = nil
		stopNotes[target] = nil
		newlyWritten.remove(target)
		let task = Task {
			await self.perform(jobID: jobID, plan: plan, provider: provider, pageLoading: pageLoading)
		}
		jobs[target]?.task = task
		postSummaryDidChange()
	}

	func perform(jobID: UUID, plan: SummaryPlan, provider: JobProvider, pageLoading: SummaryPageLoading) async {
		let target = plan.target
		do {
			let readings = try await readSources(of: plan, jobID: jobID, pageLoading: pageLoading)
			if let error = Self.readingError(for: readings, scope: target.scope, pageLoading: pageLoading) {
				throw error
			}
			let summaryInput = Self.input(for: plan, readings: readings)
			markWriting(jobID: jobID, target: target, isCloud: provider.provider != .onDevice)
			let result = try await generate(summaryInput, provider: provider, jobID: jobID, target: target)
			guard isCurrent(jobID, target) else {
				return
			}
			let recordDetails = Self.details(for: plan, readings: readings, result: result, pageLoading: pageLoading)
			await store(result, details: recordDetails, plan: plan, provider: provider)
			finish(jobID: jobID, target: target, failure: nil)
		} catch is CancellationError {
			// Stop, or a change of settings, ended it; that already cleared the job.
			return
		} catch let error as StorySummaryError {
			// The error's case only: never the key or a request or response body.
			Self.logger.info("StorySummaryController: a summary request failed: \(String(describing: error), privacy: .public)")
			finish(jobID: jobID, target: target, failure: makeFailure(error, scope: target.scope, provider: provider))
		} catch {
			Self.logger.info("StorySummaryController: a summary request failed with an unexpected error")
			let fallbackError: StorySummaryError = provider.provider == .onDevice ? .onDeviceFailure : .network
			finish(jobID: jobID, target: target, failure: makeFailure(fallbackError, scope: target.scope, provider: provider))
		}
	}

	/// Reads each source's page, or its feed text.
	func readSources(of plan: SummaryPlan, jobID: UUID, pageLoading: SummaryPageLoading) async throws -> [SummarySourceReading] {
		let requests = await sourceRequests(for: plan)
		try Task.checkCancellation()
		let target = plan.target
		return try await SummarySourceReader.shared.read(requests, pageLoading: pageLoading) { key, progressState in
			self.updateRow(key, to: progressState, jobID: jobID, target: target)
		}
	}

	/// What to read for each of the plan's sources, in credited order: its
	/// page link and its feed text. Reads only the local database.
	func sourceRequests(for plan: SummaryPlan) async -> [SummarySourceRequest] {
		let reader = SummarySourceReader.shared
		let keys = plan.articles.compactMap(\.articleKey)
		var articlesByKey = [ArticleKey: Article]()
		if let article = plan.article {
			articlesByKey[Self.articleKey(for: article)] = article
		} else {
			articlesByKey = await reader.articles(for: keys)
		}

		let found = keys.compactMap { articlesByKey[$0] }
		let foundRequests = await reader.requests(for: found)
		var requestsByKey = [ArticleKey: SummarySourceRequest]()
		for request in foundRequests {
			requestsByKey[request.id] = request
		}
		// A member whose article is gone keeps only its stored excerpt.
		var requests = [SummarySourceRequest]()
		for summaryArticle in plan.articles {
			guard let key = summaryArticle.articleKey else {
				continue
			}
			requests.append(requestsByKey[key] ?? SummarySourceRequest(id: key, pageLink: nil, feedText: summaryArticle.leadText))
		}
		return requests
	}

	/// Writes the summary with the job's provider.
	func generate(_ input: SummaryInput, provider: JobProvider, jobID: UUID, target: SummaryTarget) async throws -> SummaryGenerationResult {
		let handler: SummaryEventHandler = { [weak self] event in
			self?.handle(event, jobID: jobID, target: target)
		}
		let readingLimits = StorySummarySettings.readingLimits
		switch provider {
		case .onDevice:
			// On this device. No network client is involved.
			return try await onDeviceSummarizer.summarizeOnDevice(input, onEvent: handler)
		case .privateCloudCompute:
			let limits = SummaryLimits.privateCloudCompute(readingLimits, contextSize: PrivateCloudComputeSupport.documentedContextSize, sourceCount: input.sources.count)
			return try await privateCloudSummarizer.summarizeWithPrivateCloudCompute(input, limits: limits, onEvent: handler)
		case .claude(let model, let apiKey):
			// The one call that sends anything to Anthropic.
			return try await claudeSummarizer.summarize(input, model: model, apiKey: apiKey, limits: SummaryLimits.claude(readingLimits), onEvent: handler)
		}
	}

	func store(_ result: SummaryGenerationResult, details: SummaryRecordDetails, plan: SummaryPlan, provider: JobProvider) async {
		let database = StoryCoordinator.shared.storiesDatabase
		let date = Date()
		switch plan.target {
		case .story(let storyID):
			let record = StorySummaryRecord(storyID: storyID, articleKeys: plan.storyArticleKeys, providerIdentifier: provider.provider.rawValue, modelIdentifier: provider.modelIdentifier, summary: result.taggedText, dateCreated: date, formatVersion: StorySummaryRecord.currentFormatVersion, details: details)
			storedStorySummaries[storyID] = .record(record)
			if let database {
				await database.saveSummary(record)
			}
		case .article(let articleKey):
			let record = ArticleSummaryRecord(articleKey: articleKey, providerIdentifier: provider.provider.rawValue, modelIdentifier: provider.modelIdentifier, summary: result.taggedText, dateCreated: date, formatVersion: StorySummaryRecord.currentFormatVersion, details: details)
			storedArticleSummaries[articleKey] = .record(record)
			if let database {
				await database.saveArticleSummary(record)
			}
		}
	}

	func finish(jobID: UUID, target: SummaryTarget, failure: SummaryFailure?) {
		// A request that was stopped, or replaced by a newer one, changes nothing.
		guard isCurrent(jobID, target) else {
			return
		}
		jobs[target] = nil
		failures[target] = failure
		if failure == nil {
			newlyWritten.insert(target)
		}
		postSummaryDidChange()
	}

	func fail(_ target: SummaryTarget, error: StorySummaryError, provider: SummaryProvider, modelName: String?) {
		failures[target] = SummaryFailure(scope: target.scope, error: error, provider: provider, modelName: modelName, isLocalAvailable: StorySummarySettings.onDeviceAvailability.isAvailable)
		postSummaryDidChange()
	}

	func makeFailure(_ error: StorySummaryError, scope: SummaryScope, provider: JobProvider) -> SummaryFailure {
		var modelName: String?
		if case .claude(let model, _) = provider {
			modelName = model.displayName
		}
		return SummaryFailure(scope: scope, error: error, provider: provider.provider, modelName: modelName, isLocalAvailable: StorySummarySettings.onDeviceAvailability.isAvailable)
	}

	func isCurrent(_ jobID: UUID, _ target: SummaryTarget) -> Bool {
		jobs[target]?.id == jobID
	}

	static func mayContinue(_ job: Job, choice: SummaryProviderChoice) -> Bool {
		// Use Reader View Text was turned off while pages were loading.
		if job.loadsPages && !job.isWriting && !StorySummarySettings.usesReaderViewText {
			return false
		}
		if job.isOnDeviceByRequest {
			return choice == .privateCloudCompute
		}
		guard job.provider.provider == choice.provider else {
			return false
		}
		if case .claude = job.provider {
			return StorySummaryAPIKey.exists
		}
		return true
	}
}

// MARK: - Progress

private extension StorySummaryController {

	func updateRow(_ key: ArticleKey, to progressState: SummarySourceProgressState, jobID: UUID, target: SummaryTarget) {
		guard var job = jobs[target], job.id == jobID, let index = job.rows.firstIndex(where: { $0.id == key }) else {
			return
		}
		switch progressState {
		case .waiting:
			job.rows[index].state = .waiting
		case .reading:
			job.rows[index].state = .reading
		case .finished(let status):
			job.rows[index].state = SummarySourceRowState(status)
		}
		jobs[target] = job
		postSummaryDidChange()
	}

	func markWriting(jobID: UUID, target: SummaryTarget, isCloud: Bool) {
		// For the cloud providers, writing starts when the text is sent. On
		// the device, the first words decide it (see `handle(_:jobID:target:)`).
		guard isCloud, var job = jobs[target], job.id == jobID else {
			return
		}
		job.isWriting = true
		jobs[target] = job
		postSummaryDidChange()
	}

	func handle(_ event: SummaryGenerationEvent, jobID: UUID, target: SummaryTarget) {
		guard var job = jobs[target], job.id == jobID else {
			return
		}
		switch event {
		case .condensing(let completed, let total):
			job.condensingProgress = SummaryStageProgress(completed: completed, total: total)
		case .writing(let textSoFar):
			job.isWriting = true
			job.parser.update(withTextSoFar: textSoFar)
		}
		jobs[target] = job
		postSummaryDidChange()
	}

	/// Coalesces bursts of changes into one notification.
	func postSummaryDidChange() {
		guard !isChangeNotificationPending else {
			return
		}
		isChangeNotificationPending = true
		Task {
			self.isChangeNotificationPending = false
			NotificationCenter.default.post(name: .StorySummaryDidChange, object: self)
		}
	}
}

// MARK: - Plans and inputs

private extension StorySummaryController {

	func target(for scope: SummaryScope, article: Article) -> SummaryTarget? {
		switch scope {
		case .article:
			return .article(Self.articleKey(for: article))
		case .story:
			guard let story = summarizableStory(for: article) else {
				return nil
			}
			return .story(story.id)
		}
	}

	/// What a request for `target` reads. Nil when it cannot be made: an
	/// article scope without the article, or a story that is gone.
	func makePlan(for target: SummaryTarget, article: Article?) -> SummaryPlan? {
		let currentArticleKey = article.map { Self.articleKey(for: $0) }
		switch target {
		case .article(let articleKey):
			guard let article else {
				return nil
			}
			let articleSourceID = Self.sourceID(for: article)
			let leanLabel = StoryCoordinator.shared.leanLabel(forSourceID: articleSourceID)
			let summaryArticle = SummaryArticle(articleKey: articleKey, sourceName: article.feed?.nameForDisplay ?? "", leanLabel: leanLabel, headline: article.title ?? "", leadText: article.summary ?? "", date: article.logicalDatePublished)
			return SummaryPlan(target: target, articles: [summaryArticle], sourceIDs: [articleKey: articleSourceID], currentArticleKey: currentArticleKey, article: article, storyArticleKeys: [], storySourceCount: 0, gap: nil)
		case .story(let storyID):
			guard let story = StoryCoordinator.shared.story(withID: storyID) else {
				return nil
			}
			let sourceLimit = Self.maximumSources(for: StorySummarySettings.choice)
			let gap = Self.gapContext(for: story)
			let articles = summaryArticles(for: story, limit: sourceLimit, gapSides: gap?.gapSides ?? [])
			var sourceIDs = [ArticleKey: String]()
			for member in story.members {
				sourceIDs[member.id] = member.feedID
			}
			return SummaryPlan(target: target, articles: articles, sourceIDs: sourceIDs, currentArticleKey: currentArticleKey, article: nil, storyArticleKeys: Set(story.members.map(\.id)), storySourceCount: story.sourceCount, gap: gap)
		}
	}

	/// One article per source, with the source's name and lean label, at
	/// most `limit`, keeping every side, and every source on the gap sides.
	func summaryArticles(for story: Story, limit: Int, gapSides: [LeanSide]) -> [SummaryArticle] {
		let coordinator = StoryCoordinator.shared
		var sourceNames = [String: String]()
		var leanLabels = [String: LeanLabel]()
		for member in story.members where sourceNames[member.feedID] == nil {
			sourceNames[member.feedID] = Self.sourceName(forSourceID: member.feedID, accountID: member.accountID) ?? ""
			if let leanLabel = coordinator.leanLabel(forSourceID: member.feedID) {
				leanLabels[member.feedID] = leanLabel
			}
		}
		return SummaryArticle.articles(for: story, sourceNames: sourceNames, leanLabels: leanLabels, limit: limit, gapSides: gapSides)
	}

	/// The gap a story summary request carries: the story's listed gap while
	/// Coverage Gaps is unlocked, with each side's counts; nil otherwise.
	static func gapContext(for story: Story) -> SummaryGapContext? {
		let coordinator = StoryCoordinator.shared
		guard let gap = coordinator.coverageGap(for: story) else {
			return nil
		}
		let sides = coordinator.assessment(for: story).sides
		let counts = sides.map { sideCoverage in
			SummaryGapContext.SideCount(side: sideCoverage.side, coveringSourceCount: sideCoverage.coveringSourceCount, activeSourceCount: sideCoverage.activeSourceCount)
		}
		return SummaryGapContext(primarySide: gap.side, secondarySide: gap.secondarySide, sideCounts: counts)
	}

	/// How many sources a story summary reads with `choice`: the Reading
	/// Limit for the cloud providers, six on the device.
	static func maximumSources(for choice: SummaryProviderChoice) -> Int {
		choice.usesReadingLimits ? StorySummarySettings.readingLimits.sourcesPerStory : SummaryLimits.onDevice.maximumSources
	}

	static func readingError(for readings: [SummarySourceReading], scope: SummaryScope, pageLoading: SummaryPageLoading) -> StorySummaryError? {
		switch scope {
		case .article:
			guard let reading = readings.first else {
				return pageLoading == .feedTextOnly ? .noFeedText : .pageUnreadable
			}
			return SummarySourceGatherer.articleError(for: reading, pageLoading: pageLoading)
		case .story:
			return SummarySourceGatherer.storyError(for: readings)
		}
	}

	static func input(for plan: SummaryPlan, readings: [SummarySourceReading]) -> SummaryInput {
		var readingsByKey = [ArticleKey: SummarySourceReading]()
		for reading in readings {
			readingsByKey[reading.id] = reading
		}
		let articles = plan.articles.map { summaryArticle -> SummaryArticle in
			guard let key = summaryArticle.articleKey, let reading = readingsByKey[key] else {
				return summaryArticle
			}
			return summaryArticle.withBody(reading.text, readStatus: reading.status)
		}
		return SummaryInput(scope: plan.target.scope, sources: articles, gap: plan.gap)
	}

	static func details(for plan: SummaryPlan, readings: [SummarySourceReading], result: SummaryGenerationResult, pageLoading: SummaryPageLoading) -> SummaryRecordDetails {
		// Sources left out on the device to fit are not credited, so the
		// partial notice says "Written from 6 of 11 sources." (design 9.4).
		let omitted = Set(result.omittedArticleKeys)
		let sources = readings.filter { !omitted.contains($0.id) }.map { reading in
			SummarySourceStatusRecord(articleKey: reading.id, status: reading.status.rawValue, sourceID: plan.sourceIDs[reading.id], textLength: reading.text.count)
		}
		return SummaryRecordDetails(sources: sources, storySourceCount: plan.storySourceCount, wasShortened: result.wasShortened, usedLowDataMode: pageLoading == .lowDataMode, usedFeedTextOnly: pageLoading == .feedTextOnly)
	}

	func row(for summaryArticle: SummaryArticle, plan: SummaryPlan, state rowState: SummarySourceRowState) -> SummarySourceRow {
		let key = summaryArticle.articleKey ?? ArticleKey(accountID: "", articleID: "")
		let leanPosition = summaryArticle.leanLabel.flatMap { Self.position(for: $0) }
		return SummarySourceRow(id: key, sourceName: summaryArticle.sourceName, leanPosition: leanPosition, isCurrentArticle: key == plan.currentArticleKey, state: rowState)
	}
}

// MARK: - Showing

private extension StorySummaryController {

	func state(for target: SummaryTarget, article: Article, story: Story?) -> SummaryScopeState {
		let scope = target.scope
		if let job = jobs[target] {
			if job.isWriting {
				return .writing(SummaryWritingState(scope: scope, writer: job.provider.writer, output: job.parser.output, sources: job.rows))
			}
			return .reading(SummaryReadingState(scope: scope, sources: job.rows, condensingProgress: job.condensingProgress))
		}
		if let failure = failures[target] {
			return .failed(failure)
		}

		let currentArticleKey = Self.articleKey(for: article)
		switch target {
		case .article(let articleKey):
			switch storedArticleSummaries[articleKey] {
			case nil:
				lookUpStoredSummary(for: target)
				return .checking
			case .some(.record(let record)):
				var display = articleDisplay(for: record, article: article, isNew: newlyWritten.contains(target))
				display.incompleteDataWarning = visibleWarning(display.incompleteDataWarning, for: target)
				return .done(display)
			case .some(.absent):
				break
			}
		case .story(let storyID):
			switch storedStorySummaries[storyID] {
			case nil:
				lookUpStoredSummary(for: target)
				return .checking
			case .some(.record(let record)):
				var display = storyDisplay(for: record, story: story, currentArticleKey: currentArticleKey, isNew: newlyWritten.contains(target))
				display.incompleteDataWarning = visibleWarning(display.incompleteDataWarning, for: target)
				return .done(display)
			case .some(.absent):
				break
			}
		}

		if let unavailable = unavailableFailure(for: scope) {
			return .failed(unavailable)
		}
		var idle = idleState(for: scope, story: story, stopNote: stopNotes[target])
		idle.incompleteDataWarning = visibleWarning(feedTextWarning(for: target, article: article, story: story), for: target)
		return .idle(idle)
	}

	/// The warning as shown: nil when Warn About Limited Source Text is off
	/// or the user hid it for this target.
	func visibleWarning(_ warning: SummaryIncompleteDataWarning?, for target: SummaryTarget) -> SummaryIncompleteDataWarning? {
		guard warning != nil else {
			return nil
		}
		return SummaryIncompleteDataWarning.visible(warning, warnsAboutLimitedSourceText: StorySummarySettings.warnsAboutLimitedSourceText, isHidden: StorySummarySettings.isLimitedSourceTextWarningHidden(for: target))
	}

	/// The error layout that replaces the idle state's button when the choice
	/// cannot be used (design 5.1): Claude without a key, Local or Private
	/// Cloud Compute unavailable. Nothing is sent.
	func unavailableFailure(for scope: SummaryScope) -> SummaryFailure? {
		let isLocalAvailable = StorySummarySettings.onDeviceAvailability.isAvailable
		switch StorySummarySettings.choice {
		case .claude:
			guard !StorySummaryAPIKey.exists else {
				return nil
			}
			return SummaryFailure(scope: scope, error: .noAPIKey, provider: .claude, modelName: StorySummarySettings.model(for: scope).displayName, isLocalAvailable: isLocalAvailable)
		case .local:
			guard let reason = StorySummarySettings.onDeviceAvailability.unavailableReason else {
				return nil
			}
			return SummaryFailure(scope: scope, error: .onDeviceModelUnavailable(reason), provider: .onDevice, modelName: nil, isLocalAvailable: false)
		case .privateCloudCompute:
			guard let reason = StorySummarySettings.privateCloudComputeAvailability.unavailableReason else {
				return nil
			}
			return SummaryFailure(scope: scope, error: .privateCloudComputeUnavailable(reason), provider: .privateCloudCompute, modelName: nil, isLocalAvailable: isLocalAvailable)
		case .disabled:
			return nil
		}
	}

	func idleState(for scope: SummaryScope, story: Story?, stopNote: SummaryStopNote?) -> SummaryIdleState {
		let choice = StorySummarySettings.choice
		let sourceCount = scope == .story ? (story?.sourceCount ?? 0) : 1
		let readSourceCount = min(sourceCount, Self.maximumSources(for: choice))
		let modelName = choice == .claude ? StorySummarySettings.model(for: scope).displayName : nil
		let isCloseToLimit = choice == .privateCloudCompute && PrivateCloudComputeSupport.isApproachingDailyLimit
		return SummaryIdleState(scope: scope, choice: choice, sourceCount: sourceCount, readSourceCount: readSourceCount, modelName: modelName, stopNote: stopNote, isConfirmation: StorySummarySettings.needsFullTextConfirmation, isCloseToDailyLimit: isCloseToLimit, canOfferReaderViewText: canOfferReaderViewText)
	}

	/// "Limited source text." before anything is written: nil while Use
	/// Reader View Text is on or Warn About Limited Source Text is off. Worked out once per target, from the feed
	/// text already stored, with no network, and again when the story's
	/// members change; until then the last answer, or nil.
	func feedTextWarning(for target: SummaryTarget, article: Article, story: Story?) -> SummaryIncompleteDataWarning? {
		guard !StorySummarySettings.usesReaderViewText, StorySummarySettings.warnsAboutLimitedSourceText else {
			return nil
		}
		let memberKeys: Set<ArticleKey> = story.map { Set($0.members.map(\.id)) } ?? [Self.articleKey(for: article)]
		if let check = feedTextChecks[target], check.memberKeys == memberKeys {
			return check.warning
		}
		checkFeedText(for: target, article: article, memberKeys: memberKeys)
		return feedTextChecks[target]?.warning
	}

	func checkFeedText(for target: SummaryTarget, article: Article, memberKeys: Set<ArticleKey>) {
		guard !feedTextChecksInFlight.contains(target) else {
			return
		}
		feedTextChecksInFlight.insert(target)
		Task {
			var warning: SummaryIncompleteDataWarning?
			if let plan = self.makePlan(for: target, article: article) {
				let requests = await self.sourceRequests(for: plan)
				warning = SummaryIncompleteDataWarning(feedTexts: requests.map(\.feedText), isArticleScope: target.scope == .article)
			}
			self.feedTextChecks[target] = FeedTextCheck(memberKeys: memberKeys, warning: warning)
			self.feedTextChecksInFlight.remove(target)
			self.postSummaryDidChange()
		}
	}

	func articleDisplay(for record: ArticleSummaryRecord, article: Article, isNew: Bool) -> SummaryDisplay {
		let details = record.details
		let status = details.sources.first.flatMap { SummarySourceReadStatus(rawValue: $0.status) } ?? .read
		let articleKey = record.articleKey
		let rowSourceID: String = details.sources.first?.sourceID ?? Self.sourceID(for: article)
		var articleRow = SummarySourceRow(id: articleKey, sourceName: article.feed?.nameForDisplay ?? "", leanPosition: Self.position(forSourceID: rowSourceID), isCurrentArticle: true, state: SummarySourceRowState(status))
		articleRow.isFromFeedTextOnly = details.usedFeedTextOnly

		var notices = [SummaryNotice]()
		if SummaryFreshness.articleWasUpdated(articleDateModified: article.dateModified, since: record.dateCreated) {
			notices.append(.articleUpdated)
		}
		let notFullyReadCount = status == .excerptOnly ? 1 : 0
		notices.append(contentsOf: SummaryNotice.readNotices(usedFeedTextOnly: details.usedFeedTextOnly, usedLowDataMode: details.usedLowDataMode, isArticleScope: true, notFullyReadCount: notFullyReadCount, totalCount: 1, usesReaderViewText: StorySummarySettings.usesReaderViewText))
		if details.wasShortened {
			notices.append(.coversFirstPart)
		}

		let writer = SummaryWriter(providerIdentifier: record.providerIdentifier, modelIdentifier: record.modelIdentifier)
		let output = SummaryOutputParser.parse(record.summary)
		let readCount = status == .read ? 1 : 0
		let excerptCount = status == .excerptOnly ? 1 : 0
		var display = SummaryDisplay(scope: .article, output: output, earlierVersionParagraphs: [], writer: writer, dateCreated: record.dateCreated, sources: [articleRow], notices: notices, readCount: readCount, excerptCount: excerptCount, readSideCount: 0, isNew: isNew)
		addReaderViewTextState(to: &display, details: details)
		return display
	}

	func storyDisplay(for record: StorySummaryRecord, story: Story?, currentArticleKey: ArticleKey, isNew: Bool) -> SummaryDisplay {
		let writer = SummaryWriter(providerIdentifier: record.providerIdentifier, modelIdentifier: record.modelIdentifier)
		var notices = [SummaryNotice]()
		if let story {
			switch SummaryFreshness.storyStaleness(story, since: record.articleKeys) {
			case .sourcesJoined(let count):
				notices.append(.sourcesJoined(count: count))
			case .storyChanged:
				notices.append(.storyChanged)
			case .current:
				break
			}
		}

		guard !record.isLegacyFormat else {
			notices.append(.earlierVersion)
			let earlierParagraphs = Self.paragraphs(of: record.summary)
			return SummaryDisplay(scope: .story, output: .empty, earlierVersionParagraphs: earlierParagraphs, writer: writer, dateCreated: record.dateCreated, sources: [], notices: notices, readCount: 0, excerptCount: 0, readSideCount: 0, isNew: isNew)
		}

		let details = record.details
		let rows = details.sources.map { sourceRow(for: $0, currentArticleKey: currentArticleKey, isFromFeedTextOnly: details.usedFeedTextOnly) }
		notices.append(contentsOf: Self.partialNotices(for: details, rows: rows))
		let readCount = rows.count(where: { $0.state == .read })
		let excerptCount = rows.count(where: { $0.state == .excerptOnly })
		let readSides = Set(rows.filter { $0.state != .notRead }.compactMap(\.side))
		let output = SummaryOutputParser.parse(record.summary)
		var display = SummaryDisplay(scope: .story, output: output, earlierVersionParagraphs: [], writer: writer, dateCreated: record.dateCreated, sources: rows, notices: notices, readCount: readCount, excerptCount: excerptCount, readSideCount: readSides.count, isNew: isNew)
		addReaderViewTextState(to: &display, details: details)
		return display
	}

	/// The warning, or the offer to write it again, for a summary written
	/// only from feed text. Its notices are already reconciled (see
	/// `SummaryNotice.readNotices`).
	func addReaderViewTextState(to display: inout SummaryDisplay, details: SummaryRecordDetails) {
		let usesReaderViewText = StorySummarySettings.usesReaderViewText
		display.canOfferReaderViewText = !usesReaderViewText
		display.canRewriteWithReaderViewText = usesReaderViewText && details.usedFeedTextOnly
		guard !usesReaderViewText, details.usedFeedTextOnly else {
			return
		}
		let textLengths = details.sources.map { $0.textLength ?? 0 }
		display.incompleteDataWarning = SummaryIncompleteDataWarning(textLengths: textLengths, isArticleScope: display.scope == .article)
	}

	static func partialNotices(for details: SummaryRecordDetails, rows: [SummarySourceRow]) -> [SummaryNotice] {
		var notices = [SummaryNotice]()
		let notFullyReadCount = rows.count(where: { $0.state != .read })
		notices.append(contentsOf: SummaryNotice.readNotices(usedFeedTextOnly: details.usedFeedTextOnly, usedLowDataMode: details.usedLowDataMode, isArticleScope: false, notFullyReadCount: notFullyReadCount, totalCount: rows.count, usesReaderViewText: StorySummarySettings.usesReaderViewText))
		if details.wasShortened {
			notices.append(.coversFirstPart)
		}
		if details.storySourceCount > rows.count {
			notices.append(.coversSomeSources(covered: rows.count, total: details.storySourceCount))
		}
		return notices
	}

	func sourceRow(for source: SummarySourceStatusRecord, currentArticleKey: ArticleKey, isFromFeedTextOnly: Bool) -> SummarySourceRow {
		let status = SummarySourceReadStatus(rawValue: source.status) ?? .notRead
		let articleKey = source.articleKey
		let sourceID = source.sourceID ?? ""
		let name = Self.sourceName(forSourceID: sourceID, accountID: articleKey.accountID) ?? URL(string: sourceID)?.host() ?? sourceID
		var row = SummarySourceRow(id: articleKey, sourceName: name, leanPosition: Self.position(forSourceID: sourceID), isCurrentArticle: articleKey == currentArticleKey, state: SummarySourceRowState(status))
		row.isFromFeedTextOnly = isFromFeedTextOnly
		return row
	}
}

// MARK: - Stored summaries

private extension StorySummaryController {

	func hasStoredSummary(for target: SummaryTarget) -> Bool {
		knownHasStoredSummary(for: target) ?? false
	}

	/// Whether a summary is stored for `target`; nil until the database has
	/// been read, which this starts.
	func knownHasStoredSummary(for target: SummaryTarget) -> Bool? {
		switch target {
		case .article(let articleKey):
			guard let stored = storedArticleSummaries[articleKey] else {
				lookUpStoredSummary(for: target)
				return StoryCoordinator.shared.storiesDatabase == nil ? false : nil
			}
			if case .record = stored {
				return true
			}
			return false
		case .story(let storyID):
			guard let stored = storedStorySummaries[storyID] else {
				lookUpStoredSummary(for: target)
				return StoryCoordinator.shared.storiesDatabase == nil ? false : nil
			}
			if case .record = stored {
				return true
			}
			return false
		}
	}

	func lookUpStoredSummary(for target: SummaryTarget) {
		guard !lookupsInFlight.contains(target), StoryCoordinator.shared.storiesDatabase != nil else {
			return
		}
		lookupsInFlight.insert(target)
		Task {
			await self.loadStoredSummary(for: target)
			self.postSummaryDidChange()
		}
	}

	/// Reads what the database holds for `target`. A summary made while it
	/// was being read is newer, and is kept.
	func loadStoredSummary(for target: SummaryTarget) async {
		guard let database = StoryCoordinator.shared.storiesDatabase else {
			return
		}
		lookupsInFlight.insert(target)
		switch target {
		case .article(let articleKey):
			let record = await database.fetchArticleSummary(for: articleKey)
			if storedArticleSummaries[articleKey] == nil {
				storedArticleSummaries[articleKey] = record.map { Stored<ArticleSummaryRecord>.record($0) } ?? Stored<ArticleSummaryRecord>.absent
			}
		case .story(let storyID):
			let record = await database.fetchSummary(forStoryID: storyID)
			if storedStorySummaries[storyID] == nil {
				storedStorySummaries[storyID] = record.map { Stored<StorySummaryRecord>.record($0) } ?? Stored<StorySummaryRecord>.absent
			}
		}
		lookupsInFlight.remove(target)
	}
}

// MARK: - Helpers

private extension StorySummaryController {

	static func articleKey(for article: Article) -> ArticleKey {
		ArticleKey(accountID: article.accountID, articleID: article.articleID)
	}

	/// The source ID StoryKit uses for the article's feed: its URL.
	static func sourceID(for article: Article) -> String {
		guard let feed = article.feed else {
			return article.feedID
		}
		return StoryCoordinator.sourceID(for: feed)
	}

	/// The feed's name, or nil when the feed cannot be found.
	static func sourceName(forSourceID sourceID: String, accountID: String) -> String? {
		if let feed = AccountManager.shared.existingAccount(accountID: accountID)?.existingFeed(withURL: sourceID) {
			return feed.nameForDisplay
		}
		for account in AccountManager.shared.activeAccounts {
			if let feed = account.existingFeed(withURL: sourceID) {
				return feed.nameForDisplay
			}
		}
		return nil
	}

	/// The position of a source's current lean label on the built-in axis.
	static func position(forSourceID sourceID: String) -> LeanScalePosition? {
		StoryCoordinator.shared.leanLabel(forSourceID: sourceID).flatMap(position(for:))
	}

	static func position(for leanLabel: LeanLabel) -> LeanScalePosition? {
		guard leanLabel.axisID == LeanScalePosition.axisID else {
			return nil
		}
		return LeanScalePosition(positionID: leanLabel.positionID)
	}

	static func paragraphs(of summary: String) -> [String] {
		summary.components(separatedBy: .newlines)
			.map { $0.trimmingCharacters(in: .whitespaces) }
			.filter { !$0.isEmpty }
	}
}
