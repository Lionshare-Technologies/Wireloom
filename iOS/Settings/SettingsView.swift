//
//  SettingsView.swift
//  NetNewsWire-iOS
//
//  Created by Brent Simmons on 11/14/26.
//  Copyright © 2026 Ranchero Software. All rights reserved.
//

import SwiftUI
import UniformTypeIdentifiers
import RSCore
import Account
import StorySummarizer

struct SettingsView: View {

	/// Presents Settings, and presents what Settings hands off to after dismissing itself.
	let presentingParentController: UIViewController?
	/// Wireloom: the coordinator of the tab Settings was opened from, which a dinosaur’s feed is shown by.
	let coordinator: SceneCoordinator?
	/// Wireloom: the screen Settings opens on when it is opened from a panel.
	enum InitialScreen {
		/// From the AI Summary panel.
		case aiSummaries
		/// From the Coverage Gap panel.
		case coverageGaps
		/// The Notifications settings, for whoever opens them from outside Settings.
		case notifications
	}

	/// Wireloom: nil opens the root list.
	var initialScreen: InitialScreen?

	@Environment(\.dismiss) private var dismiss
	@State private var model = SettingsModel()
	@State private var path = [SettingsDestination]()
	@State private var didOpenInitialScreen = false
	@State private var isShowingWelcomeTour = false
	@State private var opmlAccount: Account?
	@State private var isShowingOPMLImporter = false
	@State private var opmlExportURL: URL?
	@State private var safariURL: URL?
	@State private var alert: SettingsAlert?

	var body: some View {
		NavigationStack(path: $path) {
			List {
				Section {
					navigationRow(.general, destination: .general)
					navigationRow(.notifications, destination: .notifications)
				}
				Section(SettingsSection.news.title) {
					navigationRow(.stories, destination: .stories)
					navigationRow(.coverageGaps, destination: .coverageGaps)
					navigationRow(.topics, destination: .topics, value: followedTopicsText)
					navigationRow(.aiSummaries, destination: .aiSummaries, value: model.summaryChoiceShortName)
				}
				Section(SettingsSection.sources.title) {
					ForEach(model.accounts, id: \.accountID) { account in
						navigationRow(.account(account), destination: .account(accountID: account.accountID))
					}
					navigationRow(.addAccount, destination: .addAccount)
					actionRow(.browseSources) {
						browseSources()
					}
					navigationRow(.feedLeanLabels, destination: .feedLeanLabels)
					importSubscriptionsRow
					exportSubscriptionsRow
				}
				Section(SettingsSection.appearance.title) {
					navigationRow(.appearance, destination: .appearance)
					navigationRow(.sidebar, destination: .sidebar)
					navigationRow(.timeline, destination: .timeline)
					navigationRow(.articles, destination: .articles)
				}
				Section(SettingsSection.help.title) {
					actionRow(.help) {
						openHelpURL(HelpURL.helpHome.rawValue)
					}
					welcomeTourRow
					actionRow(.releaseNotes) {
						openHelpURL(HelpURL.releaseNotes.rawValue)
					}
					actionRow(.themesGallery) {
						openHelpURL(HelpURL.themesGallery.rawValue)
					}
					actionRow(.bugTracker) {
						openHelpURL(HelpURL.bugTracker.rawValue)
					}
					navigationRow(.troubleshooting, destination: .troubleshooting)
				}
				Section {
					navigationRow(.about, destination: .about)
				} footer: {
					Text(verbatim: "\(Bundle.main.appName) \(Bundle.main.versionNumber) (build \(Bundle.main.buildNumber))")
						.font(.caption2)
						.foregroundStyle(.gray)
						.textSelection(.enabled)
				}
			}
			.navigationTitle(NSLocalizedString("Settings", comment: "Settings"))
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					doneButton
				}
			}
			.navigationDestination(for: SettingsDestination.self) { destination in
				destinationView(destination)
			}
		}
		.onAppear {
			// Wireloom: from a panel, go straight to its screen, once.
			if let initialScreen, !didOpenInitialScreen {
				didOpenInitialScreen = true
				switch initialScreen {
				case .aiSummaries:
					path = [.aiSummaries]
				case .coverageGaps:
					path = [.coverageGaps]
				case .notifications:
					path = [.notifications]
				}
			}
		}
		.onChange(of: path) {
			// Wireloom: back from a screen, the AI Summaries row shows the choice as it is now.
			model.updateSummaryChoice()
		}
		.fileImporter(isPresented: $isShowingOPMLImporter, allowedContentTypes: Self.opmlContentTypes) { result in
			if case .success(let url) = result, let opmlAccount {
				importOPML(url, into: opmlAccount)
			}
		}
		.fileMover(isPresented: isShowingOPMLExporter, file: opmlExportURL) { _ in
		}
		.sheet(isPresented: isShowingSafari) {
			if let safariURL {
				SafariView(url: safariURL)
			}
		}
		.onReceive(NotificationCenter.default.publisher(for: .didBeginDownloadingTheme)) { _ in
			safariURL = nil
		}
		.alert(alert?.title ?? "", isPresented: isShowingAlert, presenting: alert) { _ in
			Button(NSLocalizedString("OK", comment: "OK button")) {
			}
		} message: { alert in
			Text(verbatim: alert.message)
		}
	}
}

