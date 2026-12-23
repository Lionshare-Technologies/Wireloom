//
//  TopicsPreferencesParts.swift
//  Wireloom
//
//  Small parts of the Topics pane in Settings: the search field, the box a
//  list and its bar share, the + and − buttons under a list, a section's
//  heading and a keyword chip.
//

import AppKit
import SwiftUI

// MARK: - Search field

/// The system search field. (`searchable` would put it in the window's toolbar.)
struct TopicsPreferencesSearchField: NSViewRepresentable {

	@Binding var text: String

	func makeCoordinator() -> Coordinator {
		Coordinator(text: $text)
	}

	func makeNSView(context: Context) -> NSSearchField {
		let searchField = NSSearchField(frame: NSRect.zero)
		searchField.delegate = context.coordinator
		searchField.sendsSearchStringImmediately = true
		searchField.setAccessibilityLabel(TopicStrings.searchTopics)
		return searchField
	}

	func updateNSView(_ searchField: NSSearchField, context: Context) {
		context.coordinator.text = $text
		if searchField.stringValue != text {
			searchField.stringValue = text
		}
	}

	@MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {

		var text: Binding<String>

		init(text: Binding<String>) {
			self.text = text
		}

		func controlTextDidChange(_ notification: Notification) {
			guard let searchField = notification.object as? NSSearchField else {
				return
			}
			text.wrappedValue = searchField.stringValue
		}
	}
}

// MARK: - List box

/// A list with a bar under it, in one bordered box.
struct TopicsPreferencesListBox<ListContent: View, Bar: View>: View {

	private let list: ListContent
	private let bar: Bar

	private static var cornerRadius: CGFloat {
		6.0
	}

	init(@ViewBuilder list: () -> ListContent, @ViewBuilder bar: () -> Bar) {
		self.list = list()
		self.bar = bar()
	}

	var body: some View {
		VStack(spacing: 0.0) {
			list
			Divider()
			bar
				.frame(minHeight: 24.0)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
		.background(Color(nsColor: .controlBackgroundColor))
		.clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
		.overlay {
			RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
				.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1.0)
		}
	}
}

// MARK: - Add and remove

/// The + and − buttons under a list.
struct TopicsPreferencesAddRemoveButtons: View {

	let addLabel: String
	let removeLabel: String
	var canAdd = true
	let canRemove: Bool
	let add: () -> Void
	let remove: () -> Void

	var body: some View {
		HStack(spacing: 0.0) {
			button(symbolName: "plus", label: addLabel, action: add)
				.disabled(!canAdd)
			Divider()
				.frame(height: 14.0)
			button(symbolName: "minus", label: removeLabel, action: remove)
				.disabled(!canRemove)
		}
	}

	private func button(symbolName: String, label: String, action: @escaping () -> Void) -> some View {
		Button(action: action) {
			Image(systemName: symbolName)
				.frame(width: 26.0, height: 24.0)
				.contentShape(Rectangle())
		}
		.buttonStyle(.borderless)
		.help(label)
		.accessibilityLabel(Text(verbatim: label))
	}
}

// MARK: - Heading

struct TopicsPreferencesHeading: View {

	let title: String

	var body: some View {
		Text(verbatim: title)
			.font(.headline)
			.accessibilityAddTraits(.isHeader)
	}
}

// MARK: - Keyword chip

/// One keyword of a Wireloom topic: a capsule in the system fill.
struct TopicsPreferencesKeywordChip: View {

	let text: String

	var body: some View {
		Text(verbatim: text)
			.font(.callout)
			.multilineTextAlignment(.leading)
			.padding(.horizontal, 9.0)
			.padding(.vertical, 3.0)
			.background(Capsule(style: .continuous).fill(Color(nsColor: .tertiarySystemFill)))
	}
}
