//
//  ProgressLibraryPieces.swift
//  Compound
//
//  What Everything You Track is made of: a figure's row, and a finding with its picture.
//

import SwiftUI

/// A figure's line in a row: no axes, no dots but the last. Drawn by hand and not by Charts, as there can be
/// one on every row of a long list.
struct RowSpark: View {
    let points: [TrendPoint]
    let color: Color
    /// The least of its own value that its height covers, so that a small change isn't drawn as a cliff.
    var leastShare = 0.015

    static let size = CGSize(width: 58, height: 38)
    private static let line: CGFloat = 2.5
    private static let dot: CGFloat = 8

    var body: some View {
        Canvas { context, size in
            guard let first = points.first?.date, let last = points.last?.date, first < last else { return }
            let values = points.map(\.value)
            let domain = TrendScale.domain(values, leastSpan: (values.map(abs).max() ?? 0) * leastShare)
            let box = CGRect(origin: .zero, size: size).insetBy(dx: Self.dot / 2, dy: Self.dot / 2)
            func place(_ point: TrendPoint) -> CGPoint {
                CGPoint(
                    x: box.minX + box.width * point.date.timeIntervalSince(first) / last.timeIntervalSince(first),
                    y: box.maxY - box.height * (point.value - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
                )
            }
            let places = points.map(place)
            var path = Path()
            path.addLines(places)
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: Self.line, lineCap: .round, lineJoin: .round))
            if let end = places.last {
                let circle = CGRect(x: end.x - Self.dot / 2, y: end.y - Self.dot / 2, width: Self.dot, height: Self.dot)
                // A gray that lets the page through would show the line inside its own dot.
                var eraser = context
                eraser.blendMode = .clear
                eraser.fill(Path(ellipseIn: circle), with: .color(.black))
                context.fill(Path(ellipseIn: circle), with: .color(color))
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
    }
}

/// A figure: its name, its line, and how far it went over where it stands now.
struct ProgressLibraryRow: View {
    let row: ProgressRow
    let figures: ProgressFigures
    /// A weight its owner doesn't want to see.
    var isHidden = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var figureWidth: CGFloat = 120

    /// Flat, and so drawn gray.
    private var isStill: Bool { row.change == .level || row.change == .same }

    var body: some View {
        Button(action: action) {
            AdaptiveStack(spacing: dynamicTypeSize.isAccessibilitySize ? Spacing.xs : Spacing.m) {
                name.frame(maxWidth: .infinity, alignment: .leading)
                if isHidden {
                    Label("Hidden", systemImage: Symbol.hidden).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                } else {
                    if row.points.count > 1 {
                        RowSpark(points: row.points, color: isStill ? .inkTertiary : row.color, leastShare: isStill ? 0.25 : 0.015)
                    }
                    words
                }
            }
            .padding(.vertical, Spacing.s)
            .frame(minHeight: PlateMetrics.actionWide)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var name: some View {
        nameText
            .plateFont(.plateTitle)
            .foregroundStyle(row.lastLogged == nil ? .inkPrimary : .inkSecondary)
            .multilineTextAlignment(.leading)
            // A single word gets smaller rather than break in two.
            .lineLimit(row.name.contains(" ") || dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel(row.isOnTab ? "\(row.name), \(String(localized: "On your Progress tab"))" : row.name)
    }

    /// The pin is part of the words, so that it follows the last of them.
    private var nameText: Text {
        guard row.isOnTab else { return Text(verbatim: row.name) }
        let pin = Text(Image(systemName: Symbol.onTab)).font(.footnote).foregroundStyle(.inkSecondary)
        return Text("\(Text(verbatim: row.name + "\u{00A0}"))\(pin)")
    }

    private var words: some View {
        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
            if let date = row.lastLogged {
                Text(verbatim: row.standingText(figures)).plateFont(.figureMini)
                Text("last on \(date.formatted(.dateTime.month(.wide).day()))").plateFont(.note)
            } else if let change = row.changeText(figures) {
                HStack(spacing: Spacing.xs) {
                    if case .real(let amount) = row.change { RealChangeMark(isUp: amount > 0) }
                    Text(verbatim: change)
                        .plateFont(isStill ? .figureMini : .figureSmall)
                        .foregroundStyle(isStill ? .inkSecondary : .inkPrimary)
                }
                Text(verbatim: row.standingText(figures))
                    .plateFont(.note)
                    .accessibilityLabel("now \(row.standingText(figures))")
            } else {
                Text(verbatim: row.figureText(figures)).plateFont(.figureSmall).foregroundStyle(.inkPrimary)
                if let rate = row.rateText { Text(verbatim: rate).plateFont(.note) }
                if let waiting = row.waitingText {
                    // Why there is no figure is longer than one, in Spanish most of all.
                    Text(verbatim: waiting)
                        .plateFont(.note)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                }
            }
        }
        .foregroundStyle(.inkSecondary)
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        .minimumScaleFactor(0.7)
        // Only width may shrink it: offered too little height, a figure beside its mark is drawn smaller than the rest.
        .fixedSize(horizontal: false, vertical: true)
        // The same on every row, so that the lines stand under each other.
        .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : figureWidth, alignment: .trailing)
    }
}

/// Up or down by more than the figure's own give or take.
struct RealChangeMark: View {
    let isUp: Bool

    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 20

