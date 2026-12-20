//
//  SourcePickerView.swift
//  Wireloom
//
//  The source picker (Technotes/PrePublishDesign.md 3; approved frames 3a
//  to 3g): one view for onboarding's Choose Your Sources step and for Add
//  Feed's Browse Sources, on iPhone, iPad and Mac. From the top: the header
//  (onboarding only), search, the balance strip, the
//  category chips, the sources, and a pinned bar with Skip for Now or
//  Cancel and Subscribe. Its selection and subscribing are in
//  `SourceSelectionModel`; this folder holds only views.
//

import SwiftUI

struct SourcePickerView: View {

	let mode: SourcePickerMode
	/// Called when subscribing starts and ends, so whatever is around the
	/// picker (Add Feed's switch) can be disabled meanwhile.
	var subscribingDidChange: ((Bool) -> Void)?
	/// Called when the picker is finished with: Skip for Now, Cancel, or
	/// after subscribing. The presenter closes it.
	let close: () -> Void

	@State private var model = SourceSelectionModel()
	@State private var state = SourcePickerState()

	#if os(iOS)
	@Environment(\.dynamicTypeSize) private var dynamicTypeSize
	@Environment(\.verticalSizeClass) private var verticalSizeClass
	#endif

	var body: some View {
		content
			.tint(SummaryPanelColors.accent)
			.onGeometryChange(for: CGFloat.self) { proxy in
				proxy.size.height
			} action: { newHeight in
				state.tallestHeight = max(state.tallestHeight, newHeight)
			}
			.sheet(isPresented: failuresBinding, onDismiss: failuresWereDismissed) {
				SourcePickerFailuresSheet(failures: model.failures) {
					state.isShowingFailures = false
				}
			}
			.interactiveDismissDisabled(model.isSubscribing)
			.onChange(of: model.isSubscribing) {
				subscribingDidChange?(model.isSubscribing)
			}
	}
}

private extension SourcePickerView {

	#if os(macOS)
	var content: some View {
		VStack(spacing: 0.0) {
			SourcePickerTopContent(mode: mode, model: model, state: state)
			SourcePickerList(mode: mode, model: model, state: state, includesTopContent: false)
			bottomBar
		}
	}
	#else
	var content: some View {
		VStack(spacing: 0.0) {
			if !scrollsTopContent {
				SourcePickerTopContent(mode: mode, model: model, state: state)
			}
			SourcePickerList(mode: mode, model: model, state: state, includesTopContent: scrollsTopContent)
		}
		.background(SourcePickerColors.listBackground)
		.safeAreaInset(edge: .bottom, spacing: 0.0) {
			bottomBar
		}
	}

	/// With large text, in landscape on iPhone, or in a short sheet, there is
	/// no room to keep the header, search, strip and chips above the list,
	/// so they scroll with it.
	var scrollsTopContent: Bool {
		if dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact {
			return true
		}
		return state.tallestHeight > 0.0 && state.tallestHeight < SourcePickerMetrics.minimumHeightForFixedTop
	}
	#endif

	var bottomBar: some View {
		SourcePickerBottomBar(mode: mode, model: model, leadingAction: close, subscribe: subscribe)
	}

	var failuresBinding: Binding<Bool> {
		Binding {
			state.isShowingFailures
		} set: { isShowing in
			state.isShowingFailures = isShowing
		}
	}

	/// Subscribes to everything selected. With no failures the picker is
	/// finished; otherwise the failures are listed first.
	func subscribe() {
		Task { @MainActor in
			await model.subscribe()
			if model.failures.isEmpty {
				close()
			} else {
				state.isShowingFailures = true
			}
		}
	}

	/// After Done on the list of failures. When some sources were added the
	/// picker is finished. When none were, it stays, with the sources that
	/// failed still selected, so the user can try again or change the selection.
	func failuresWereDismissed() {
		if model.subscribedCount > 0 {
			close()
		}
	}
}

// MARK: - Bottom bar

/// Skip for Now or Cancel, and Subscribe. While subscribing, the button
/// gives way to a progress bar with "Subscribing… 3 of 8".
private struct SourcePickerBottomBar: View {

