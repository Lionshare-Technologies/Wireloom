//
//  StoriesPreferencesViewController.swift
//  Wireloom
//
//  The Stories pane in Preferences: how long a story stays open to new
//  articles, which new stories light the sidebar's dot, how readily
//  coverage gaps are flagged, a button that opens
//  the list of every feed's lean label, which story lists the sidebar
//  shows, and, under a line, the AI summary settings (design 10.5): how
//  summaries are written, Use Reader View Text and Warn About Limited Source
//  Text, whether the Summarize button starts at once, for Claude the API key
//  and the two models, and for the cloud providers the Reading Limits. The
//  pane is built in code. Rows that do not apply to the
//  selected choice are hidden, so the pane changes height with the choice.
//

import AppKit
import SwiftUI
import RSCore
import StoryKit
import StorySummarizer

final class StoriesPreferencesViewController: NSViewController {

	private let windowPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let dotScopePopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let sensitivityPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let sensitivityExplanationLabel = StoriesPreferencesViewController.explanationLabel("", width: StoriesPreferencesViewController.explanationWidth)
	private let includesClosedGapsCheckbox = NSButton(checkboxWithTitle: CoverageGapStrings.includeClosedGapsTitle, target: nil, action: nil)
	private var feedLeanLabelsSheetController: NSViewController?
	private let showStoriesCheckbox = NSButton(checkboxWithTitle: NSLocalizedString("Show Stories", comment: "Setting that shows the Stories smart feed in the sidebar"), target: nil, action: nil)
	private let showCoverageGapsCheckbox = NSButton(checkboxWithTitle: NSLocalizedString("Show Coverage Gaps", comment: "Setting that shows the Coverage Gaps smart feed in the sidebar"), target: nil, action: nil)

	// AI summaries. Which rows show comes from the model.
	private let summaryModel = StorySummaryChoiceModel()
	private let summariesPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let summariesExplanationLabel = StoriesPreferencesViewController.explanationLabel("", width: StoriesPreferencesViewController.summaryExplanationWidth)
	private let readerViewTextCheckbox = NSButton(checkboxWithTitle: StorySummaryStrings.readerViewTextSettingLabel, target: nil, action: nil)
	private let limitedTextWarningCheckbox = NSButton(checkboxWithTitle: StorySummaryStrings.limitedSourceTextWarningSettingLabel, target: nil, action: nil)
	private let startsImmediatelyCheckbox = NSButton(checkboxWithTitle: StorySummaryStrings.startsImmediatelyLabel, target: nil, action: nil)
	private let apiKeyField = NSSecureTextField(frame: NSRect.zero)
	private let storyModelPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let articleModelPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let sourcesPerStoryField = NSTextField(string: "")
	private let sourcesPerStoryStepper = NSStepper(frame: NSRect.zero)
	private let textPerSourcePopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let articleLengthPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let resetReadingLimitsButton = NSButton(title: StorySummaryStrings.resetToDefaultsTitle, target: nil, action: nil)
	private let readingLimitsFooterLabel = StoriesPreferencesViewController.explanationLabel("", width: StoriesPreferencesViewController.summaryExplanationWidth)
	/// Use Reader View Text and its explanation: hidden when summaries are Disabled.
	private var readerViewTextRows = [NSGridRow]()
	/// Warn About Limited Source Text and its explanation: hidden when
	/// summaries are Disabled and while Use Reader View Text is on.
	private var limitedTextWarningRows = [NSGridRow]()
	/// The checkbox and its explanation: hidden when summaries are Disabled.
	private var startRows = [NSGridRow]()
	/// The API key, the two models and their explanation: shown only with Claude.
	private var claudeRows = [NSGridRow]()
	/// The line and the Reading Limits: shown with Claude and Private Cloud Compute.
	private var readingLimitsRows = [NSGridRow]()

	private static let margin: CGFloat = 20.0
	private static let explanationWidth: CGFloat = 320.0
	private static let summaryExplanationWidth: CGFloat = 360.0
	private static let sourcesPerStoryFieldWidth: CGFloat = 36.0
	private static let settingTopPadding: CGFloat = 12.0
	private static let relatedRowTopPadding: CGFloat = 6.0

