//
//  CoverageGapsTipView.swift
//  Wireloom
//
//  The one-time tip above the Coverage Gaps list
//  (Technotes/CoverageGapsDesign.md 10.6): "Compared with Your Sources",
//  with the sentence that explains the counts, and a close button. Shown
//  while Coverage Gaps is unlocked and lists at least one row, until it is
//  closed; after that never again. A plain card, no TipKit.
//

import SwiftUI

/// Whether the tip has been closed, kept in user defaults.
@MainActor enum CoverageGapsTip {

	private static let dismissedKey = "coverageGapsTipDismissed"

	static var isDismissed: Bool {
		get {
			UserDefaults.standard.bool(forKey: dismissedKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: dismissedKey)
		}
	}

	/// Shown in Coverage Gaps while it is unlocked and lists at least one row, until closed.
	static func isShown(isCoverageGapsList: Bool, rowCount: Int) -> Bool {
		isCoverageGapsList && rowCount > 0 && !isDismissed && CoverageGapModel.shared.isUnlocked
	}
}

/// The tip: the Coverage Gaps symbol, the title, the sentence, and a close button.
struct CoverageGapsTipView: View {

	let dismiss: () -> Void

	var body: some View {
		HStack(alignment: .top, spacing: 12.0) {
			Image(systemName: CoverageGapStrings.badgeSymbolName)
				.font(Font.title2)
				.foregroundStyle(SummaryPanelColors.accent)
				.accessibilityHidden(true)
			texts
			closeButton
		}
		.padding(SummaryPanelMetrics.cardPadding)
		.background {
			RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
		.padding(.horizontal, 12.0)
		.padding(.vertical, 8.0)
	}

	private var texts: some View {
		VStack(alignment: .leading, spacing: 4.0) {
			Text(verbatim: CoverageGapStrings.tipTitle)
				.font(Font.subheadline.weight(.semibold))
				.foregroundStyle(Color.primary)
				.accessibilityAddTraits(.isHeader)
			Text(verbatim: CoverageGapStrings.tipMessage)
				.font(Font.subheadline)
				.foregroundStyle(Color.secondary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityElement(children: .combine)
	}

	private var closeButton: some View {
		Button(action: dismiss) {
			Image(systemName: "xmark")
				.font(Font.footnote.weight(.semibold))
				.foregroundStyle(Color.secondary)
				.padding(4.0)
				.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text(verbatim: CoverageGapStrings.dismissTipTitle))
	}
}