	let mode: SourcePickerMode
	let model: SourceSelectionModel
	let leadingAction: () -> Void
	let subscribe: () -> Void

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		#if os(macOS)
		HStack(spacing: 12.0) {
			leadingButton
			Spacer(minLength: 12.0)
			trailingContent
		}
		.controlSize(.large)
		.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
		.padding(.vertical, SourcePickerMetrics.bottomBarVerticalPadding)
		#else
		barLayout
			.padding(.horizontal, SourcePickerMetrics.horizontalMargin)
			.padding(.vertical, SourcePickerMetrics.bottomBarVerticalPadding)
			.frame(maxWidth: .infinity)
			.background(Material.bar)
			.overlay(alignment: .top) {
				Divider()
			}
		#endif
	}

	#if os(iOS)
	/// At the accessibility text sizes the two are stacked, so the button keeps its full title.
	@ViewBuilder private var barLayout: some View {
		if dynamicTypeSize.isAccessibilitySize {
			VStack(spacing: 10.0) {
				trailingContent
				leadingButton
			}
		} else {
			HStack(spacing: 14.0) {
				leadingButton
				trailingContent
			}
		}
	}
	#endif

	private var leadingTitle: String {
		mode == .onboarding ? SourceCatalogStrings.skipForNowTitle : SourceCatalogStrings.cancelTitle
	}

	private var subscribeTitle: String {
		model.selectedCount == 0 ? SourceCatalogStrings.subscribeTitle : SourceCatalogStrings.subscribeButtonTitle(count: model.selectedCount)
	}

	private var leadingButton: some View {
		Button(action: leadingAction) {
			Text(verbatim: leadingTitle)
		}
		#if os(iOS)
		.buttonStyle(.borderless)
		#endif
		.keyboardShortcut(.cancelAction)
		.disabled(model.isSubscribing)
	}

	@ViewBuilder private var trailingContent: some View {
		if model.isSubscribing {
			SourcePickerProgress(completed: model.completedCount, total: model.totalCount)
		} else {
			subscribeButton
		}
	}

	private var subscribeButton: some View {
		Button(action: subscribe) {
			Text(verbatim: subscribeTitle)
				#if os(iOS)
				.frame(maxWidth: .infinity)
				#endif
		}
		.buttonStyle(.borderedProminent)
		#if os(iOS)
		.controlSize(.large)
		.buttonBorderShape(.capsule)
		#endif
		.keyboardShortcut(.defaultAction)
		.disabled(model.selectedCount == 0)
	}
}

/// "Subscribing… 3 of 8" over a determinate progress bar.
private struct SourcePickerProgress: View {

	let completed: Int
	let total: Int

	var body: some View {
		VStack(spacing: 8.0) {
			Text(verbatim: SourceCatalogStrings.progressText(completed: completed, total: total))
				.font(SourcePickerMetrics.progressFont)
				.monospacedDigit()
			ProgressView(value: Double(min(completed, shownTotal)), total: Double(shownTotal))
				.progressViewStyle(.linear)
		}
		#if os(macOS)
		.frame(maxWidth: SourcePickerMetrics.progressMaximumWidth)
		#else
		.frame(maxWidth: .infinity)
		#endif
		.accessibilityElement(children: .combine)
	}

	private var shownTotal: Int {
		max(total, 1)
	}
}

// MARK: - Failures

/// The sources that could not be added, each with its reason, and Done.
/// Also shown by the introduction's Choose Your Sources page on iPhone and
/// iPad (StoryIntroductionSourcesPage.swift).
struct SourcePickerFailuresSheet: View {

	let failures: [SourceSelectionModel.Failure]
	let done: () -> Void

	var body: some View {
		#if os(macOS)
		VStack(alignment: .leading, spacing: 0.0) {
			Text(verbatim: title)
				.font(.headline)
				.accessibilityAddTraits(.isHeader)
				.padding(20.0)
			List(failures) { failure in
				SourcePickerFailureRow(failure: failure)
			}
			Divider()
			HStack {
				Spacer()
				Button(action: done) {
					Text(verbatim: SourceCatalogStrings.doneTitle)
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 420.0, height: 320.0)
		#else
		NavigationStack {
			List(failures) { failure in
				SourcePickerFailureRow(failure: failure)
			}
			.navigationTitle(Text(verbatim: title))
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					Button(action: done) {
						Text(verbatim: SourceCatalogStrings.doneTitle)
					}
				}
			}
		}
		.presentationDetents([.medium, .large])
		#endif
	}

	private var title: String {
		SourceCatalogStrings.failureSummary(count: failures.count)
	}
}

/// "The Example Times: World", and under it why it could not be added.
private struct SourcePickerFailureRow: View {

	let failure: SourceSelectionModel.Failure

	var body: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			Text(verbatim: SourceCatalogStrings.feedName(sourceName: failure.sourceName, feedTitle: failure.feedTitle))
			Text(verbatim: failure.reason)
				.font(.footnote)
				.foregroundStyle(.secondary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.accessibilityElement(children: .combine)
	}
}