// MARK: - Rows

private extension SettingsView {

	func rowLabel(_ row: SettingsRow) -> some View {
		Label {
			Text(row.title)
				.foregroundStyle(Color.primary)
		} icon: {
			if case .account = row {
				// Account images are full-color logos, scaled to fit beside the symbol icons.
				Image(uiImage: row.iconImage)
					.resizable()
					.scaledToFit()
					.frame(width: Assets.Images.settingsIconSize.width, height: Assets.Images.settingsIconSize.height)
			} else {
				Image(uiImage: row.iconImage)
					.renderingMode(isTintable(row.iconImage) ? .template : .original)
					.foregroundStyle(Color(uiColor: Assets.Colors.primaryAccent))
			}
		}
	}

	/// Matches UIKit, which tints symbol images by default. SwiftUI tints only images it’s told are templates.
	func isTintable(_ image: UIImage) -> Bool {
		image.renderingMode == .alwaysTemplate || (image.renderingMode == .automatic && image.isSymbolImage)
	}

	func navigationRow(_ row: SettingsRow, destination: SettingsDestination) -> some View {
		NavigationLink(value: destination) {
			rowLabel(row)
		}
	}

	/// A row that shows its current state at the trailing edge. Nil shows nothing there.
	func navigationRow(_ row: SettingsRow, destination: SettingsDestination, value: String?) -> some View {
		NavigationLink(value: destination) {
			LabeledContent {
				if let value {
					Text(verbatim: value)
				}
			} label: {
				rowLabel(row)
			}
		}
	}

	/// "4 followed". Nil when no topic is followed.
	var followedTopicsText: String? {
		let count = TopicStore.shared.followedTopicIDs.count
		guard count > 0 else {
			return nil
		}
		let format = NSLocalizedString("%d followed", comment: "Settings, Topics row: how many topics the reader follows; %d is the number")
		return String.localizedStringWithFormat(format, count)
	}

	/// Shows the introduction that was shown at first launch.
	var welcomeTourRow: some View {
		actionRow(.welcomeTour) {
			isShowingWelcomeTour = true
		}
		.sheet(isPresented: $isShowingWelcomeTour) {
			StoryIntroductionScreen(pages: StoryIntroduction.allPages)
				// A tall sheet on iPad, as at first launch. On iPhone it is the usual sheet.
				.presentationSizing(.page)
		}
	}

	func actionRow(_ row: SettingsRow, action: @escaping () -> Void) -> some View {
		Button(action: action) {
			rowLabel(row)
		}
	}

