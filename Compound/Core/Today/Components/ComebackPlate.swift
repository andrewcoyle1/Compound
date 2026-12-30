//
//  ComebackPlate.swift
//  Compound
//
//  The two weeks up to today after a long gap, in place of a week that would only show a zero.
//

import SwiftUI

struct ComebackPlate: View {
    let comeback: TodayComeback
    /// Weeks in a row, at the user's best.
    let bestStreak: Int

    private static let blockHeight: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("\(comeback.daysOff) days off")
                .plateFont(.plateTitle)
            HStack(spacing: Spacing.xs) {
                ForEach(comeback.days) { day in
                    block(day)
                }
            }
            .frame(height: Self.blockHeight)
            .accessibilityHidden(true)
            if bestStreak > 1 {
                Label("Your best streak is still \(bestStreak) weeks", systemImage: Symbol.streak)
                    .plateFont(.detail)
                    .foregroundStyle(.inkPrimary)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    private func block(_ day: TodayComeback.Day) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                .fill(.quietFill)
            RisingBar(fraction: day.hasTrained ? 1 : 0, index: day.id, color: Color.Metric.workouts, radius: Radius.s)
            if day.id == comeback.days.count - 1 {
                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                    .strokeBorder(.tint, lineWidth: PlateMetrics.ring)
            }
        }
    }
}

extension TodayComeback {
    static var mock: TodayComeback {
        TodayComeback(daysOff: 10, days: (0..<daysShown).map { Day(id: $0, hasTrained: $0 < 3) })
    }
}

#Preview {
    ComebackPlate(comeback: .mock, bestStreak: 9)
        .padding()
        .background(Color.canvas)
}
