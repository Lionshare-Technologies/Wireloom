//
//  MarkReadBehavior+Description.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 12/5/26.
//

import Foundation

extension MarkReadBehavior: CustomStringConvertible {

	var description: String {
		switch self {
		case .manual:
			NSLocalizedString("Manually only", comment: "Mark as Read setting: articles are marked read only by the user")
		case .selection:
			NSLocalizedString("When selected", comment: "Mark as Read setting: articles are marked read when selected")
		case .selectionAndShown:
			NSLocalizedString("When opened or shown in the Timeline", comment: "Mark as Read setting: articles are marked read when opened, or once their row has been shown in the article list for a second")
		}
	}
}
