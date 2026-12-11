//
//  TopStoriesWidget.swift
//  Wireloom Widget Extension
//
//  The Top Stories widget: the leading stories with two or more sources,
//  each with its headline, its source count and its coverage bar. It is
//  built like the Unread, Today and Starred widgets, and like them it only
//  reads what the app wrote.
//

import WidgetKit
import SwiftUI

struct TopStoriesWidget: Widget {
	let kind: String = "io.lionsharetech.Wireloom.TopStoriesWidget"

	var body: some WidgetConfiguration {

		return StaticConfiguration(kind: kind, provider: Provider(), content: { entry in
			TopStoriesWidgetView(entry: entry)
				.frame(maxHeight: .infinity, alignment: .top)
				.containerBackground(for: .widget) {
					Color.clear
				}
				.clipped()
		})
		.configurationDisplayName(Text("label.text.top-stories", comment: "Top Stories"))
		.description(Text("label.text.top-stories-widget-description", comment: "A description of the Top Stories widget."))
		.supportedFamilies([.systemMedium, .systemLarge])
	}
}

struct TopStoriesWidgetView: View {
	@Environment(\.widgetFamily) var family: WidgetFamily
	@Environment(\.sizeCategory) var sizeCategory: ContentSizeCategory

	var entry: Provider.Entry

	var body: some View {
		if stories.isEmpty {
			noStories
				.widgetURL(WidgetDeepLink.stories.url)
		} else {
			VStack {
				HStack(alignment: .center) {
					storiesImage
						.layoutPriority(1)
					Text("label.text.top-stories", comment: "Top Stories")
						.font(.caption2)
						.bold()
						.lineLimit(1)
						.minimumScaleFactor(0.8)
						.fixedSize(horizontal: false, vertical: true)
						.layoutPriority(1)
					Spacer()
						.layoutPriority(0)
					if totalStoryCount - maxCount() > 0 {
						Text(verbatim: totalStoryCount.formatted())
							.font(.caption2)
							.bold()
							.foregroundColor(.secondary)
							.lineLimit(1)
							.minimumScaleFactor(0.8)
							.fixedSize(horizontal: false, vertical: true)
					}
				}
				.widgetURL(WidgetDeepLink.stories.url)
				Divider()
				ForEach(stories.prefix(maxCount())) { story in
					StoryItemView(story: story,
								  deepLink: WidgetDeepLink.storyArticle(id: story.articleID, accountID: story.accountID).url)
				}
				Spacer()
			}
			.padding(.vertical, 2)
		}
	}

	var stories: [WidgetStory] {
		entry.widgetData.topStories ?? []
	}

	var totalStoryCount: Int {
		max(entry.widgetData.totalStoryCount ?? 0, stories.count)
	}

	var storiesImage: some View {
		Image(systemName: "square.stack.3d.up.fill")
			.resizable()
			.scaledToFit()
			.frame(width: WidgetLayout.titleImageSize, height: WidgetLayout.titleImageSize, alignment: .top)
			.foregroundColor(.accentColor)
	}

	func maxCount() -> Int {
		var reduceAccessibilityCount: Int = 0
		if SizeCategories().isSizeCategoryLarge(category: sizeCategory) {
			reduceAccessibilityCount = 1
		}

		let familyCount = family == .systemLarge ? 7 : 3
		return stories.count >= familyCount ? (familyCount - reduceAccessibilityCount) : stories.count
	}

	var noStories: some View {
		VStack(alignment: .center) {
			Spacer()
			Image(systemName: "square.stack.3d.up.fill")
				.resizable()
				.scaledToFit()
				.foregroundColor(.accentColor)
				.frame(width: 30)

			Text("label.text.top-stories", comment: "Top Stories")
				.font(.headline)
				.foregroundColor(.primary)

			Text("label.text.top-stories-no-stories", comment: "There are no stories with two or more sources yet.")
				.font(.caption)
				.foregroundColor(.gray)
			Spacer()
		}
		.multilineTextAlignment(.center)
		.padding()
	}
}
