//
//  StoryIntroductionTopicsPage.swift
//  Wireloom
//
//  The introduction's Follow Topics page on iPhone and iPad
//  (Technotes/Wireloom11Design.md 1, page 5): the header, Wireloom's topics
//  as chips that wrap and are centred, and where more can be followed.
//  Tapping a chip follows or unfollows its topic at once (`TopicStore`), so
//  the page has nothing to save: its button and Skip both just go on.
//

import UIKit
import SwiftUI
import StoryKit

struct StoryIntroductionTopicsPage: View {

	/// True in the Welcome Tour, where the last button always reads Done.
	var alwaysReadsDone = false
	let done: () -> Void

	var body: some View {
		StoryIntroductionPageLayout {
			VStack(spacing: 0.0) {
				StoryIntroductionPageHeader(symbolName: "number", title: StoryIntroductionTopicsPage.title, text: StoryIntroductionTopicsPage.text)
				chips
				note
			}
		} buttons: {
			StoryIntroductionPrimaryButton(title: buttonTitle, action: done)
		}
	}
}

private extension StoryIntroductionTopicsPage {

	static let chipSpacing: CGFloat = 8.0
	static let noteTopPadding: CGFloat = 18.0

	static var title: String {
		NSLocalizedString("Follow Topics", comment: "Introduction: title of the page where the reader picks topics to follow")
	}

	static var text: String {
		NSLocalizedString("Pick the subjects you care about. Stories can then be filtered to just these.", comment: "Introduction, Follow Topics: the text under the title")
	}

	static var noteText: String {
		NSLocalizedString("You can follow more, make your own, and choose which ones notify you, in Settings › Topics.", comment: "Introduction, Follow Topics: note under the topics, naming where topics are in Settings")
	}

	/// "Follow 1 Topic", "Follow 4 Topics".
	static func followButtonTitle(count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Follow 1 Topic", comment: "Introduction, Follow Topics: the button when one topic is followed")
		}
		let format = NSLocalizedString("Follow %d Topics", comment: "Introduction, Follow Topics: the button; %d is the number of topics followed")
		return String.localizedStringWithFormat(format, count)
	}

	var store: TopicStore {
		TopicStore.shared
	}

	/// How many of the topics on the page are followed.
	var followedCount: Int {
		store.builtInTopics.filter { store.isFollowed($0) }.count
	}

	var buttonTitle: String {
		let count = followedCount
		if count > 0 && !alwaysReadsDone {
			return StoryIntroductionTopicsPage.followButtonTitle(count: count)
		}
		return NSLocalizedString("Done", comment: "Done")
	}

	var chips: some View {
		StoryIntroductionChipLayout(spacing: StoryIntroductionTopicsPage.chipSpacing) {
			ForEach(store.builtInTopics) { topic in
				StoryIntroductionTopicChip(name: topic.name, isFollowed: store.isFollowed(topic)) {
					store.setFollowed(!store.isFollowed(topic), for: topic)
				}
			}
		}
		.frame(maxWidth: .infinity)
	}

	var note: some View {
		Text(verbatim: StoryIntroductionTopicsPage.noteText)
			.font(.footnote)
			.foregroundStyle(.secondary)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity)
			.padding(.top, StoryIntroductionTopicsPage.noteTopPadding)
	}
}

// MARK: - Chip

/// A topic: a capsule with its name, filled with the accent colour and with
/// a checkmark before the name when the topic is followed.
private struct StoryIntroductionTopicChip: View {

	let name: String
	let isFollowed: Bool
	let toggle: () -> Void

	private static let minimumHeight: CGFloat = 36.0
	private static let horizontalPadding: CGFloat = 14.0
	private static let verticalPadding: CGFloat = 6.0

	var body: some View {
		Button(action: toggle) {
			label
		}
		.buttonStyle(.plain)
		.accessibilityAddTraits(isFollowed ? .isSelected : [])
	}

	private var label: some View {
		HStack(spacing: 5.0) {
			if isFollowed {
				Image(systemName: "checkmark")
					.font(.footnote.weight(.bold))
					.accessibilityHidden(true)
			}
			Text(verbatim: name)
				.font(.subheadline.weight(.medium))
				.multilineTextAlignment(.center)
				.fixedSize(horizontal: false, vertical: true)
		}
		.foregroundStyle(isFollowed ? Color.white : Color.primary)
		.padding(.horizontal, StoryIntroductionTopicChip.horizontalPadding)
		.padding(.vertical, StoryIntroductionTopicChip.verticalPadding)
		.frame(minHeight: StoryIntroductionTopicChip.minimumHeight)
		.background(Capsule(style: .continuous).fill(fill))
		.contentShape(Capsule(style: .continuous))
	}

	private var fill: Color {
		isFollowed ? SummaryPanelColors.accent : Color(uiColor: UIColor.tertiarySystemFill)
	}
}

// MARK: - Layout

/// Lays its subviews out in rows, each as many as fit the width, `spacing`
/// apart both ways, every row centred. A subview wider than the width gets
/// the whole width and a row of its own.
struct StoryIntroductionChipLayout: Layout {

	var spacing: CGFloat = 8.0

	private struct Row {
		var indices = [Int]()
		var sizes = [CGSize]()
		var width: CGFloat = 0.0
		var height: CGFloat = 0.0
	}

	func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
		let rows = makeRows(subviews: subviews, maxWidth: proposal.width)
		let widestRow = rows.map(\.width).max() ?? 0.0
		return CGSize(width: widestRow, height: totalHeight(of: rows))
	}

	func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
		let rows = makeRows(subviews: subviews, maxWidth: bounds.width)
		var y = bounds.minY
		for row in rows {
			var x = bounds.minX + max(0.0, (bounds.width - row.width) / 2.0)
			for (index, size) in zip(row.indices, row.sizes) {
				let origin = CGPoint(x: x, y: y + ((row.height - size.height) / 2.0))
				subviews[index].place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(size))
				x += size.width + spacing
			}
			y += row.height + spacing
		}
	}

	private func totalHeight(of rows: [Row]) -> CGFloat {
		guard !rows.isEmpty else {
			return 0.0
		}
		let heights = rows.reduce(0.0) { $0 + $1.height }
		return heights + (spacing * CGFloat(rows.count - 1))
	}

	/// `maxWidth` nil means any width: everything goes in one row.
	private func makeRows(subviews: Subviews, maxWidth: CGFloat?) -> [Row] {
		let availableWidth = maxWidth ?? CGFloat.infinity
		let sizeProposal = ProposedViewSize(width: maxWidth, height: nil)
		var rows = [Row]()
		var row = Row()
		for index in subviews.indices {
			let size = subviews[index].sizeThatFits(sizeProposal)
			let widthWithSubview = row.indices.isEmpty ? size.width : row.width + spacing + size.width
			if !row.indices.isEmpty && widthWithSubview > availableWidth {
				rows.append(row)
				row = Row()
				row.width = size.width
			} else {
				row.width = widthWithSubview
			}
			row.indices.append(index)
			row.sizes.append(size)
			row.height = max(row.height, size.height)
		}
		if !row.indices.isEmpty {
			rows.append(row)
		}
		return rows
	}
}
