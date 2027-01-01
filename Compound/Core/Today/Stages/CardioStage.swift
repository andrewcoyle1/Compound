//
//  CardioStage.swift
//  Compound
//
//  A swim, a ride or a run from the training plan, and the plan's week under it.
//

import SwiftUI

struct CardioStage: View {
    let cardio: TodayCardio
    let onSee: () -> Void
    let onNotToday: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let symbolWidth: CGFloat = 204

    var body: some View {
        Stage {
            StageTitle(title: cardio.title, lines: cardio.lines)
                .frame(maxWidth: .infinity, minHeight: StageMetrics.shortArt.height, alignment: .topLeading)
                .background(alignment: .trailing) {
                    // The largest words need the whole width.
                    if !dynamicTypeSize.isAccessibilitySize { symbol }
                }
        } actions: {
            if cardio.isDone {
                Button("See the Workout", action: onSee).buttonStyle(.plateQuietWide)
            } else {
                Button("See the Workout", systemImage: Symbol.nextField, action: onSee).buttonStyle(.platePrimaryStage)
                Button("Not Today", action: onNotToday).buttonStyle(.plateQuietStage)
            }
        }
    }

    private var symbol: some View {
        Image(systemName: cardio.sport.symbol)
            .resizable()
            .scaledToFit()
            .frame(width: Self.symbolWidth, height: StageMetrics.shortArt.height)
            .foregroundStyle(Color.doneMark)
            .offset(x: StageMetrics.bleed)
            .accessibilityHidden(true)
    }
}

/// "1:00 of 8:05 hours this week", and each session of the week as wide as it is long.
struct TodayPlanWeekPlate: View {
    let content: TodayRacePlan
    let action: () -> Void

    private static let bar: CGFloat = 30

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(spacing: Spacing.s) {
                    AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                        Text(verbatim: content.done).plateFont(.figureMini)
                        Text("of \(content.planned) hours this week").plateFont(.detailStrong)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: Symbol.forward).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                bars
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(content.done) of \(content.planned) hours this week"))
        .accessibilityHint(Text("Opens this week of your training plan"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }

    private var bars: some View {
        let total = max(content.bars.reduce(0) { $0 + $1.minutes }, 1)
        return GeometryReader { space in
            let room = space.size.width - Spacing.xs * CGFloat(max(content.bars.count - 1, 0))
            HStack(spacing: Spacing.xs) {
                ForEach(content.bars) { bar in
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .fill(Self.color(bar.state))
                        .frame(width: max(0, room * CGFloat(bar.minutes) / CGFloat(total)))
                }
            }
        }
        .frame(height: Self.bar)
    }

    private static func color(_ state: TodayRacePlan.Bar.State) -> Color {
        switch state {
        case .done: .doneMark
        case .today: .accentColor
        case .toCome: .quietFill
        }
    }
}

#Preview {
    ScrollView {
        VStack(spacing: PlateMetrics.gap) {
            if let plan = RacePlan(.mock), let week = plan.week(of: "2027-03-24") {
                let shown = RacePlanWeek(week, of: plan, record: nil, sessions: [])
                let today = TodayRacePlan(
                    shown, tomorrow: shown, today: "2027-03-24", thresholds: PlanThresholds(ftp: 200), wording: PlanWording(), hasProposal: false
                )
                if let cardio = today.cardio.first { CardioStage(cardio: cardio) { } onNotToday: { } }
                TodayPlanWeekPlate(content: today) { }
            }
        }
        .padding()
    }
    .background(Color.canvas)
}
