//
//  Stage.swift
//  Compound
//
//  One big thing at the top of a screen: a poster title or a hero figure, a few lines, an exercise's
//  picture or a small chart, and the one button it needs. Always `StageMetrics.height` tall, so the
//  button stays put as the moment changes.
//

import SwiftUI

enum StageMetrics {
    static let height: CGFloat = 466
    static let maxWidth: CGFloat = 560
    static let radius: CGFloat = 40
    static let padding: CGFloat = 20
    /// An exercise's picture, and how far it runs off the edge.
    static let art = CGSize(width: 262, height: 300)
    static let shortArt = CGSize(width: 220, height: 186)
    static let bleed: CGFloat = 40
    /// An exercise's muscles, where it has no picture. They don't run off the edge.
    static let closeUp = CGSize(width: 160, height: 160)
    /// The room for words beside a picture, and with none.
    static let beside: CGFloat = 188
    static let across: CGFloat = 350
    static let chart: CGFloat = 110
    /// How far a stage and its picture travel as they come in.
    static let travel: CGFloat = 24
    static let artTravel: CGFloat = 64
    /// How far the surface goes on above the screen, for when it is pulled down.
    static let overscroll: CGFloat = 1000

    /// The size at which a title's longest word fits `width`. A heavy letter is about 0.62 of its size wide.
    static func posterSize(_ title: String, width: CGFloat, largest: CGFloat = 60) -> CGFloat {
        let longest = title.split(whereSeparator: \.isWhitespace).map(\.count).max() ?? 1
        return max(28, min(largest, (width / (CGFloat(max(longest, 1)) * 0.62)).rounded(.down)))
    }
}

// MARK: - The screen

/// A stage on a surface that fills the top of the screen, bar and all, and what goes under it on the
/// canvas. On an iPad in landscape they sit side by side.
struct StageScreen<Top: View, Under: View>: View {
    @ViewBuilder let top: Top
    @ViewBuilder let under: Under

    @State private var width: CGFloat = 0

    var body: some View {
        ScrollView {
            if width >= ContentWidth.dashboard {
                HStack(alignment: .top, spacing: Spacing.xl) {
                    top
                        .frame(maxWidth: StageMetrics.maxWidth)
                        .background(Color.surface)
                        // A picture that runs off the edge ends there, and not over what is beside the stage.
                        .clipShape(.rect(cornerRadius: StageMetrics.radius, style: .continuous))
                    VStack(spacing: PlateMetrics.gap) { under }
                        .frame(maxWidth: .infinity)
                }
                .padding(Spacing.xl)
            } else {
                VStack(spacing: Spacing.l) {
                    top
                        .frame(maxWidth: StageMetrics.maxWidth)
                        .frame(maxWidth: .infinity)
                        .background { surface }
                    VStack(spacing: PlateMetrics.gap) { under }
                        .padding(.horizontal, Spacing.l)
                }
                .padding(.bottom, Spacing.xl)
            }
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var surface: some View {
        UnevenRoundedRectangle(
            bottomLeadingRadius: StageMetrics.radius,
            bottomTrailingRadius: StageMetrics.radius,
            style: .continuous
        )
        .fill(Color.surface)
        .padding(.top, -StageMetrics.overscroll)
        .ignoresSafeArea(edges: .horizontal)
    }
}

// MARK: - The stage

/// What fills it, with its buttons at the foot.
struct Stage<Content: View, Actions: View>: View {
    var height: CGFloat = StageMetrics.height
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            content
            Spacer(minLength: 0)
            // Side by side they'd each be cut short at the largest text sizes.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Spacing.s))
                : AnyLayout(HStackLayout(spacing: Spacing.s))
            layout { actions }
        }
        .padding(.horizontal, StageMetrics.padding)
        .padding(.top, Spacing.xl)
        .padding(.bottom, Spacing.xl)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
    }
}

/// Slides and fades in once, from `distance` to its side: the way a stage and its picture arrive.
struct StageEntrance: ViewModifier {
    let distance: CGFloat
    var delay = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false

    func body(content: Content) -> some View {
        content
            .opacity(isIn ? 1 : 0.01)
            .offset(x: isIn || reduceMotion ? 0 : distance)
            .reducedMotionAnimation(.plate.delay(delay), value: isIn)
            .onAppear { isIn = true }
    }
}

extension View {
    func entersStage(from distance: CGFloat, after delay: Double = 0) -> some View {
        modifier(StageEntrance(distance: distance, delay: delay))
    }
}

