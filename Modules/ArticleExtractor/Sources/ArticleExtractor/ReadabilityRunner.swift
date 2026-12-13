//
//  ReadabilityRunner.swift
//  Wireloom
//
//  Wireloom: runs Mozilla Readability over a downloaded page, in a hidden web view on the device.
//

import Foundation
import os
import RSCore
import WebKit

/// Runs `Readability.js` over a page's HTML and returns its result as JSON.
///
/// The hidden web view never loads the article page. It loads an empty page of its own, with no address,
/// and `ReaderViewExtraction.js` parses the downloaded HTML with `DOMParser` into an inert document:
/// a parsed document has no browsing context, so its scripts never run and its resources are never requested.
///
/// As a second guard, the web view:
/// - blocks every http, https, WebSocket and FTP request with a content rule list;
/// - refuses every navigation except its own empty page;
/// - runs no JavaScript from web content: Wireloom's two scripts run in their own content world;
/// - keeps no cookies or other website data (a non-persistent data store).
///
/// One runner does one extraction. Call `tearDown()` to stop it; it is also called when the extraction ends.
@MainActor final class ReadabilityRunner: NSObject {

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "ReadabilityRunner")

	static let contentWorld = WKContentWorld.world(name: "WireloomReaderView")
	static let scriptNames = ["Readability", "ReaderViewExtraction"]
	static let blankPage = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body></body></html>"

	static let blockingRuleListIdentifier = "WireloomReaderViewBlockNetwork"
	static let blockingRules = """
	[
		{"trigger": {"url-filter": "^https?:"}, "action": {"type": "block"}},
		{"trigger": {"url-filter": "^wss?:"}, "action": {"type": "block"}},
		{"trigger": {"url-filter": "^ftp:"}, "action": {"type": "block"}}
	]
	"""

	private static var blockingRuleList: WKContentRuleList?
	private static var cachedUserScripts: [WKUserScript]?

	private var webView: WKWebView?
	private var pendingLoad: CheckedContinuation<Void, Error>?
	private var pendingScript: CheckedContinuation<String, Error>?
	private var isTornDown = false

	/// Returns the JSON string from `wireloomReaderViewExtract`: an object, or `null` when Readability found no article.
	func extract(html: String, pageURL: URL) async throws -> String {
		let webView = try await makeWebView()
		guard !isTornDown else {
			throw CancellationError()
		}
		self.webView = webView

		// Wait for the empty page, and with it the user scripts, before running anything.
		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
			pendingLoad = continuation
			webView.loadHTMLString(Self.blankPage, baseURL: nil)
		}

		let arguments: [String: Any] = ["html": html, "pageURL": pageURL.absoluteString]
		return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
			pendingScript = continuation
			webView.callAsyncJavaScript("return wireloomReaderViewExtract(html, pageURL);", arguments: arguments, in: nil, in: Self.contentWorld) { [weak self] result in
				switch result {
				case .success(let value):
					if let json = value as? String {
						self?.finishScript(.success(json))
					} else {
						self?.finishScript(.failure(ArticleExtractorError.noArticleFound))
					}
				case .failure(let error):
					self?.finishScript(.failure(error))
				}
			}
		}
	}

	/// Stops any work, resumes anything waiting with a cancellation error, and releases the web view.
	func tearDown() {
		isTornDown = true
		finishLoad(.failure(CancellationError()))
		finishScript(.failure(CancellationError()))
		if let webView {
			webView.stopLoading()
			webView.navigationDelegate = nil
		}
		webView = nil
	}
}

// MARK: - WKNavigationDelegate

extension ReadabilityRunner: WKNavigationDelegate {

	func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
		preferences.allowsContentJavaScript = false
		// Only the runner's own empty page (about:blank, as it is loaded with no base URL) may load.
		let scheme = navigationAction.request.url?.scheme?.lowercased() ?? "about"
		decisionHandler(scheme == "about" ? .allow : .cancel, preferences)
	}

	func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
		finishLoad(.success(()))
	}

	func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
		finishLoad(.failure(error))
	}

	func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
		finishLoad(.failure(error))
	}

	func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
		Self.logger.error("ReadabilityRunner: web content process terminated")
		finishLoad(.failure(ArticleExtractorError.noArticleFound))
		finishScript(.failure(ArticleExtractorError.noArticleFound))
	}
}

// MARK: - Private

private extension ReadabilityRunner {

	func finishLoad(_ result: Result<Void, Error>) {
		guard let continuation = pendingLoad else {
			return
		}
		pendingLoad = nil
		continuation.resume(with: result)
	}

	func finishScript(_ result: Result<String, Error>) {
		guard let continuation = pendingScript else {
			return
		}
		pendingScript = nil
		continuation.resume(with: result)
	}

	func makeWebView() async throws -> WKWebView {
		let ruleList = try await Self.compiledBlockingRuleList()
		let loadedScripts = try Self.userScripts()

		let userContentController = WKUserContentController()
		userContentController.add(ruleList)
		for userScript in loadedScripts {
			userContentController.addUserScript(userScript)
		}

		let configuration = WKWebViewConfiguration()
		configuration.websiteDataStore = .nonPersistent()
		configuration.userContentController = userContentController
		configuration.defaultWebpagePreferences.allowsContentJavaScript = false
		configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
		configuration.mediaTypesRequiringUserActionForPlayback = .all

		let webView = WKWebView(frame: .zero, configuration: configuration)
		webView.navigationDelegate = self
		return webView
	}

	static func compiledBlockingRuleList() async throws -> WKContentRuleList {
		if let blockingRuleList {
			return blockingRuleList
		}
		// Without the blocking rules the reader view does not run.
		let compiledRuleList: WKContentRuleList?
		do {
			compiledRuleList = try await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: blockingRuleListIdentifier, encodedContentRuleList: blockingRules)
		} catch {
			logger.error("ReadabilityRunner: could not compile the content rule list: \(error.localizedDescription)")
			throw ArticleExtractorError.unavailable
		}
		guard let compiledRuleList else {
			logger.error("ReadabilityRunner: no content rule list was compiled")
			throw ArticleExtractorError.unavailable
		}
		blockingRuleList = compiledRuleList
		return compiledRuleList
	}

	static func userScripts() throws -> [WKUserScript] {
		if let cachedUserScripts {
			return cachedUserScripts
		}
		var scripts = [WKUserScript]()
		for scriptName in scriptNames {
			guard let scriptURL = Bundle.module.url(forResource: scriptName, withExtension: "js"),
				  let source = try? String(contentsOf: scriptURL, encoding: .utf8) else {
				logger.error("ReadabilityRunner: \(scriptName).js is missing from the app bundle")
				throw ArticleExtractorError.unavailable
			}
			scripts.append(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: contentWorld))
		}
		cachedUserScripts = scripts
		return scripts
	}
}
