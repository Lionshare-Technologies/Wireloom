//
//  StoryIntroductionPageParts.swift
//  Wireloom
//
//  What the introduction's pages share, for both platforms: the layout that
//  scrolls a page's content under its pinned buttons, the prominent button,
//  the plain button under it and the app icon. On iPhone and iPad the layout
//  is the lower part of the introduction's frame (Technotes/Wireloom11Design.md
//  1; the top bar is StoryIntroductionFrame.swift), and the pages' header
//  (symbol tile, title, text) is here too.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

enum StoryIntroductionPageMetrics {

	/// The widest the content and the buttons get, on iPad and Mac.
	static let maxContentWidth: CGFloat = 520.0
	static let bottomPadding: CGFloat = 20.0
	static let buttonSpacing: CGFloat = 8.0
	static let buttonBarVerticalPadding: CGFloat = 12.0

	#if os(macOS)
	/// From the top safe area to the first thing on the page.
	static let topPadding: CGFloat = 28.0
	static let horizontalMargin: CGFloat = 20.0
	static let appIconSize: CGFloat = 64.0
	#else
	/// From the frame's top bar to the first thing on the page.
	static let topPadding: CGFloat = 20.0
	static let horizontalMargin: CGFloat = 28.0
	static let buttonBarHorizontalMargin: CGFloat = 24.0
	static let appIconSize: CGFloat = 84.0
	static let appIconCornerRadius: CGFloat = 20.0
	/// The prominent button is 52 points high at the default text size:
	/// the large control's own padding around a label this high.
	static let primaryButtonLabelMinHeight: CGFloat = 22.0
	/// The header's rounded square and the symbol in it.
	static let headerTileSize: CGFloat = 72.0
	static let headerTileCornerRadius: CGFloat = 20.0
	static let headerTileFillOpacity: Double = 0.14
	static let headerSymbolSize: CGFloat = 38.0
	static let headerTileSpacing: CGFloat = 16.0
	static let headerTextSpacing: CGFloat = 6.0
	/// Under a page's header, before its content.
	static let headerBottomSpacing: CGFloat = 26.0
	static let titleSize: CGFloat = 30.0
	#endif
}

// MARK: - Layout

/// One page of the introduction: `content` in a scroll view, centred and no
/// wider than `maxContentWidth`, with `buttons` pinned under it. Large text
/// scrolls under the buttons. On iPad at regular width, where the sheet is
/// tall, content shorter than the page sits in the middle of it.
/// On iPhone and iPad the buttons stay above the keyboard, and have the bar
/// material behind them only while content is under them.
struct StoryIntroductionPageLayout<Content: View, Buttons: View>: View {

	private let content: Content
	private let buttons: Buttons

	#if os(iOS)
	@Environment(\.horizontalSizeClass) private var horizontalSizeClass
	@State private var isContentUnderButtons = false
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
		#if os(iOS)
		.scrollBounceBehavior(.basedOnSize)
		.scrollDismissesKeyboard(.interactively)
		.onScrollGeometryChange(for: Bool.self) { geometry in
			// True while the content goes on below the top of the buttons.
			let visibleBottom = geometry.contentOffset.y + geometry.containerSize.height - geometry.contentInsets.bottom
			return geometry.contentSize.height > visibleBottom + 1.0
		} action: { _, isUnder in
			isContentUnderButtons = isUnder
		}
		#endif
	}

	#if os(iOS)
	private var buttonBar: some View {
		StoryIntroductionButtonBar(showsMaterial: isContentUnderButtons) {
			buttons
		}
	}
	#else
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
	#endif
}

#if os(iOS)
/// The bottom area of the introduction's frame: a page's buttons, one under
/// the other, no wider than `maxContentWidth`. The bar material and the line
/// over it show only while `showsMaterial` is true (content is under the bar).
/// A page with a scroll view of its own (Choose Your Sources) puts this in a
/// bottom safe area inset itself.
struct StoryIntroductionButtonBar<Buttons: View>: View {

	private let showsMaterial: Bool
	private let buttons: Buttons

	init(showsMaterial: Bool, @ViewBuilder buttons: () -> Buttons) {
		self.showsMaterial = showsMaterial
		self.buttons = buttons()
	}

	var body: some View {
		VStack(spacing: StoryIntroductionPageMetrics.buttonSpacing) {
			buttons
		}
		.frame(maxWidth: StoryIntroductionPageMetrics.maxContentWidth)
		.padding(.horizontal, StoryIntroductionPageMetrics.buttonBarHorizontalMargin)
		.padding(.vertical, StoryIntroductionPageMetrics.buttonBarVerticalPadding)
		.frame(maxWidth: .infinity)
		.background(showsMaterial ? AnyShapeStyle(Material.bar) : AnyShapeStyle(Color.clear))
		.overlay(alignment: .top) {
			Divider()
				.opacity(showsMaterial ? 1.0 : 0.0)
		}
	}
}

// MARK: - Header

/// A page's header in the introduction's frame: a symbol in a rounded square
/// tinted with the accent colour, the title, and one or two lines of text,
/// centred, with the room under it before the page's content.
struct StoryIntroductionPageHeader: View {

	let symbolName: String
	let title: String
	let text: String

	var body: some View {
		VStack(spacing: StoryIntroductionPageMetrics.headerTileSpacing) {
			tile
			VStack(spacing: StoryIntroductionPageMetrics.headerTextSpacing) {
				StoryIntroductionPageTitle(title: title)
				Text(verbatim: text)
					.font(.body)
					.foregroundStyle(.secondary)
					.multilineTextAlignment(.center)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
		.frame(maxWidth: .infinity)
		.padding(.bottom, StoryIntroductionPageMetrics.headerBottomSpacing)
	}

	private var tile: some View {
		Image(systemName: symbolName)
			.font(.system(size: StoryIntroductionPageMetrics.headerSymbolSize))
			.foregroundStyle(SummaryPanelColors.accent)
			.frame(width: StoryIntroductionPageMetrics.headerTileSize, height: StoryIntroductionPageMetrics.headerTileSize)
			.background(tileShape.fill(SummaryPanelColors.accent.opacity(StoryIntroductionPageMetrics.headerTileFillOpacity)))
			.accessibilityHidden(true)
	}

	private var tileShape: RoundedRectangle {
		RoundedRectangle(cornerRadius: StoryIntroductionPageMetrics.headerTileCornerRadius, style: .continuous)
	}
}

/// A page's title: 30 points bold at the default text size, centred, a
/// header for VoiceOver, which is moved to it once the page has come in.
struct StoryIntroductionPageTitle: View {

	let title: String

	@ScaledMetric(relativeTo: .title) private var size: CGFloat = StoryIntroductionPageMetrics.titleSize

	var body: some View {
		Text(verbatim: title)
			.font(.system(size: size, weight: .bold))
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.accessibilityAddTraits(.isHeader)
			.storyIntroductionTitleFocus()
	}
}
#endif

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
		#if os(iOS)
		.frame(maxWidth: .infinity, minHeight: StoryIntroductionPageMetrics.primaryButtonLabelMinHeight)
		#else
		.frame(maxWidth: .infinity)
		#endif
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
