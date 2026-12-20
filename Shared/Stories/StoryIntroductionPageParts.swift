//
//  StoryIntroductionPageParts.swift
//  Wireloom
//
//  What the introduction's Welcome and iCloud pages share (design 6.1 and
//  6.3), for both platforms: the layout that scrolls a page's content under
//  its pinned buttons, the prominent button, the plain button under it and
//  the app icon.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

enum StoryIntroductionPageMetrics {

	/// The widest the content and the buttons get, on iPad and Mac.
	static let maxContentWidth: CGFloat = 520.0
	/// From the top safe area to the first thing on the page.
	static let topPadding: CGFloat = 28.0
	static let bottomPadding: CGFloat = 20.0
	static let buttonSpacing: CGFloat = 8.0
	static let buttonBarVerticalPadding: CGFloat = 12.0

	#if os(macOS)
	static let horizontalMargin: CGFloat = 20.0
	static let appIconSize: CGFloat = 64.0
	#else
	static let horizontalMargin: CGFloat = 24.0
	static let appIconSize: CGFloat = 72.0
	static let appIconCornerRadius: CGFloat = 16.0
	#endif
}

// MARK: - Layout

/// One page of the introduction: `content` in a scroll view, centred and no
/// wider than `maxContentWidth`, with `buttons` pinned under it. Large text
/// scrolls under the buttons. On iPad at regular width, where the sheet is
/// tall, content shorter than the page sits in the middle of it.
struct StoryIntroductionPageLayout<Content: View, Buttons: View>: View {

	private let content: Content
	private let buttons: Buttons

	#if os(iOS)
	@Environment(\.horizontalSizeClass) private var horizontalSizeClass
	#endif

	init(@ViewBuilder content: () -> Content, @ViewBuilder buttons: () -> Buttons) {
		self.content = content()
		self.buttons = buttons()
	}

	var body: some View {
		page
			.safeAreaInset(edge: .bottom, spacing: 0.0) {
				buttonBar
			}
	}

	@ViewBuilder private var page: some View {
		#if os(iOS)
		if horizontalSizeClass == .regular {
			GeometryReader { proxy in
				scrollView(minContentHeight: proxy.size.height)
			}
		} else {
			scrollView(minContentHeight: nil)
		}
		#else
		scrollView(minContentHeight: nil)
		#endif
	}

	/// With a `minContentHeight` (the height of the page above the buttons), shorter content is centred in it.
	private func scrollView(minContentHeight: CGFloat?) -> some View {
		ScrollView {
			content
				.frame(maxWidth: StoryIntroductionPageMetrics.maxContentWidth)
				.frame(maxWidth: .infinity)
				.padding(.horizontal, StoryIntroductionPageMetrics.horizontalMargin)
				.padding(.top, StoryIntroductionPageMetrics.topPadding)
				.padding(.bottom, StoryIntroductionPageMetrics.bottomPadding)
				.frame(minHeight: minContentHeight)
		}
	}

	private var buttonBar: some View {
		VStack(spacing: StoryIntroductionPageMetrics.buttonSpacing) {
			buttons
		}
		.frame(maxWidth: StoryIntroductionPageMetrics.maxContentWidth)
		.padding(.horizontal, StoryIntroductionPageMetrics.horizontalMargin)
		.padding(.vertical, StoryIntroductionPageMetrics.buttonBarVerticalPadding)
		.frame(maxWidth: .infinity)
		.background(Material.bar)
		.overlay(alignment: .top) {
			Divider()
		}
	}
}

// MARK: - Buttons

/// The prominent style: glass on the 26 releases and later, the standard
/// prominent style before, as the summary panel's primary button.
private struct StoryIntroductionProminentButtonStyle: ViewModifier {

	func body(content: Content) -> some View {
		if #available(iOS 26, macOS 26, *) {
			content.buttonStyle(.glassProminent)
		} else {
			content.buttonStyle(.borderedProminent)
		}
	}
}

/// The page's prominent button: full width. Return activates it. While
/// `isWorking`, a spinner takes the title's place and the button keeps its size.
struct StoryIntroductionPrimaryButton: View {

	let title: String
	var isWorking = false
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			label
		}
		.modifier(StoryIntroductionProminentButtonStyle())
		.buttonBorderShape(.capsule)
		.controlSize(.large)
		.keyboardShortcut(.defaultAction)
		.accessibilityLabel(Text(verbatim: title))
	}

	private var label: some View {
		ZStack {
			Text(verbatim: title)
				.multilineTextAlignment(.center)
				.opacity(isWorking ? 0.0 : 1.0)
			if isWorking {
				ProgressView()
					.controlSize(.small)
			}
		}
		.frame(maxWidth: .infinity)
	}
}

/// The plain button under the prominent one. Escape activates it.
struct StoryIntroductionPlainButton: View {

	let title: String
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			Text(verbatim: title)
				.multilineTextAlignment(.center)
				.frame(maxWidth: .infinity)
				#if os(macOS)
				.foregroundStyle(.tint)
				#endif
		}
		.buttonStyle(.borderless)
		.controlSize(.large)
		.keyboardShortcut(.cancelAction)
	}
}

// MARK: - VoiceOver

/// On iOS, moves VoiceOver to a page's title once the page has come in, so
/// each step of the flow starts at its title rather than at the bar. Nothing
/// on Mac, where each page is a sheet of its own.
/// A title that can leave the page and come back while the page stays (the
/// source picker's header, hidden while searching) passes `wasFocused`, kept
/// by the page, so VoiceOver is moved only the first time.
struct StoryIntroductionTitleFocus: ViewModifier {

	var wasFocused: Binding<Bool>?

	#if os(iOS)
	@AccessibilityFocusState private var isFocused: Bool
	#endif

	func body(content: Content) -> some View {
		#if os(iOS)
		content
			.accessibilityFocused($isFocused)
			.task {
				// After the push, which moves VoiceOver to the new screen's first element.
				do {
					try await Task.sleep(for: .milliseconds(500))
				} catch {
					return
				}
				if let wasFocused {
					guard !wasFocused.wrappedValue else {
						return
					}
					wasFocused.wrappedValue = true
				}
				isFocused = true
			}
		#else
		content
		#endif
	}
}

extension View {

	/// Marks the title of a page of the introduction (`StoryIntroductionTitleFocus`).
	func storyIntroductionTitleFocus(once wasFocused: Binding<Bool>? = nil) -> some View {
		modifier(StoryIntroductionTitleFocus(wasFocused: wasFocused))
	}
}

// MARK: - App icon

/// The app's icon, as the About screens show it.
struct StoryIntroductionAppIcon: View {

	var body: some View {
		#if os(macOS)
		Image(nsImage: NSApplication.shared.applicationIconImage)
			.resizable()
			.interpolation(.high)
			.frame(width: StoryIntroductionPageMetrics.appIconSize, height: StoryIntroductionPageMetrics.appIconSize)
			.accessibilityHidden(true)
		#else
		Image("wireloomAboutIcon")
			.resizable()
			.interpolation(.high)
			.frame(width: StoryIntroductionPageMetrics.appIconSize, height: StoryIntroductionPageMetrics.appIconSize)
			.clipShape(RoundedRectangle(cornerRadius: StoryIntroductionPageMetrics.appIconCornerRadius, style: .continuous))
			.accessibilityHidden(true)
		#endif
	}
}