	/// With more than one active account, the row is a menu of accounts to import into.
	@ViewBuilder var importSubscriptionsRow: some View {
		if model.activeAccounts.count > 1 {
			Menu {
				Section(NSLocalizedString("Choose an account to receive the imported feeds and folders", comment: "Import Account")) {
					ForEach(model.activeAccounts, id: \.accountID) { account in
						Button(account.nameForDisplay) {
							importSubscriptions(into: account)
						}
					}
				}
			} label: {
				rowLabel(.importSubscriptions)
			}
		} else {
			actionRow(.importSubscriptions) {
				guard let account = model.activeAccounts.first else {
					alert = SettingsAlert(title: NSLocalizedString("Error", comment: "Error"), message: NSLocalizedString("You must have at least one active account.", comment: "Missing active account"))
					return
				}
				importSubscriptions(into: account)
			}
		}
	}

	/// With more than one account, the row is a menu of accounts to export.
	@ViewBuilder var exportSubscriptionsRow: some View {
		if model.accounts.count > 1 {
			Menu {
				Section(NSLocalizedString("Choose an account with the subscriptions to export", comment: "Export Account")) {
					ForEach(model.accounts, id: \.accountID) { account in
						Button(account.nameForDisplay) {
							exportOPML(account)
						}
					}
				}
			} label: {
				rowLabel(.exportSubscriptions)
			}
		} else {
			actionRow(.exportSubscriptions) {
				if let account = model.accounts.first {
					exportOPML(account)
				}
			}
		}
	}

	@ViewBuilder var doneButton: some View {
		if #available(iOS 26, *) {
			Button(NSLocalizedString("Done", comment: "Done"), systemImage: "checkmark") {
				dismiss()
			}
		} else {
			Button(NSLocalizedString("Done", comment: "Done")) {
				dismiss()
			}
		}
	}

	@ViewBuilder func destinationView(_ destination: SettingsDestination) -> some View {
		switch destination {
		case .account(let accountID):
			if let account = AccountManager.shared.existingAccount(accountID: accountID) {
				AccountInspectorView(account: account, isModal: false)
			}
		case .addAccount:
			AddAccountView(presentationAnchor: presentingParentController?.view.window) {
				var transaction = Transaction()
				transaction.disablesAnimations = true
				withTransaction(transaction) {
					popDestination()
				}
			}
		case .general:
			GeneralSettingsView()
		case .notifications:
			NotificationsSettingsView()
		case .stories:
			StoriesSettingsView()
		case .coverageGaps:
			CoverageGapsSettingsView()
		case .topics:
			TopicsScreen()
		case .aiSummaries:
			AISummariesSettingsView()
		case .feedLeanLabels:
			FeedLeanLabelsView()
				.settingsAccentTint()
		case .appearance:
			AppearanceSettingsView()
		case .sidebar:
			SidebarSettingsView()
		case .timeline:
			TimelineSettingsRepresentable()
				.ignoresSafeArea()
				.navigationTitle(SettingsRow.timeline.title)
		case .articles:
			ArticlesSettingsView(importTheme: { url in
				guard let settingsController = presentingParentController?.presentedViewController else {
					return
				}
				try ArticleThemeImporter.importTheme(controller: settingsController, url: url)
			})
		case .troubleshooting:
			TroubleshootingSettingsView(showsCloudKitStats: model.showCloudKitStats, dismissAndPresent: { dinosaur in
				presentingParentController?.dismiss(animated: true) {
					coordinator?.discloseFeed(dinosaur.feed, animations: [.scroll, .navigation])
				}
			})
		case .about:
			AboutView()
		}
	}

	func popDestination() {
		if !path.isEmpty {
			path.removeLast()
		}
	}
}

// MARK: - Actions

private extension SettingsView {

