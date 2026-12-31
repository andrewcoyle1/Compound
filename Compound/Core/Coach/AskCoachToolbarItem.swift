//
//  AskCoachToolbarItem.swift
//  Compound
//
//  The one way into the coach from a screen's toolbar, so every entry point looks and reads the
//  same, and is gone when the coach isn't offered (`CoachAccess`).
//

import SwiftUI

extension EnvironmentValues {
    /// Whether the app offers the coach. Set once, in `AppView`. A screen that isn't told offers nothing.
    @Entry var isCoachOn = false
}

struct AskCoachToolbarItem: ToolbarContent {

    @Environment(\.isCoachOn) private var isCoachOn

    var placement: ToolbarItemPlacement = .topBarTrailing
    let action: () -> Void

    var body: some ToolbarContent {
        if isCoachOn {
            ToolbarItem(placement: placement) {
                Button("Ask Coach", systemImage: Symbol.coach, action: action)
                    .accessibilityHint("Opens the coach about what this screen shows")
            }
        }
    }
}

/// A way into the coach outside a toolbar, such as a row or a menu item. Gone when the coach isn't
/// offered.
struct CoachEntry<Content: View>: View {

    @Environment(\.isCoachOn) private var isCoachOn

    @ViewBuilder let content: () -> Content

    var body: some View {
        if isCoachOn { content() }
    }
}