    var body: some View {
        Image(systemName: isUp ? Symbol.rose : Symbol.fell)
            .font(.caption2.weight(.heavy))
            .foregroundStyle(.onAccent)
            .frame(width: size, height: size)
            .background(.tint, in: .circle)
            .accessibilityLabel("A real change")
    }
}

extension ProgressRow {
    var color: Color {
        switch subject {
        case .metric(let metric): return metric.color
        case .habit(.trained): return Color.Metric.workouts
        case .habit: return Color.Metric.habits
        }
    }
}

// MARK: - Worth a look

/// The first finding, across the page: its words as big as they go, over its picture.
struct BigFinding: View {
    let finding: ProgressFinding
    let figures: ProgressFigures
    let action: () -> Void

    private static let mapWidth: CGFloat = 130

    var body: some View {
        Button(action: action) {
            Group {
                if case .shortMuscles = finding {
                    AdaptiveStack(spacing: Spacing.m) {
                        words.frame(maxWidth: .infinity, alignment: .leading)
                        FindingPicture(finding: finding, figures: figures, isBig: true).frame(width: Self.mapWidth)
                    }
                    .padding(Spacing.l)
                } else {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        words.padding([.horizontal, .top], Spacing.l)
                        FindingPicture(finding: finding, figures: figures, isBig: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: finding.title(figures)).plateFont(.figure)
            Text(verbatim: finding.detail(figures, isBig: true)).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The others, two across.
struct SmallFinding: View {
    let finding: ProgressFinding
    let figures: ProgressFigures
    /// The only one, and so as wide as the page.
    var isAlone = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let pictureHeight: CGFloat = 92
    private static let pictureWidth: CGFloat = 130

    /// A picture as wide as the page would leave half of it empty.
    private var isBeside: Bool {
        switch finding {
        case .shortMuscles, .best: return isAlone
        case .moved, .protein: return false
        }
    }

    var body: some View {
        Button(action: action) {
            Group {
                if isBeside {
                    AdaptiveStack(spacing: Spacing.m) {
                        words.frame(maxWidth: .infinity, alignment: .leading)
                        picture.frame(
                            width: Self.pictureWidth,
                            height: Self.pictureHeight,
                            // Under its words in large text, and so in line with them.
                            alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing
                        )
                    }
                } else {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        picture
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: Self.pictureHeight)
                        words
                    }
                }
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var picture: some View { FindingPicture(finding: finding, figures: figures, isBig: false) }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: finding.title(figures)).plateFont(.plateTitle)
            Text(verbatim: finding.detail(figures, isBig: false)).plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A finding in a picture. Its words say all of it.
private struct FindingPicture: View {
    let finding: ProgressFinding
    let figures: ProgressFigures
    let isBig: Bool

    private static let chartHeight: CGFloat = 120
    private static let trophy: CGFloat = 52

    var body: some View {
        Group {
            switch finding {
            case .moved(let series):
                chart(series)
            case .best(let series, _):
                if isBig, series.points.count > 1 {
                    chart(series)
                } else {
                    Image(systemName: Symbol.personalRecord)
                        .plateFont(.title)
                        .foregroundStyle(.onMetric)
                        .frame(width: Self.trophy, height: Self.trophy)
                        .background(Color.personalRecord, in: .circle)
                        .padding(isBig ? Spacing.l : 0)
                }
            case .shortMuscles(let muscles):
                MuscleMap(shades: Dictionary(uniqueKeysWithValues: muscles.map { ($0, .full) }))
            case .protein(let week):
                ProteinDays(week: week)
                    .frame(height: isBig ? Self.chartHeight : nil)
                    .padding(isBig ? [.horizontal, .bottom] : [], Spacing.l)
            }
        }
        .accessibilityHidden(true)
    }

    private func chart(_ series: ProgressSeries) -> some View {
        ProgressChart(series: series, figures: figures)
            .frame(height: isBig ? Self.chartHeight : nil)
            .allowsHitTesting(false)
    }
}

/// Seven days of protein against the target. One that reached it is soft orange with a check; one not logged
/// is an empty place.
private struct ProteinDays: View {
    let week: ProgressFinding.ProteinWeek

    /// The most of a bar there is over the target.
    private static let most = 1.15

    private func share(_ day: ProteinDay) -> Double {
        guard let grams = day.grams, let target = day.target else { return 0 }
        return min(Self.most, grams / target) / Self.most
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: Spacing.xs) {
                ForEach(week.days) { day in
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .fill(day.isReached ? Color.doneMark : .quietFill)
                        .frame(height: proxy.size.height * share(day))
                        // At the foot, clear of the target's line.
                        .overlay(alignment: .bottom) {
                            if day.isReached {
                                Image(systemName: Symbol.selected)
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(.onMetric)
                                    .padding(.bottom, Spacing.s)
                            }
                        }
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .bottom) {
                Line()
                    .stroke(.inkPrimary, style: StrokeStyle(lineWidth: PlateMetrics.dash, lineCap: .round, dash: [1, 5]))
                    .frame(height: PlateMetrics.dash)
                    .offset(y: -proxy.size.height / Self.most)
            }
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