	static var opmlContentTypes: [UTType] {
		var contentTypes: [UTType] = []

		// Create UTType for .opml files by extension, without requiring conformance.
		// This ensures files ending in .opml can be selected no matter how OPML is registered.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/4858>
		if let opmlByExtension = UTType(filenameExtension: "opml") {
			contentTypes.append(opmlByExtension)
		}

		// Also try the registered org.opml.opml UTI if it exists
		if let registeredOPML = UTType("org.opml.opml") {
			contentTypes.append(registeredOPML)
		}

		// Include XML as a fallback
		contentTypes.append(.xml)

		return contentTypes
	}

	var isShowingOPMLExporter: Binding<Bool> {
		Binding {
			opmlExportURL != nil
		} set: { isShowing in
			if !isShowing {
				opmlExportURL = nil
			}
		}
	}

	var isShowingSafari: Binding<Bool> {
		Binding {
			safariURL != nil
		} set: { isShowing in
			if !isShowing {
				safariURL = nil
			}
		}
	}

	var isShowingAlert: Binding<Bool> {
		Binding {
			alert != nil
		} set: { isShowing in
			if !isShowing {
				alert = nil
			}
		}
	}

	/// Wireloom: Add Feed on Browse Sources, as the Feeds tab’s Add menu shows it, over Settings.
	func browseSources() {
		guard var presenter = presentingParentController?.presentedViewController else {
			return
		}
		// Whatever is on top presents: Settings, unless something is already over it.
		while let presentedViewController = presenter.presentedViewController, !presentedViewController.isBeingDismissed {
			presenter = presentedViewController
		}
		SourcePickerPresenter.present(from: presenter, mode: .addFeed)
	}

	func importSubscriptions(into account: Account) {
		opmlAccount = account
		isShowingOPMLImporter = true
	}

	func importOPML(_ url: URL, into account: Account) {
		// Access lasts until the import, which reads the file, finishes.
		let isAccessingSecurityScopedResource = url.startAccessingSecurityScopedResource()
		account.importOPML(url) { result in
			if isAccessingSecurityScopedResource {
				url.stopAccessingSecurityScopedResource()
			}
			if case .failure = result {
				let title = NSLocalizedString("Import Failed", comment: "Import Failed")
				let message = NSLocalizedString("We were unable to process the selected file.  Please ensure that it is a properly formatted OPML file.", comment: "Import Failed Message")
				alert = SettingsAlert(title: title, message: message)
			}
		}
	}

	func exportOPML(_ account: Account) {
		let accountName = account.nameForDisplay.replacingOccurrences(of: " ", with: "").trimmingCharacters(in: .whitespaces)
		let filename = "Subscriptions-\(accountName).opml"
		let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
		do {
			try account.logActivity(kind: .exportOPML, detail: filename) {
				let opmlString = OPMLExporter.OPMLString(with: account, title: filename)
				try opmlString.write(to: tempFile, atomically: true, encoding: String.Encoding.utf8)
			}
		} catch {
			alert = SettingsAlert(title: "OPML Export Error", message: error.localizedDescription)
			return
		}
		opmlExportURL = tempFile
	}

	func openHelpURL(_ urlString: String) {
		guard let url = URL(string: urlString) else {
			return
		}

		// Open GitHub links in the GitHub app when installed.
		if let host = url.host, host == "github.com" || host.hasSuffix(".github.com") {
			Task {
				let openedInApp = await UIApplication.shared.open(url, options: [.universalLinksOnly: true])
				if !openedInApp {
					safariURL = url
				}
			}
			return
		}

		safariURL = url
	}
}

// MARK: - SettingsModel

/// Tracks the accounts and the rows that depend on them, updating when accounts change.
@MainActor @Observable final class SettingsModel {

	private(set) var accounts = [Account]()
	private(set) var activeAccounts = [Account]()
	private(set) var showCloudKitStats = false
	/// Wireloom: "Local", "Claude" or "Off", for the AI Summaries row.
	private(set) var summaryChoiceShortName = ""

