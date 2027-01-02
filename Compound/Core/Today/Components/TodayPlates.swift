//
//  TodayPlates.swift
//  Compound
//
//  What goes under Today's stage.
//

import SwiftUI

/// A line about something elsewhere, across the screen: last week, or a connection to make.
struct TodayLinkPlate<Leading: View>: View {
    let title: String
    let detail: String
    let action: () -> Void
    @ViewBuilder let leading: Leading

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                leading
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: title)
                        .plateFont(.plateTitle)
                    Text(verbatim: detail)
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }
}

/// A symbol in a circle, at the front of a `TodayLinkPlate`.
struct TodayLinkSymbol: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .plateFont(.action)
            .foregroundStyle(.inkPrimary)
            // Its circle stays the same size.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: ControlSize.thumbnail, height: ControlSize.thumbnail)
            .background(.quietFill, in: .circle)
            .accessibilityHidden(true)
    }
}

/// The first few people who trained today, one face over the next.
struct TodayFaces: View {
    let friends: [UserModel]
    static let shown = 3

    var body: some View {
        HStack(spacing: -Spacing.s) {
            ForEach(friends.prefix(Self.shown), id: \.userId) { friend in
                // A ring of the plate's own color keeps one face clear of the next.
                UserAvatarView(imageUrl: friend.profileImageNameCalculated, size: ControlSize.thumbnail)
                    .padding(Spacing.xxs)
                    .background(Color.surface, in: .circle)
            }
        }
    }
}

#Preview {
    VStack(spacing: PlateMetrics.gap) {
        TodayLinkPlate(title: "Last Week", detail: "4 of 4 workouts · 2 PRs") { } leading: { TodayLinkSymbol(symbol: Symbol.week) }
        TodayLinkPlate(title: "Sam trained today", detail: "Say well done") { } leading: { TodayFaces(friends: UserModel.mocks) }
    }
    .padding()
    .background(Color.canvas)
}
