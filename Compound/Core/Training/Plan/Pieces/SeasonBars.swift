//
//  SeasonBars.swift
//  Compound
//

import SwiftUI

/// Every week of a plan as a bar, as tall as its hours, and the races under it, or its first and last day without one. The picked week is black. A tap or a drag
/// picks one, where there is something to pick.
struct SeasonBars: View {
    let weeks: [PlanWeek]
    let races: [SeasonRace]
    let picked: Int?
    let wording: PlanWording
    var onPick: ((Int) -> Void)?

    @State private var width: CGFloat = 0

    private static let height: CGFloat = 140
    private static let shortest: CGFloat = 6

    private var most: Int { max(weeks.map(\.minutes).max() ?? 1, 1) }

    var body: some View {
        VStack(spacing: Spacing.s) {
            HStack(alignment: .bottom, spacing: Spacing.xxs) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { index, week in
                    Capsule()
                        .fill(index == picked ? Color.accentColor : .quietFill)
                        .frame(height: max(Self.shortest, Self.height * CGFloat(week.minutes) / CGFloat(most)))
                }
            }
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .bottom)
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .gesture(pick, isEnabled: onPick != nil)
            .reducedMotionAnimation(.plate, value: picked)
            AdaptiveStack(spacing: Spacing.s) {
                ForEach(Array(marks.enumerated()), id: \.offset) { index, mark in
                    if index > 0 { Spacer(minLength: 0) }
                    Text(verbatim: mark)
                }
            }
            .plateFont(.noteStrong)
            .foregroundStyle(.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.l)
        .plateSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("The plan's weeks"))
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityAdjustableAction { direction in
            guard let picked, let onPick else { return }
            switch direction {
            case .increment: onPick(min(picked + 1, weeks.count - 1))
            case .decrement: onPick(max(picked - 1, 0))
            @unknown default: break
            }
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    private var marks: [String] {
        guard races.isEmpty else { return races.map { "\($0.distance.shortTitle), \(wording.date($0.day))" } }
        guard let first = weeks.first?.monday, let last = weeks.last?.sunday else { return [] }
        return [wording.span(from: first, to: last)]
    }

    private var pick: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { touch in
            guard width > 0, !weeks.isEmpty else { return }
            let place = Int(touch.location.x / width * CGFloat(weeks.count))
            onPick?(min(max(place, 0), weeks.count - 1))
        }
    }

    private var spoken: String {
        guard let picked, weeks.indices.contains(picked) else { return "" }
        return "\(wording.date(weeks[picked].monday)), \(wording.spoken(weeks[picked].minutes))"
    }
}

#Preview {
    if let plan = RacePlan(.mock) {
        SeasonBars(weeks: plan.weeks.map(\.week), races: plan.season.mainRaces, picked: 8, wording: PlanWording()) { _ in }
            .padding()
            .background(Color.canvas)
    }
}
