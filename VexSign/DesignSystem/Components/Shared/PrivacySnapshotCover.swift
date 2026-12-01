//  PrivacySnapshotCover.swift
//  VexSign

import SwiftUI

struct PrivacySnapshotCover: View {
	var body: some View {
		ZStack {
			Theme.background
				.ignoresSafeArea()

			Image("LaunchLogo")
				.resizable()
				.scaledToFit()
				.frame(width: 96, height: 96)
		}
		.allowsHitTesting(false)
		.accessibilityHidden(true)
		// No transition: it has to be on screen for the snapshot, not fade in
		// while the snapshot is taken.
		.transition(.identity)
	}
}
