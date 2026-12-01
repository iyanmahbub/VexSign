//  WebThemeMotion.swift
//  VexSign

import SwiftUI

struct VexSignWebMotionModifier: ViewModifier {
    @ObservedObject private var appearance = AppearanceStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var highlightPhase = false

    private var isEnabled: Bool {
        appearance.isFlare && appearance.animationsEnabled && !reduceMotion
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if isEnabled {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [.clear, Theme.websiteAccent.opacity(0.72), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 220, height: 2)
                        .blur(radius: 0.4)
                        .offset(x: highlightPhase ? proxy.size.width : -240)
                        .animation(
                            .easeInOut(duration: 2.8).repeatForever(autoreverses: false),
                            value: highlightPhase
                        )
                    }
                    .frame(height: 2)
                    .clipped()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .onAppear { highlightPhase = true }
                }
            }
    }
}

extension View {
    func vexSignWebMotion() -> some View {
        modifier(VexSignWebMotionModifier())
    }
}