	init() {
		update()
		updateSummaryChoice()
		NotificationCenter.default.addObserver(self, selector: #selector(handleStorySummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)

		NotificationCenter.default.addObserver(self, selector: #selector(handleUserDidAddAccount(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleUserDidDeleteAccount(_:)), name: .UserDidDeleteAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleDisplayNameDidChange(_:)), name: .DisplayNameDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleAccountStateDidChange(_:)), name: .AccountStateDidChange, object: nil)
	}

	@objc func handleUserDidAddAccount(_ notification: Notification) {
		update()
	}

	@objc func handleUserDidDeleteAccount(_ notification: Notification) {
		update()
	}

	@objc func handleDisplayNameDidChange(_ notification: Notification) {
		update()
	}

	@objc func handleAccountStateDidChange(_ notification: Notification) {
		update()
	}

	@objc func handleStorySummaryDidChange(_ notification: Notification) {
		updateSummaryChoice()
	}

	func updateSummaryChoice() {
		let shortName = Self.shortName(for: StorySummarySettings.choice)
		if shortName != summaryChoiceShortName {
			summaryChoiceShortName = shortName
		}
	}

	static func shortName(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			NSLocalizedString("Local", comment: "Settings, AI Summaries row: short name of the Apple Intelligence (Local) choice")
		case .privateCloudCompute:
			NSLocalizedString("Private Cloud", comment: "Settings, AI Summaries row: short name of the Private Cloud Compute choice")
		case .claude:
			NSLocalizedString("Claude", comment: "AI summaries: the choice that writes summaries with Anthropic’s Claude")
		case .disabled:
			NSLocalizedString("Off", comment: "Settings, AI Summaries row: short name of the Disabled choice")
		}
	}
}

private extension SettingsModel {

	func update() {
		accounts = AccountManager.shared.sortedAccounts
		activeAccounts = AccountManager.shared.sortedActiveAccounts
		showCloudKitStats = AccountManager.shared.hasiCloudAccount
	}
}

// MARK: - Sections, Rows, and Destinations

private enum SettingsSection {
	case news
	case sources
	case appearance
	case help

	var title: String {
		switch self {
		case .news:
			NSLocalizedString("News", comment: "Settings: header of the section with Stories, Coverage Gaps, Topics and AI Summaries")
		case .sources:
			NSLocalizedString("Sources", comment: "Settings: header of the section with the accounts, Browse Sources, Feed Lean Labels and the subscription import and export")
		case .appearance:
			NSLocalizedString("Appearance", comment: "Preferences")
		case .help:
			NSLocalizedString("Help", comment: "Help")
		}
	}
}

@MainActor private enum SettingsRow {
	case general
	case notifications // Wireloom
	case stories // Wireloom
	case coverageGaps // Wireloom
	case topics // Wireloom
	case aiSummaries // Wireloom
	case account(Account)
	case addAccount
	case browseSources // Wireloom
	case feedLeanLabels // Wireloom
	case importSubscriptions
	case exportSubscriptions
	case appearance // Wireloom
	case sidebar
	case timeline
	case articles
	case help
	case welcomeTour // Wireloom
	case releaseNotes
	case themesGallery
	case bugTracker
	case troubleshooting // Wireloom
	case about