	override func loadView() {
		let gridView = NSGridView(numberOfColumns: 2, rows: 0)
		gridView.translatesAutoresizingMaskIntoConstraints = false
		gridView.columnSpacing = 8.0
		gridView.rowSpacing = 6.0
		gridView.rowAlignment = .firstBaseline
		gridView.column(at: 0).xPlacement = .trailing
		gridView.column(at: 1).xPlacement = .leading

		addStoryRows(to: gridView)
		addSeparatorRow(to: gridView)
		addSummaryChoiceRows(to: gridView)
		addClaudeRows(to: gridView)
		addReadingLimitsRows(to: gridView)

		let containerView = NSView()
		containerView.addSubview(gridView)
		NSLayoutConstraint.activate([
			gridView.topAnchor.constraint(equalTo: containerView.topAnchor, constant: Self.margin),
			gridView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -Self.margin),
			gridView.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
			gridView.leadingAnchor.constraint(greaterThanOrEqualTo: containerView.leadingAnchor, constant: Self.margin),
			gridView.trailingAnchor.constraint(lessThanOrEqualTo: containerView.trailingAnchor, constant: -Self.margin)
		])
		view = containerView
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		updateUI()
		view.sizeToFittingSize()
		NotificationCenter.default.addObserver(self, selector: #selector(storySummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)
		// Both can change in the AI Summary and Coverage Gap panels while the pane is open.
		NotificationCenter.default.addObserver(self, selector: #selector(storySummaryDidChange(_:)), name: .StorySummaryReaderViewTextDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(storySummaryDidChange(_:)), name: .StorySummaryLimitedSourceTextWarningDidChange, object: nil)
	}

	override func viewWillAppear() {
		super.viewWillAppear()
		updateUI()
	}

	override func viewDidAppear() {
		super.viewDidAppear()
		// The choice may have changed while the pane was not showing.
		resizeToFitContent()
	}

	// MARK: - Notifications

	/// The summary settings can also change in the introduction.
	@objc func storySummaryDidChange(_ notification: Notification) {
		updateUI()
	}

	// MARK: - Actions

	@objc func clusteringWindowChanged(_ sender: Any?) {
		let windows = StoryClusteringWindow.allCases
		let selectedIndex = windowPopUpButton.indexOfSelectedItem
		guard windows.indices.contains(selectedIndex) else {
			return
		}
		StorySettings.clusteringWindow = windows[selectedIndex]
	}

	@objc func dotScopeChanged(_ sender: Any?) {
		let scopes = StoryDotScope.allCases
		let selectedIndex = dotScopePopUpButton.indexOfSelectedItem
		guard scopes.indices.contains(selectedIndex) else {
			return
		}
		StorySettings.storyDotScope = scopes[selectedIndex]
	}

	@objc func sensitivityChanged(_ sender: Any?) {
		let sensitivities = CoverageGapSensitivity.allCases
		let selectedIndex = sensitivityPopUpButton.indexOfSelectedItem
		guard sensitivities.indices.contains(selectedIndex) else {
			return
		}
		StorySettings.coverageGapSensitivity = sensitivities[selectedIndex]
		updateUI()
	}

	@objc func summaryChoiceChanged(_ sender: Any?) {
		let choices = summaryModel.choices
		let selectedIndex = summariesPopUpButton.indexOfSelectedItem
		guard choices.indices.contains(selectedIndex) else {
			return
		}
		summaryModel.choose(choices[selectedIndex])
		updateUI()
	}

	/// Turning it on shows the disclaimer first, and Cancel leaves it off.
	/// Turning it off is immediate.
	@objc func readerViewTextChanged(_ sender: Any?) {
		guard readerViewTextCheckbox.state == .on else {
			summaryModel.turnOffReaderViewText()
			updateUI()
			return
		}
		// It stays off until the disclaimer is accepted.
		readerViewTextCheckbox.state = .off
		guard let window = view.window else {
			return
		}
		ReaderViewTextDisclaimerAlert.beginSheet(for: window) { [weak self] _ in
			self?.updateUI()
		}
	}

	@objc func limitedTextWarningChanged(_ sender: Any?) {
		summaryModel.setWarnsAboutLimitedSourceText(limitedTextWarningCheckbox.state == .on)
	}

	@objc func startsImmediatelyChanged(_ sender: Any?) {
		summaryModel.setStartsImmediately(startsImmediatelyCheckbox.state == .on)
	}

	@objc func apiKeyChanged(_ sender: Any?) {
		do {
			try StorySummaryAPIKey.set(apiKeyField.stringValue)
		} catch {
			presentError(error)
		}
	}

	/// Each change to the field. A failure is reported when editing ends, by `apiKeyChanged`.
	@objc func apiKeyTextDidChange(_ notification: Notification) {
		try? StorySummaryAPIKey.set(apiKeyField.stringValue)
	}

	@objc func storyModelChanged(_ sender: Any?) {
		guard let model = Self.selectedModel(of: storyModelPopUpButton) else {
			return
		}
		summaryModel.chooseStoryModel(model)
	}

	@objc func articleModelChanged(_ sender: Any?) {
		guard let model = Self.selectedModel(of: articleModelPopUpButton) else {
			return
		}
		summaryModel.chooseArticleModel(model)
	}

	@objc func sourcesPerStoryFieldChanged(_ sender: Any?) {
		summaryModel.setSourcesPerStory(sourcesPerStoryField.integerValue)
		updateReadingLimits()
	}

	@objc func sourcesPerStoryStepperChanged(_ sender: Any?) {
		summaryModel.setSourcesPerStory(sourcesPerStoryStepper.integerValue)
		updateReadingLimits()
	}

	@objc func textPerSourceChanged(_ sender: Any?) {
		let options = SummaryReadingLimits.textPerSourceOptions
		let selectedIndex = textPerSourcePopUpButton.indexOfSelectedItem
		guard options.indices.contains(selectedIndex) else {
			return
		}
		summaryModel.setTextPerSource(options[selectedIndex])
		updateReadingLimits()
	}

	@objc func articleLengthChanged(_ sender: Any?) {
		let options = SummaryReadingLimits.articleLengthOptions
		let selectedIndex = articleLengthPopUpButton.indexOfSelectedItem
		guard options.indices.contains(selectedIndex) else {
			return
		}
		summaryModel.setArticleLength(options[selectedIndex])
		updateReadingLimits()
	}

	/// Reset to Defaults: at once, with no confirmation.
	@objc func resetReadingLimits(_ sender: Any?) {
		summaryModel.resetReadingLimits()
		updateReadingLimits()
	}

	@objc func includesClosedGapsChanged(_ sender: Any?) {
		StorySettings.includesClosedCoverageGaps = includesClosedGapsCheckbox.state == .on
	}

	@objc func showStoriesFeedChanged(_ sender: Any?) {
		StorySettings.showStoriesFeed = showStoriesCheckbox.state == .on
	}

	@objc func showCoverageGapsFeedChanged(_ sender: Any?) {
		StorySettings.showCoverageGapsFeed = showCoverageGapsCheckbox.state == .on
	}

	@objc func showFeedLeanLabels(_ sender: Any?) {
		guard feedLeanLabelsSheetController == nil else {
			return
		}
		let sheetView = FeedLeanLabelsSheetView(done: { [weak self] in
			self?.dismissFeedLeanLabels()
		})
		let hostingController = NSHostingController(rootView: sheetView)
		feedLeanLabelsSheetController = hostingController
		presentAsSheet(hostingController)
	}
}

// MARK: - Building

private extension StoriesPreferencesViewController {

