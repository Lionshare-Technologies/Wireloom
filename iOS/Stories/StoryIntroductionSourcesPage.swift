//
//  StoryIntroductionSourcesPage.swift
//  Wireloom
//
//  The introduction's Choose Your Sources page on iPhone and iPad
//  (Technotes/Wireloom11Design.md 1, page 4): the source picker's own
//  header, search, filters and list (`SourcePickerTopContent`,
//  `SourcePickerList`) inside the introduction's frame. The frame's bottom
//  button takes the place of the picker's bar: it adds what is selected, or
//  goes on without sources when nothing is. Skip is the frame's.
//

import SwiftUI

struct StoryIntroductionSourcesPage: View {

	/// Called when adding sources starts and ends, so the frame can disable Back and Skip meanwhile.
	let subscribingDidChange: (Bool) -> Void
	/// Called when the page is finished with: sources were added, or the
	/// reader went on without any.
	let done: () -> Void

	@State private var model = SourceSelectionModel()
	@State private var state = SourcePickerState()

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize
	@Environment(\.verticalSizeClass) private var verticalSizeClass

	var body: some View {
		picker
			.frame(maxWidth: StoryIntroductionPageMetrics.maxContentWidth)
			.frame(maxWidth: .infinity)
			.background(SourcePickerColors.listBackground)
			.safeAreaInset(edge: .bottom, spacing: 0.0) {
				// The list is always longer than the page: the bar keeps its material.
				StoryIntroductionButtonBar(showsMaterial: true) {
					StoryIntroductionPrimaryButton(title: buttonTitle, isWorking: model.isSubscribing, action: buttonWasPressed)
						.disabled(model.isSubscribing)
				}
			}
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
				subscribingDidChange(model.isSubscribing)
			}
			.onDisappear {
				subscribingDidChange(false)
			}
	}
}

private extension StoryIntroductionSourcesPage {

	var picker: some View {
		VStack(spacing: 0.0) {
			if !scrollsTopContent {
				SourcePickerTopContent(mode: .onboarding, model: model, state: state)
			}
			SourcePickerList(mode: .onboarding, model: model, state: state, includesTopContent: scrollsTopContent)
		}
	}

	/// With large text, in landscape on iPhone, or on a short page, there is
	/// no room to keep the header, search, strip and chips above the list,
	/// so they scroll with it (as in `SourcePickerView`).
	var scrollsTopContent: Bool {
		if dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact {
			return true
		}
		return state.tallestHeight > 0.0 && state.tallestHeight < SourcePickerMetrics.minimumHeightForFixedTop
	}

	/// "Add 4 Sources" while any are selected, counted as the picker's own
	/// button counts them; "Continue Without Sources" while none is.
	var buttonTitle: String {
		if model.selectedCount > 0 {
			return SourceCatalogStrings.addSourcesButtonTitle(count: model.selectedCount)
		}
		return SourceCatalogStrings.continueWithoutSourcesTitle
	}

	var failuresBinding: Binding<Bool> {
		Binding {
			state.isShowingFailures
		} set: { isShowing in
			state.isShowingFailures = isShowing
		}
	}

	func buttonWasPressed() {
		guard model.selectedCount > 0 else {
			done()
			return
		}
		subscribe()
	}

	/// Adds everything selected. With no failures the page is finished;
	/// otherwise the failures are listed first.
	func subscribe() {
		Task { @MainActor in
			await model.subscribe()
			if model.failures.isEmpty {
				done()
			} else {
				state.isShowingFailures = true
			}
		}
	}

	/// After Done on the list of failures. When some sources were added the
	/// page is finished. When none were, it stays, with the sources that
	/// failed still selected, so the reader can try again or change the selection.
	func failuresWereDismissed() {
		if model.subscribedCount > 0 {
			done()
		}
	}
}
