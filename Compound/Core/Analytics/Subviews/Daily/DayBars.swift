//
//  DayBars.swift
//  Compound
//

import SwiftUI

/// A bar a day, today's in black, and a dashed one where nothing was logged. They grow once, and a finger
/// along them picks a day.
struct DayBars: View {
    let bars: [DailyFigures.Bar]
    let color: Color
    /// What each day aims for, as a dashed line.
    var goal: Double?
    /// The height a missing day takes, so that the gap is seen.
    var average: Double?
    @Binding var picked: Date?
    /// "Friday, December 27, 8,214 steps", for VoiceOver.
    let spoken: (DailyFigures.Bar) -> String

    @State private var grown = 0.0
    @Environment(\.layoutDirection) private var layoutDirection

    private var top: Double {
        max(bars.compactMap(\.reading.amount).max() ?? 0, goal ?? 0, average ?? 0, 1) * 1.05
    }

    private var isWeek: Bool { bars.count <= 8 }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            GeometryReader { geometry in
                HStack(alignment: .bottom, spacing: isWeek ? Spacing.s : Spacing.xxs) {
                    ForEach(bars) { bar in
                        shape(bar, height: geometry.size.height)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let goal {
                        Line()
                            .stroke(.inkPrimary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: [3, 5]))
                            .frame(height: PlateMetrics.dash)
                            .offset(y: -geometry.size.height * goal / top)
                    }
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: Spacing.xs)
                        .onChanged { pick(at: $0.location.x, width: geometry.size.width) }
                        .onEnded { _ in picked = nil }
                )
                .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                    let before = picked
                    pick(at: tap.location.x, width: geometry.size.width)
                    if picked == before { picked = nil }
                })
            }
            .frame(height: ChartHeight.regular)
            if isWeek { letters }
        }
        .reducedMotionAnimation(.plate, value: bars)
        .onAppear { withReducedMotionAnimation(.grow) { grown = 1 } }
        .sensoryFeedback(.selection, trigger: picked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Day by day")
        .accessibilityValue(Text(verbatim: (bars.first { $0.date == picked } ?? bars.last).map(spoken) ?? ""))
        .accessibilityAdjustableAction(step)
    }

    @ViewBuilder
    private func shape(_ bar: DailyFigures.Bar, height: CGFloat) -> some View {
        let radius = isWeek ? Radius.s : Spacing.xxs
        let outline = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if let amount = bar.reading.amount {
            let isCounted = bar.reading.counted != nil
            outline
                .fill(bar.isToday || bar.date == picked ? Color.inkPrimary : isCounted ? color : .quietFill)
                .frame(height: max(Spacing.xs, height * amount / top) * grown)
        } else {
            outline
                .strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: [4, 4]))
                .frame(height: max(Spacing.l, height * (average ?? 0) / top))
                .opacity(isWeek ? 1 : 0)
        }
    }

    private var letters: some View {
        HStack(spacing: Spacing.s) {
            ForEach(bars) { bar in
                Text(bar.date, format: .dateTime.weekday(.narrow))
                    .plateFont(.noteStrong)
                    .foregroundStyle(bar.isToday ? Color.inkPrimary : .inkSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func pick(at horizontal: CGFloat, width: CGFloat) {
        guard width > 0, !bars.isEmpty else { return }
        let along = layoutDirection == .rightToLeft ? width - horizontal : horizontal
        let place = Int(along / width * CGFloat(bars.count))
        picked = bars[min(max(place, 0), bars.count - 1)].date
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let place = bars.firstIndex { $0.date == picked } ?? bars.count - 1
        switch direction {
        case .increment: picked = bars[min(bars.count - 1, place + 1)].date
        case .decrement: picked = bars[max(0, place - 1)].date
        @unknown default: break
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}

#Preview("A week") {
    @Previewable @State var picked: Date?
    let amounts: [Double?] = [7_900, 9_400, 8_100, nil, 6_200, 10_300, 8_800, 7_400]
    let today = Calendar.current.startOfDay(for: .now)
    let figures = DailyFigures(range: .week, now: .now, calendar: .current) { date in
        let ago = Calendar.current.dateComponents([.day], from: date, to: today).day ?? 0
        return amounts.indices.contains(ago) ? amounts[ago].map(DailyFigures.Reading.counted) ?? .missing : .missing
    }
    DayBars(bars: figures.bars, color: Color.Metric.steps, goal: 8_000, average: figures.average, picked: $picked) { _ in "" }
        .padding()
        .background(Color.canvas)
}
