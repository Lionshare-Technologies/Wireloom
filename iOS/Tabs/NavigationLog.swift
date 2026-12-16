//
//  NavigationLog.swift
//  Wireloom
//
//  Diagnostics for the first device builds of one navigation stack per tab
//  (Technotes/iOSNavigation.md): tab selection, pushes and pops, the
//  navigation controller delegate’s calls, closes, deferred stack changes,
//  presentations and restoration. Each line is logged at notice level in the
//  "Navigation" category and printed with the prefix NAV, since the Xcode
//  console did not always show the Logger lines. Removed in stage 6.
//

import os
import RSCore

enum NavigationLog {

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "Navigation")

	static func log(_ message: String) {
		logger.notice("\(message, privacy: .public)")
		print("NAV \(message)")
	}
}
