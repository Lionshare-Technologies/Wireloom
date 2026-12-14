//
//  SubscriptionsPlaceholderView.swift
//  Wireloom
//
//  Stands in for the Subscriptions view until it is built. Shown when the
//  Subscriptions sidebar entry is selected (Mac).
//

import SwiftUI

struct SubscriptionsPlaceholderView: View {

	var body: some View {
		ContentUnavailableView(NSLocalizedString("Subscriptions", comment: "Subscriptions sidebar entry title"), systemImage: "gauge.with.needle")
	}
}
