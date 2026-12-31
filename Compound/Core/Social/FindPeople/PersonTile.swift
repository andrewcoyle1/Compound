//
//  PersonTile.swift
//  Compound
//

import SwiftUI

/// Someone to follow: their face, a line on who they are to you, and one button.
struct PersonTile: View {
    let user: UserModel
    let detail: String
    /// Nil for the reader, who has no button.
    let state: FollowState?
    let onPerson: () -> Void
    let onFollow: () -> Void

    private var name: String { user.commonNameCalculated ?? user.fullNameCalculated ?? String(localized: "Unknown") }

    var body: some View {
        VStack(spacing: Spacing.m) {
            Button(action: onPerson) {
                VStack(spacing: Spacing.xs) {
                    PersonFace(name: name, imageUrl: user.profileImageNameCalculated, hue: SharedBar.hue(for: user.userId), size: 64)
                    Text(verbatim: name).plateFont(.plateTitle).lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: detail)
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            Spacer(minLength: 0)
            if let state {
                Button(action: onFollow) {
                    Text(verbatim: state.title(isPrivate: user.isPrivate == true)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .buttonStyle(PickStyle(isPicked: state == .follow, isWide: true, isOnCanvas: false))
                .accessibilityLabel("\(state.title(isPrivate: user.isPrivate == true)), \(name)")
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxHeight: .infinity)
        .plateSurface()
    }
}

extension FollowState {
    /// What the button says. A private profile is asked, not followed.
    func title(isPrivate: Bool) -> String {
        switch self {
        case .follow where isPrivate: String(localized: "Ask to Follow")
        case .follow: String(localized: "Follow")
        case .following: String(localized: "Following")
        case .requested: String(localized: "Asked")
        }
    }
}