	static func rowLabel(_ text: String) -> NSTextField {
		let textField = NSTextField(labelWithString: text)
		textField.alignment = .right
		return textField
	}

	static func explanationLabel(_ text: String, width: CGFloat) -> NSTextField {
		let textField = NSTextField(wrappingLabelWithString: text)
		textField.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
		textField.textColor = NSColor.secondaryLabelColor
		textField.isSelectable = false
		textField.preferredMaxLayoutWidth = width
		textField.translatesAutoresizingMaskIntoConstraints = false
		textField.widthAnchor.constraint(equalToConstant: width).isActive = true
		return textField
	}

	static func name(for dotScope: StoryDotScope) -> String {
		switch dotScope {
		case .currentFilter:
			return NSLocalizedString("The Current Filter", comment: "Stories preferences: the dot shows new stories that pass the list's filter")
		case .followedTopics:
			return NSLocalizedString("Followed Topics", comment: "Stories preferences: the dot shows new stories in followed topics")
		case .allStories:
			return NSLocalizedString("All Stories", comment: "Stories preferences: the dot shows every new story")
		}
	}

	/// Adds a row with a label, or nothing, in the first column and a control in the second.
	@discardableResult
	func addRow(to gridView: NSGridView, label: NSView?, control: NSView, topPadding: CGFloat = 0.0) -> NSGridRow {
		let row = gridView.addRow(with: [label ?? NSGridCell.emptyContentView, control])
		row.topPadding = topPadding
		return row
	}

