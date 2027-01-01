//
//  WeekTubes.swift
//  Compound
//

import SwiftUI

/// A tube of seven beads for each week, filled from the bottom, with a dashed line where a week holds
/// enough. The picked week is black, one that got to the line soft orange, one that didn't paler, and one
/// spent on a break gray. A tube is a button.
struct WeekTubes: View {

    struct Tube: Identifiable, Equatable {
        let id: Date
        let count: Int
        let label: String?
        let isEnough: Bool
        let isAway: Bool
        let isPicked: Bool
        /// The topmost of its beads that were ten minutes: narrow.
        var shorts = 0
        /// Beads over those, striped: a spare week's.
        var filled = 0
        let spoken: String
    }

    let tubes: [Tube]
    /// Beads under the line.
    let enough: Int
    let onPick: (Date) -> Void

    private enum Metrics {
        static let beads = 7
        static let height: CGFloat = 24
        static let gap: CGFloat = 4
        /// A week that didn't get to the line.
        static let short: Double = 0.45
        static let overhang: CGFloat = 6
    }

    var body: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                ForEach(tubes) { tube in
                    Button { onPick(tube.id) } label: { beads(tube) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(tube.spoken)
                        .accessibilityAddTraits(tube.isPicked ? .isSelected : [])
                }
            }
            .overlay(alignment: .bottom) { line }
            HStack(spacing: Spacing.s) {
                ForEach(tubes) { tube in
                    Text(verbatim: tube.label ?? "")
                        .plateFont(.noteStrong)
                        .foregroundStyle(tube.id == tubes.last?.id ? .inkPrimary : .inkSecondary)
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
        // Eight share the width, so a month's name can only grow so far.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: tubes)
        .sensoryFeedback(.selection, trigger: tubes.first(where: \.isPicked)?.id)
    }

    private func beads(_ tube: Tube) -> some View {
        VStack(spacing: Metrics.gap) {
            ForEach((0..<Metrics.beads).reversed(), id: \.self) { place in
                TubeBead(kind: kind(place, in: tube), color: color(place, in: tube)).frame(height: Metrics.height)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func kind(_ place: Int, in tube: Tube) -> TubeBead.Kind {
        if place >= tube.count, place < tube.count + tube.filled { return .spare }
        return place < tube.count && place >= tube.count - tube.shorts ? .short : .whole
    }

    private func color(_ place: Int, in tube: Tube) -> AnyShapeStyle {
        guard place < tube.count else { return tube.isAway ? AnyShapeStyle(Color.quietFill) : AnyShapeStyle(Color.surface) }
        if tube.isPicked { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(Color.doneArea.opacity(tube.isEnough || tube.filled > 0 ? 1 : Metrics.short))
    }

    private var line: some View {
        HorizontalLine()
            .stroke(.inkPrimary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
            .frame(height: PlateMetrics.dash)
            .padding(.horizontal, -Metrics.overhang)
            .offset(y: -(CGFloat(enough) * (Metrics.height + Metrics.gap) - Metrics.gap / 2 - PlateMetrics.dash / 2))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct HorizontalLine: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}

/// One bead of a tube: wide for a whole workout, narrow for ten minutes, striped where a spare week stands in.
struct TubeBead: View {
    enum Kind { case whole, short, spare }

    let kind: Kind
    var color = AnyShapeStyle(Color.doneArea)

    private static let radius: CGFloat = 9
    private static let narrow: CGFloat = 0.6

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        if kind == .spare {
            shape.fill(Color.surface)
                .overlay { Stripes().stroke(Color.doneMark, lineWidth: 3).clipShape(shape) }
        } else {
            shape.fill(color).scaleEffect(x: kind == .short ? Self.narrow : 1)
        }
    }

    private struct Stripes: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                for start in stride(from: rect.minX - rect.height, to: rect.maxX, by: 8) {
                    path.move(to: CGPoint(x: start, y: rect.maxY))
                    path.addLine(to: CGPoint(x: start + rect.height, y: rect.minY))
                }
            }
        }
    }
}

enum WeekDayMark { case empty, half, done }

/// The seven days of a week. A day done is soft orange with its check, and one half done is filled halfway.
struct WeekDays: View {

    struct Day: Identifiable, Equatable {
        let id: Date
        let letter: String
        let mark: WeekDayMark
        var isRinged = false
        /// There is something to say about it.
        var isButton = false
        let spoken: String
    }

    let days: [Day]
    var onPick: (Date) -> Void = { _ in }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(days) { day in
                Button { onPick(day.id) } label: { face(day) }
                    .buttonStyle(.platePress)
                    .allowsHitTesting(day.isButton)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.spoken)
                    .accessibilityAddTraits(day.isButton ? .isButton : [])
                    .accessibilityRemoveTraits(day.isButton ? [] : .isButton)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func face(_ day: Day) -> some View {
        VStack(spacing: Spacing.xxs) {
            Text(verbatim: day.letter)
                .plateFont(.detailStrong)
                .foregroundStyle(day.mark == .empty ? .inkSecondary : .inkPrimary)
            Image(systemName: Symbol.selected)
                .plateFont(.note)
                .opacity(day.mark == .done ? 1 : 0)
        }
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
        .background(alignment: .bottom) {
            if day.mark == .half {
                Color.doneArea.frame(height: PlateMetrics.actionWide / 2)
            }
        }
        .plateSurface(day.mark == .done ? .done : .surface, isRinged: day.isRinged, radius: PlateMetrics.keyRadius)
    }
}

#Preview {
    @Previewable @State var picked = 7
    let start = Date(timeIntervalSince1970: 1_790_000_000)
    let counts = [4, 6, 5, 5, 0, 0, 6, 2]
    VStack(spacing: Spacing.l) {
        WeekTubes(
            tubes: counts.enumerated().map { place, count in
                WeekTubes.Tube(
                    id: start.addingTimeInterval(Double(place) * 604_800), count: count, label: place == 7 ? "Now" : nil,
                    isEnough: count >= 5, isAway: place == 5, isPicked: place == picked, spoken: "\(count) of 5"
                )
            },
            enough: 5
        ) { id in picked = Int(id.timeIntervalSince(start) / 604_800) }
        WeekDays(days: ["M", "T", "W", "T", "F", "S", "S"].enumerated().map { place, letter in
            WeekDays.Day(
                id: start.addingTimeInterval(Double(place) * 86_400), letter: letter, mark: place == 0 ? .done : place == 1 ? .half : .empty,
                isRinged: place == 1, isButton: place == 1, spoken: letter
            )
        })
    }
    .padding()
    .background(Color.canvas)
}