	var title: String {
		switch self {
		case .general:
			NSLocalizedString("General", comment: "Preferences")
		case .notifications:
			StoryNotificationUIStrings.title
		case .stories:
			NSLocalizedString("Stories", comment: "Stories smart feed title")
		case .coverageGaps:
			NSLocalizedString("Coverage Gaps", comment: "Settings row and screen with the Coverage Gaps settings")
		case .topics:
			NSLocalizedString("Topics", comment: "Settings row that opens the Topics screen")
		case .aiSummaries:
			StorySummaryStrings.sectionTitle
		case .account(let account):
			account.nameForDisplay
		case .addAccount:
			NSLocalizedString("Add Account", comment: "Add Account")
		case .browseSources:
			NSLocalizedString("Browse Sources", comment: "Feeds tab Add menu: opens the list of known sources to subscribe to")
		case .feedLeanLabels:
			NSLocalizedString("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
		case .importSubscriptions:
			NSLocalizedString("Import Subscriptions", comment: "Import Subscriptions")
		case .exportSubscriptions:
			NSLocalizedString("Export Subscriptions", comment: "Export Subscriptions")
		case .appearance:
			NSLocalizedString("Appearance", comment: "Preferences")
		case .sidebar:
			NSLocalizedString("Tabs and Smart Feeds", comment: "Settings row and screen with the switches for the Stories and Coverage Gaps tabs and the smart feeds")
		case .timeline:
			NSLocalizedString("Article Lists", comment: "Settings row and screen with the layout and behavior of the lists of articles")
		case .articles:
			NSLocalizedString("Articles", comment: "Articles")
		case .help:
			NSLocalizedString("Wireloom Help", comment: "Wireloom Help")
		case .welcomeTour:
			NSLocalizedString("Welcome Tour", comment: "Settings, Help: row that shows the introduction again")
		case .releaseNotes:
			NSLocalizedString("Release Notes", comment: "Release Notes")
		case .themesGallery:
			NSLocalizedString("Themes Gallery", comment: "Themes Gallery")
		case .bugTracker:
			NSLocalizedString("Bug Tracker", comment: "Bug Tracker")
		case .troubleshooting:
			NSLocalizedString("Troubleshooting", comment: "Troubleshooting")
		case .about:
			NSLocalizedString("About Wireloom", comment: "About Wireloom")
		}
	}

	var iconImage: UIImage {
		switch self {
		case .general:
			Self.symbol("gearshape")
		case .notifications:
			Self.symbol("bell")
		case .stories:
			Self.symbol("square.stack.3d.up")
		case .coverageGaps:
			Self.symbol("circle.lefthalf.filled")
		case .topics:
			Self.symbol("number")
		case .aiSummaries:
			Self.symbol("sparkles")
		case .account(let account):
			Assets.accountImage(account.type)
		case .addAccount:
			Assets.Images.plus
		case .browseSources:
			Self.symbol("magnifyingglass")
		case .feedLeanLabels:
			Self.symbol("tag")
		case .importSubscriptions:
			Assets.Images.settingsImportSubscriptions
		case .exportSubscriptions:
			Assets.Images.settingsExportSubscriptions
		case .appearance:
			Self.symbol("paintpalette")
		case .sidebar:
			Self.symbol("dock.rectangle") // Wireloom: a tab bar glyph, since the row is Tabs and Smart Feeds
		case .timeline:
			Assets.Images.settingsTimeline
		case .articles:
			Assets.Images.settingsArticles
		case .help:
			Assets.Images.settingsHelp
		case .welcomeTour:
			Self.symbol("hand.wave")
		case .releaseNotes:
			Assets.Images.settingsReleaseNotes
		case .themesGallery:
			Assets.Images.settingsThemesGallery
		case .bugTracker:
			Assets.Images.settingsBugTracker
		case .troubleshooting:
			Self.symbol("stethoscope")
		case .about:
			Assets.Images.info
		}
	}

	private static func symbol(_ name: String) -> UIImage {
		UIImage(systemName: name) ?? UIImage()
	}
}

private enum SettingsDestination: Hashable {
	case general
	case notifications // Wireloom
	case stories // Wireloom
	case coverageGaps // Wireloom
	case topics // Wireloom
	case aiSummaries // Wireloom
	case account(accountID: String)
	case addAccount
	case feedLeanLabels // Wireloom
	case appearance // Wireloom
	case sidebar
	case timeline
	case articles
	case troubleshooting // Wireloom
	case about
}

private struct SettingsAlert {
	let title: String
	let message: String
}

/// The Article Lists settings screen stays UIKit, since its previews are real timeline cells.
private struct TimelineSettingsRepresentable: UIViewControllerRepresentable {

	func makeUIViewController(context: Context) -> TimelineSettingsViewController {
		TimelineSettingsViewController()
	}

	func updateUIViewController(_ timelineSettingsViewController: TimelineSettingsViewController, context: Context) {
	}
}