	/// The grouping window, the coverage gap sensitivity, the lean labels and the sidebar's story lists.
	func addStoryRows(to gridView: NSGridView) {
		let windowLabel = Self.rowLabel(NSLocalizedString("Group articles published within:", comment: "Stories preferences: label of the story grouping window popup"))
		let windowExplanationLabel = Self.explanationLabel(NSLocalizedString("Articles about the same event become one story when they are published within this time of each other.", comment: "Stories preferences: explains the story grouping window"), width: Self.explanationWidth)
		windowPopUpButton.addItems(withTitles: StoryClusteringWindow.allCases.map { $0.name })
		windowPopUpButton.setAccessibilityLabel(windowLabel.stringValue)
		windowPopUpButton.target = self
		windowPopUpButton.action = #selector(clusteringWindowChanged(_:))
		addRow(to: gridView, label: windowLabel, control: windowPopUpButton)
		addRow(to: gridView, label: nil, control: windowExplanationLabel)

		// Which new stories light the dot of Stories and Coverage Gaps in the sidebar (Technotes/Wireloom12Design.md, sections 1 and 6).
		let dotScopeLabel = Self.rowLabel(NSLocalizedString("Dot shows new stories in:", comment: "Stories preferences: label of the popup that chooses which new stories make the sidebar's dot appear"))
		let dotScopeExplanation = NSLocalizedString("The dot appears when stories have arrived since you were last at the top of the list. Coverage Gaps uses the same choice.", comment: "Stories preferences: explains the dot of Stories and Coverage Gaps in the sidebar")
		let dotScopeExplanationLabel = Self.explanationLabel(dotScopeExplanation, width: Self.explanationWidth)
		dotScopePopUpButton.addItems(withTitles: StoryDotScope.allCases.map { Self.name(for: $0) })
		dotScopePopUpButton.setAccessibilityLabel(dotScopeLabel.stringValue)
		dotScopePopUpButton.setAccessibilityHelp(dotScopeExplanation)
		dotScopePopUpButton.target = self
		dotScopePopUpButton.action = #selector(dotScopeChanged(_:))
		addRow(to: gridView, label: dotScopeLabel, control: dotScopePopUpButton, topPadding: Self.settingTopPadding)
		addRow(to: gridView, label: nil, control: dotScopeExplanationLabel)

		let sensitivityLabel = Self.rowLabel(NSLocalizedString("Coverage gap sensitivity:", comment: "Stories preferences: label of the coverage gap sensitivity popup"))
		sensitivityPopUpButton.addItems(withTitles: CoverageGapSensitivity.allCases.map { $0.name })
		sensitivityPopUpButton.setAccessibilityLabel(sensitivityLabel.stringValue)
		sensitivityPopUpButton.target = self
		sensitivityPopUpButton.action = #selector(sensitivityChanged(_:))
		addRow(to: gridView, label: sensitivityLabel, control: sensitivityPopUpButton, topPadding: Self.settingTopPadding)
		addRow(to: gridView, label: nil, control: sensitivityExplanationLabel)

		// Include Closed Gaps, with the sensitivity (Coverage Gaps design 11).
		let includesClosedGapsExplanationLabel = Self.explanationLabel(CoverageGapStrings.includeClosedGapsExplanation, width: Self.explanationWidth)
		includesClosedGapsCheckbox.target = self
		includesClosedGapsCheckbox.action = #selector(includesClosedGapsChanged(_:))
		addRow(to: gridView, label: nil, control: includesClosedGapsCheckbox, topPadding: Self.settingTopPadding)
		addRow(to: gridView, label: nil, control: includesClosedGapsExplanationLabel)

		let leanLabelsLabel = Self.rowLabel(NSLocalizedString("Lean labels:", comment: "Stories preferences: label of the button that opens the list of feed lean labels"))
		let leanLabelsButton = NSButton(title: NSLocalizedString("Label Feeds…", comment: "Stories preferences: button that opens the list of feed lean labels"), target: self, action: #selector(showFeedLeanLabels(_:)))
		let leanLabelsExplanationLabel = Self.explanationLabel(NSLocalizedString("See every feed’s lean label, confirm the ones Wireloom suggested, and change or clear any of them.", comment: "Stories preferences: explains the Label Feeds button"), width: Self.explanationWidth)
		addRow(to: gridView, label: leanLabelsLabel, control: leanLabelsButton, topPadding: Self.settingTopPadding)
		addRow(to: gridView, label: nil, control: leanLabelsExplanationLabel)

		// Show or hide the two smart feeds in the sidebar.
		let sidebarLabel = Self.rowLabel(NSLocalizedString("Sidebar:", comment: "Stories preferences: label of the checkboxes that show the Stories and Coverage Gaps smart feeds"))
		showStoriesCheckbox.target = self
		showStoriesCheckbox.action = #selector(showStoriesFeedChanged(_:))
		showCoverageGapsCheckbox.target = self
		showCoverageGapsCheckbox.action = #selector(showCoverageGapsFeedChanged(_:))
		addRow(to: gridView, label: sidebarLabel, control: showStoriesCheckbox, topPadding: Self.settingTopPadding)
		addRow(to: gridView, label: nil, control: showCoverageGapsCheckbox)
	}

	/// A horizontal line across both columns.
	@discardableResult
	func addSeparatorRow(to gridView: NSGridView) -> NSGridRow {
		let separator = NSBox()
		separator.boxType = .separator
		let row = gridView.addRow(with: [separator, NSGridCell.emptyContentView])
		row.mergeCells(in: NSRange(location: 0, length: 2))
		row.rowAlignment = .none
		row.cell(at: 0).xPlacement = .fill
		row.cell(at: 0).yPlacement = .center
		row.topPadding = Self.settingTopPadding
		row.bottomPadding = Self.relatedRowTopPadding
		return row
	}

	/// Summaries, the explanation of the selected choice, Use Reader View Text with
	/// Warn About Limited Source Text, and the automatic-start checkbox.
	func addSummaryChoiceRows(to gridView: NSGridView) {
		let summariesLabel = Self.rowLabel(StorySummaryStrings.macSummariesLabel)
		summariesPopUpButton.autoenablesItems = false
		summariesPopUpButton.addItems(withTitles: summaryModel.choices.map { StorySummaryStrings.name(for: $0) })
		summariesPopUpButton.setAccessibilityLabel(summariesLabel.stringValue)
		summariesPopUpButton.target = self
		summariesPopUpButton.action = #selector(summaryChoiceChanged(_:))
		addRow(to: gridView, label: summariesLabel, control: summariesPopUpButton, topPadding: Self.relatedRowTopPadding)
		addRow(to: gridView, label: nil, control: summariesExplanationLabel)

		addReaderViewTextRows(to: gridView)

		startsImmediatelyCheckbox.target = self
		startsImmediatelyCheckbox.action = #selector(startsImmediatelyChanged(_:))
		let startsImmediatelyFooterLabel = Self.explanationLabel(StorySummaryStrings.startsImmediatelyFooter, width: Self.summaryExplanationWidth)
		let checkboxRow = addRow(to: gridView, label: nil, control: startsImmediatelyCheckbox, topPadding: Self.settingTopPadding)
		let footerRow = addRow(to: gridView, label: nil, control: startsImmediatelyFooterLabel)
		startRows = [checkboxRow, footerRow]
	}

	/// Use Reader View Text and, directly under it, Warn About Limited Source
	/// Text, each with its explanation (Technotes/PrePublishDesign.md 1.3 and 5.2).
	func addReaderViewTextRows(to gridView: NSGridView) {
		readerViewTextCheckbox.target = self
		readerViewTextCheckbox.action = #selector(readerViewTextChanged(_:))
		readerViewTextCheckbox.setAccessibilityHelp(StorySummaryStrings.readerViewTextSettingFooter)
		let readerViewTextFooterLabel = Self.explanationLabel(StorySummaryStrings.readerViewTextSettingFooter, width: Self.summaryExplanationWidth)
		let readerViewTextRow = addRow(to: gridView, label: nil, control: readerViewTextCheckbox, topPadding: Self.settingTopPadding)
		let readerViewTextFooterRow = addRow(to: gridView, label: nil, control: readerViewTextFooterLabel)
		readerViewTextRows = [readerViewTextRow, readerViewTextFooterRow]

		limitedTextWarningCheckbox.target = self
		limitedTextWarningCheckbox.action = #selector(limitedTextWarningChanged(_:))
		limitedTextWarningCheckbox.setAccessibilityHelp(StorySummaryStrings.limitedSourceTextWarningSettingFooter)
		let limitedTextWarningFooterLabel = Self.explanationLabel(StorySummaryStrings.limitedSourceTextWarningSettingFooter, width: Self.summaryExplanationWidth)
		let limitedTextWarningRow = addRow(to: gridView, label: nil, control: limitedTextWarningCheckbox, topPadding: Self.settingTopPadding)
		let limitedTextWarningFooterRow = addRow(to: gridView, label: nil, control: limitedTextWarningFooterLabel)
		limitedTextWarningRows = [limitedTextWarningRow, limitedTextWarningFooterRow]
	}

	/// The Anthropic API key, Model for stories, Model for articles and the models' explanation.
	func addClaudeRows(to gridView: NSGridView) {
		let apiKeyLabel = Self.rowLabel(StorySummaryStrings.macAPIKeyLabel)
		apiKeyField.placeholderString = StorySummaryStrings.macAPIKeyPlaceholder
		apiKeyField.cell?.sendsActionOnEndEditing = true
		apiKeyField.setAccessibilityLabel(apiKeyLabel.stringValue)
		apiKeyField.target = self
		apiKeyField.action = #selector(apiKeyChanged(_:))
		// Store the key as it is typed or pasted. Waiting for Return or Tab loses a key
		// that was pasted just before the window was closed.
		NotificationCenter.default.addObserver(self, selector: #selector(apiKeyTextDidChange(_:)), name: NSControl.textDidChangeNotification, object: apiKeyField)
		apiKeyField.translatesAutoresizingMaskIntoConstraints = false
		apiKeyField.widthAnchor.constraint(equalToConstant: Self.explanationWidth).isActive = true

		let storyModelLabel = Self.rowLabel(StorySummaryStrings.macStoryModelLabel)
		storyModelPopUpButton.addItems(withTitles: SummaryModel.allCases.map { $0.displayName })
		storyModelPopUpButton.setAccessibilityLabel(storyModelLabel.stringValue)
		storyModelPopUpButton.target = self
		storyModelPopUpButton.action = #selector(storyModelChanged(_:))

		let articleModelLabel = Self.rowLabel(StorySummaryStrings.macArticleModelLabel)
		articleModelPopUpButton.addItems(withTitles: SummaryModel.allCases.map { $0.displayName })
		articleModelPopUpButton.setAccessibilityLabel(articleModelLabel.stringValue)
		articleModelPopUpButton.target = self
		articleModelPopUpButton.action = #selector(articleModelChanged(_:))

		let modelExplanationLabel = Self.explanationLabel(StorySummaryStrings.modelExplanation, width: Self.summaryExplanationWidth)

		let apiKeyRow = addRow(to: gridView, label: apiKeyLabel, control: apiKeyField, topPadding: Self.settingTopPadding)
		let storyModelRow = addRow(to: gridView, label: storyModelLabel, control: storyModelPopUpButton, topPadding: Self.relatedRowTopPadding)
		let articleModelRow = addRow(to: gridView, label: articleModelLabel, control: articleModelPopUpButton, topPadding: Self.relatedRowTopPadding)
		let explanationRow = addRow(to: gridView, label: nil, control: modelExplanationLabel)
		claudeRows = [apiKeyRow, storyModelRow, articleModelRow, explanationRow]
	}

	/// A line, then Sources per story, Text per source, Article length, Reset to Defaults and the footer.
	func addReadingLimitsRows(to gridView: NSGridView) {
		let separatorRow = addSeparatorRow(to: gridView)

		let sourcesLabel = Self.rowLabel(StorySummaryStrings.macSourcesPerStoryLabel)
		let range = SummaryReadingLimits.sourcesPerStoryRange
		sourcesPerStoryField.alignment = .right
		sourcesPerStoryField.setAccessibilityLabel(sourcesLabel.stringValue)
		sourcesPerStoryField.target = self
		sourcesPerStoryField.action = #selector(sourcesPerStoryFieldChanged(_:))
		sourcesPerStoryField.translatesAutoresizingMaskIntoConstraints = false
		sourcesPerStoryField.widthAnchor.constraint(equalToConstant: Self.sourcesPerStoryFieldWidth).isActive = true
		sourcesPerStoryStepper.minValue = Double(range.lowerBound)
		sourcesPerStoryStepper.maxValue = Double(range.upperBound)
		sourcesPerStoryStepper.increment = 1.0
		sourcesPerStoryStepper.valueWraps = false
		sourcesPerStoryStepper.setAccessibilityLabel(sourcesLabel.stringValue)
		sourcesPerStoryStepper.target = self
		sourcesPerStoryStepper.action = #selector(sourcesPerStoryStepperChanged(_:))
		let sourcesStackView = NSStackView(views: [sourcesPerStoryField, sourcesPerStoryStepper])
		sourcesStackView.orientation = .horizontal
		sourcesStackView.alignment = .centerY
		sourcesStackView.spacing = 4.0

		let textPerSourceLabel = Self.rowLabel(StorySummaryStrings.macTextPerSourceLabel)
		textPerSourcePopUpButton.addItems(withTitles: SummaryReadingLimits.textPerSourceOptions.map { StorySummaryStrings.textPerSourceOptionTitle($0) })
		textPerSourcePopUpButton.setAccessibilityLabel(textPerSourceLabel.stringValue)
		textPerSourcePopUpButton.target = self
		textPerSourcePopUpButton.action = #selector(textPerSourceChanged(_:))

		let articleLengthLabel = Self.rowLabel(StorySummaryStrings.macArticleLengthLabel)
		articleLengthPopUpButton.addItems(withTitles: SummaryReadingLimits.articleLengthOptions.map { StorySummaryStrings.articleLengthOptionTitle($0) })
		articleLengthPopUpButton.setAccessibilityLabel(articleLengthLabel.stringValue)
		articleLengthPopUpButton.target = self
		articleLengthPopUpButton.action = #selector(articleLengthChanged(_:))

		resetReadingLimitsButton.target = self
		resetReadingLimitsButton.action = #selector(resetReadingLimits(_:))

		let sourcesRow = addRow(to: gridView, label: sourcesLabel, control: sourcesStackView, topPadding: Self.relatedRowTopPadding)
		sourcesRow.rowAlignment = .none
		sourcesRow.yPlacement = .center
		let textPerSourceRow = addRow(to: gridView, label: textPerSourceLabel, control: textPerSourcePopUpButton, topPadding: Self.relatedRowTopPadding)
		let articleLengthRow = addRow(to: gridView, label: articleLengthLabel, control: articleLengthPopUpButton, topPadding: Self.relatedRowTopPadding)
		let resetRow = addRow(to: gridView, label: nil, control: resetReadingLimitsButton, topPadding: Self.relatedRowTopPadding)
		let footerRow = addRow(to: gridView, label: nil, control: readingLimitsFooterLabel)
		readingLimitsRows = [separatorRow, sourcesRow, textPerSourceRow, articleLengthRow, resetRow, footerRow]
	}
}

// MARK: - Updating

private extension StoriesPreferencesViewController {

	static func selectedModel(of popUpButton: NSPopUpButton) -> SummaryModel? {
		let models = SummaryModel.allCases
		let selectedIndex = popUpButton.indexOfSelectedItem
		guard models.indices.contains(selectedIndex) else {
			return nil
		}
		return models[selectedIndex]
	}

	static func select(_ model: SummaryModel, in popUpButton: NSPopUpButton) {
		if let modelIndex = SummaryModel.allCases.firstIndex(of: model) {
			popUpButton.selectItem(at: modelIndex)
		}
	}

	func updateUI() {
		if let windowIndex = StoryClusteringWindow.allCases.firstIndex(of: StorySettings.clusteringWindow) {
			windowPopUpButton.selectItem(at: windowIndex)
		}
		if let dotScopeIndex = StoryDotScope.allCases.firstIndex(of: StorySettings.storyDotScope) {
			dotScopePopUpButton.selectItem(at: dotScopeIndex)
		}
		let sensitivity = StorySettings.coverageGapSensitivity
		if let sensitivityIndex = CoverageGapSensitivity.allCases.firstIndex(of: sensitivity) {
			sensitivityPopUpButton.selectItem(at: sensitivityIndex)
		}
		sensitivityExplanationLabel.stringValue = sensitivity.explanation
		sensitivityPopUpButton.setAccessibilityHelp(sensitivity.explanation)
		includesClosedGapsCheckbox.state = StorySettings.includesClosedCoverageGaps ? .on : .off
		showStoriesCheckbox.state = StorySettings.showStoriesFeed ? .on : .off
		showCoverageGapsCheckbox.state = StorySettings.showCoverageGapsFeed ? .on : .off

		summaryModel.update()
		updateSummaryChoice()
		updateClaudeSettings()
		updateReadingLimits()
		resizeToFitContent()
	}

	/// The pop-up button, with choices that cannot be used dimmed, the
	/// selected choice's explanation, and the automatic-start checkbox.
	func updateSummaryChoice() {
		let choices = summaryModel.choices
		for (index, option) in choices.enumerated() {
			guard let item = summariesPopUpButton.item(at: index) else {
				continue
			}
			item.isEnabled = summaryModel.canChoose(option)
			item.toolTip = summaryModel.unavailableText(for: option)
		}
		if let choiceIndex = choices.firstIndex(of: summaryModel.choice) {
			summariesPopUpButton.selectItem(at: choiceIndex)
		}
		let explanation = StorySummaryStrings.explanation(for: summaryModel.choice)
		summariesExplanationLabel.stringValue = explanation
		summariesPopUpButton.setAccessibilityHelp(explanation)

		readerViewTextCheckbox.state = summaryModel.usesReaderViewText ? .on : .off
		for row in readerViewTextRows {
			row.isHidden = !summaryModel.showsReaderViewText
		}
		limitedTextWarningCheckbox.state = summaryModel.warnsAboutLimitedSourceText ? .on : .off
		for row in limitedTextWarningRows {
			row.isHidden = !summaryModel.showsLimitedSourceTextWarning
		}

		startsImmediatelyCheckbox.state = summaryModel.startsImmediately ? .on : .off
		startsImmediatelyCheckbox.setAccessibilityHelp(StorySummaryStrings.startsImmediatelyFooter)
		for row in startRows {
			row.isHidden = !summaryModel.showsStartsImmediately
		}
	}

	func updateClaudeSettings() {
		for row in claudeRows {
			row.isHidden = !summaryModel.showsClaudeSettings
		}
		// Leave the key alone while it is being typed.
		if apiKeyField.currentEditor() == nil {
			apiKeyField.stringValue = StorySummaryAPIKey.current ?? ""
		}
		Self.select(summaryModel.storyModel, in: storyModelPopUpButton)
		Self.select(summaryModel.articleModel, in: articleModelPopUpButton)
	}

	func updateReadingLimits() {
		for row in readingLimitsRows {
			row.isHidden = !summaryModel.showsReadingLimits
		}
		let limits = summaryModel.readingLimits
		sourcesPerStoryField.integerValue = limits.sourcesPerStory
		sourcesPerStoryStepper.integerValue = limits.sourcesPerStory
		if let textIndex = SummaryReadingLimits.textPerSourceOptions.firstIndex(of: limits.textPerSource) {
			textPerSourcePopUpButton.selectItem(at: textIndex)
		}
		if let articleIndex = SummaryReadingLimits.articleLengthOptions.firstIndex(of: limits.articleLength) {
			articleLengthPopUpButton.selectItem(at: articleIndex)
		}
		resetReadingLimitsButton.isEnabled = summaryModel.canResetReadingLimits
		readingLimitsFooterLabel.stringValue = StorySummaryStrings.readingLimitsFooter(for: summaryModel.choice) ?? ""
	}

	/// Makes the pane, and the Settings window when the pane is in it, as
	/// tall as the rows now showing. The window's top edge stays in place.
	func resizeToFitContent() {
		guard isViewLoaded else {
			return
		}
		let fittingHeight = view.fittingSize.height
		if let window = view.window, let contentView = window.contentView, view.superview === contentView {
			let heightChange = fittingHeight - contentView.frame.height
			if abs(heightChange) > 0.5 {
				var windowFrame = window.frame
				windowFrame.size.height += heightChange
				windowFrame.origin.y -= heightChange
				window.setFrame(windowFrame, display: true, animate: false)
			}
		}
		if abs(view.frame.height - fittingHeight) > 0.5 {
			view.setFrameSize(NSSize(width: view.frame.width, height: fittingHeight))
		}
	}

	func dismissFeedLeanLabels() {
		guard let feedLeanLabelsSheetController else {
			return
		}
		dismiss(feedLeanLabelsSheetController)
		self.feedLeanLabelsSheetController = nil
	}
}

// MARK: - FeedLeanLabelsSheetView

/// The shared Feed Lean Labels list, with a title and a Done button for the sheet.
struct FeedLeanLabelsSheetView: View {

	/// Coverage Gaps' Label Feeds… shows only the feeds with no label, while there are any.
	var showsOnlyUnlabelled = false
	let done: () -> Void

	var body: some View {
		VStack(spacing: 0.0) {
			Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
				.font(.headline)
				.padding(12.0)
			FeedLeanLabelsView(showsOnlyUnlabelled: showsOnlyUnlabelled)
			Divider()
			HStack {
				Spacer()
				Button {
					done()
				} label: {
					Text("Done", comment: "Done")
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 540.0, height: 480.0)
	}
}
