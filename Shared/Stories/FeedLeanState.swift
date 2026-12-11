//
//  FeedLeanState.swift
//  Wireloom
//
//  A feed's lean label as the pickers show it, and what the user can do
//  with it: choose a position, confirm a suggestion, or clear the label.
//

import Foundation
import Account

enum FeedLeanState: Hashable, Sendable {
	/// The feed has no label.
	case none
	/// The label came from the starter table and the user has not confirmed it.
	case suggested(LeanScalePosition)
	/// The user chose the label, or confirmed a suggestion.
	case chosen(LeanScalePosition)

	var position: LeanScalePosition? {
		switch self {
		case .none:
			nil
		case .suggested(let position), .chosen(let position):
			position
		}
	}

	var isSuggested: Bool {
		switch self {
		case .suggested:
			true
		case .none, .chosen:
			false
		}
	}

	/// One short sentence that says where the label came from.
	var statusText: String {
		switch self {
		case .none:
			NSLocalizedString("No label.", comment: "Lean picker status: the feed has no lean label")
		case .suggested:
			NSLocalizedString("Suggested by Wireloom. Not confirmed yet.", comment: "Lean picker status: the label is a suggestion the user has not confirmed")
		case .chosen:
			NSLocalizedString("Set by you.", comment: "Lean picker status: the user chose the label")
		}
	}

	/// The label's name with its status, such as "Lean Left, suggested", for lists and VoiceOver.
	var summaryText: String {
		switch self {
		case .none:
			return NSLocalizedString("No Label", comment: "Shown where a feed or a story’s source has no lean label")
		case .suggested(let position):
			let format = NSLocalizedString("%@, suggested", comment: "A lean label that is a suggestion, such as “Lean Left, suggested”")
			return String.localizedStringWithFormat(format, position.name)
		case .chosen(let position):
			return position.name
		}
	}
}

@MainActor extension Feed {

	var leanState: FeedLeanState {
		guard let label = leanLabel, label.axisID == LeanScalePosition.axisID, let position = LeanScalePosition(positionID: label.positionID) else {
			return .none
		}
		switch label.source {
		case .suggested:
			return .suggested(position)
		case .user:
			return .chosen(position)
		}
	}

	/// The user chose `position`. Choosing the suggested position confirms it.
	func chooseLean(_ position: LeanScalePosition) {
		let label = FeedLeanLabel(axisID: LeanScalePosition.axisID, positionID: position.positionID, source: .user)
		if leanLabel != label {
			leanLabel = label
		}
	}

	/// Makes a suggested label the user's own. Does nothing when the label is not a suggestion.
	func confirmSuggestedLean() {
		if case .suggested(let position) = leanState {
			chooseLean(position)
		}
	}

	/// Removes the label, and keeps a suggestion from putting one back.
	func clearLean() {
		guard leanLabel != nil else {
			return
		}
		removeLeanLabelByUser()
	}
}