/// A big title, a few short lines and, beside them and off the edge, an exercise's picture.
struct StageTitle: View {
    let title: String
    var lines: [String] = []
    var imageName: String?
    /// What an exercise works, drawn when there is no picture of it.
    var focus: MuscleFocus?
    /// With more under it than a line.
    var isShort = false
    /// The picture does a few reps, and does them again when tapped.
    var isMoving = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: Spacing.l) {
            // The largest words need the whole width, so the picture goes under them.
            words(hasArt: hasPicture && !isLarge)
            if isLarge, hasPicture {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: StageMetrics.shortArt.height)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var hasImage: Bool { imageName?.isEmpty == false }
    private var hasPicture: Bool { hasImage || focus?.isDrawn == true }

    private func words(hasArt: Bool) -> some View {
        let art = !hasImage ? StageMetrics.closeUp : isShort ? StageMetrics.shortArt : StageMetrics.art
        return VStack(alignment: .leading, spacing: PlateMetrics.padding) {
            Text(verbatim: title)
                .posterFont(size: StageMetrics.posterSize(title, width: hasArt ? StageMetrics.beside : StageMetrics.across))
                .foregroundStyle(.inkPrimary)
                .lineLimit(3)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(verbatim: line)
                            .plateFont(index == 0 ? .action : .body)
                            .foregroundStyle(index == 0 ? .inkPrimary : .inkSecondary)
                            // Wraps onto another line beside a picture, rather than ending in dots.
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: hasArt ? StageMetrics.beside : .infinity, alignment: .leading)
        .frame(maxWidth: .infinity, minHeight: hasArt ? art.height : nil, alignment: .topLeading)
        .background(alignment: .topTrailing) {
            if hasArt {
                picture
                    .frame(width: art.width, height: art.height)
                    .offset(x: hasImage ? StageMetrics.bleed : 0)
                    .entersStage(from: StageMetrics.artTravel)
            }
        }
    }

    @ViewBuilder
    private var picture: some View {
        if isMoving, let imageName, hasImage {
            ExerciseMove(imageName: imageName)
        } else {
            ExerciseArt(imageName: imageName, focus: focus)
        }
    }
}

/// A figure as large as the screen allows, and what it is of.
struct StageFigure: View {
    let value: String
    let label: String
    var method: MethodInfo?
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: value)
                .plateFont(.hero)
                .foregroundStyle(.inkPrimary)
                .contentTransition(.numericText())
                .reducedMotionAnimation(.plate, value: value)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, -PlateMetrics.padding)
                // A comma hangs under the line, so what is below it keeps clear.
                .padding(.bottom, value.contains(",") ? -Spacing.xs : -PlateMetrics.padding)
                .accessibilityHidden(true)
            HStack(spacing: Spacing.s) {
                Text(verbatim: label)
                    .plateFont(.title)
                    .foregroundStyle(.inkPrimary)
                    .accessibilityLabel(Text(verbatim: "\(value) \(label)"))
                if let method {
                    MethodInfoButton(method, color: .inkSecondary)
                }
            }
            if let detail {
                StageMessage(detail)
            }
        }
    }
}

struct StageMessage: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(verbatim: text)
            .plateFont(.body)
            .foregroundStyle(.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Names and their figures, a line between each.
struct StageRows: View {
    struct Row: Identifiable, Equatable {
        let id: Int
        let name: String
        let value: String
    }

    let rows: [Row]

    var body: some View {
        VStack(spacing: Spacing.m) {
            ForEach(rows) { row in
                if row.id > 0 { Divider() }
                HStack(spacing: Spacing.s) {
                    Text(verbatim: row.name)
                        .plateFont(.body)
                        .foregroundStyle(.inkPrimary)
                        .plateLines(1)
                    Spacer(minLength: Spacing.s)
                    Text(verbatim: row.value)
                        .plateFont(.figureMini)
                        .foregroundStyle(.inkSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// How far something is toward its target.
struct StageMeter: View {
    let name: String
    let value: String
    let fraction: Double
    let color: Color

    var body: some View {
        VStack(spacing: Spacing.xs) {
            HStack {
                Text(verbatim: name)
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkPrimary)
                Spacer(minLength: Spacing.s)
                Text(verbatim: value)
                    .plateFont(.figureMini)
                    .foregroundStyle(.inkSecondary)
            }
            GrowBar(fraction: fraction, color: color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: value))
    }
}

#Preview {
    StageScreen {
        Stage {
            StageTitle(title: "Pull Day A", lines: ["Week 3 of 6", "5 exercises", "~40 min"], imageName: "BarbellBenchPress")
        } actions: {
            Button("Start Workout", systemImage: Symbol.start) { }.buttonStyle(.platePrimaryStage)
            Button("Skip") { }.buttonStyle(.plateQuietStage)
        }
    } under: {
        PlateCard(title: "This Week", figure: "2", unit: "of 4")
    }
}
