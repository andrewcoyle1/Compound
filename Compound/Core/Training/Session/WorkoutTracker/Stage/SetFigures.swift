//
//  SetFigures.swift
//  Compound
//
//  The set being done, as large as the screen lets it be.
//

import SwiftUI

/// A set's figures, each over its ruler. At the largest text there is no ruler: a minus and a plus.
struct SetFigures: View {
    let rulers: [StageRuler]
    /// Lifts the body, so a weight of zero reads "body".
    let isAssisted: Bool
    let isPerHand: Bool
    let loading: StageLoading?
    let note: String?
    let typing: StageMetric?
    let bands: [StageBand]
    let onChange: (StageMetric, Double) -> Void
    let onStep: (StageRuler, Int) -> Void
    let onFigure: (StageRuler) -> Void
    let onLastTime: (StageRuler) -> Void
    let onBand: (String) -> Void
    let onLoading: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ForEach(rulers) { ruler in
                VStack(alignment: .leading, spacing: 0) {
                    if dynamicTypeSize.isAccessibilitySize { largeText(ruler) } else { figureRow(ruler) }
                    if ruler.metric == .weight { bandChips }
                }
                .plateSurfaceTyping(typing == ruler.metric)
            }
            if !rulers.contains(where: { $0.metric == .weight }) { bandChips }
            if let note {
                Text(verbatim: note)
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func figureRow(_ ruler: StageRuler) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: Spacing.s) {
            figure(ruler, font: .hero)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: Spacing.s) {
                if ruler.metric == .weight, let loading { loadingPill(loading) }
                lastTime(ruler)
            }
            .layoutPriority(1)
        }
        if typing == nil {
            Ruler(
                name(of: ruler.metric),
                value: Binding(
                    get: { ruler.value ?? ruler.lastTime ?? ruler.scale.range.lowerBound },
                    set: { onChange(ruler.metric, $0) }
                ),
                scale: ruler.scale,
                gap: ruler.gap,
                lastTime: ruler.lastTime,
                aim: ruler.aim,
                label: label(for: ruler),
                spoken: { spoken($0, ruler) }
            )
            .padding(.horizontal, -Spacing.l)
        }
    }

    private func largeText(_ ruler: StageRuler) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            figure(ruler, font: .figureHuge)
            lastTime(ruler)
            if ruler.metric == .weight, let loading { loadingPill(loading) }
            HStack(spacing: Spacing.s) {
                Button("Less", systemImage: Symbol.decrease) { onStep(ruler, -1) }
                Button("More", systemImage: Symbol.add) { onStep(ruler, 1) }
            }
            .buttonStyle(PlateRoundStyle(size: 72, isOnCanvas: true))
        }
    }

    private func figure(_ ruler: StageRuler, font: PlateFont) -> some View {
        Button { onFigure(ruler) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(verbatim: ruler.figure)
                    .plateFont(font)
                    .contentTransition(.numericText())
                    .foregroundStyle(ruler.value == nil ? .inkSecondary : .inkPrimary)
                Text(verbatim: unit(of: ruler))
                    .plateFont(font == .hero ? .figure : font.unit)
                    .foregroundStyle(ruler.value == nil ? .inkSecondary : .inkPrimary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .reducedMotionAnimation(.plate, value: ruler.value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name(of: ruler.metric)))
        .accessibilityValue(Text(verbatim: ruler.value.map { spoken($0, ruler) } ?? String(localized: "Not set")))
        .accessibilityHint("Opens the keypad")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("WorkoutTracker.figure.\(ruler.metric)")
    }

    @ViewBuilder
    private func lastTime(_ ruler: StageRuler) -> some View {
        if let last = ruler.lastTime {
            Button { onLastTime(ruler) } label: {
                HStack(spacing: Spacing.xs) {
                    Circle().fill(.doneMark).frame(width: Spacing.m, height: Spacing.m)
                    Text("last time").plateFont(.detail).foregroundStyle(.inkSecondary)
                    Text(verbatim: ruler.text(last)).plateFont(.figureMini)
                }
                .lineLimit(1)
                .contentShape(.rect.inset(by: -Spacing.m))
            }
            .buttonStyle(.platePress)
            .foregroundStyle(.inkPrimary)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Uses last time’s figure")
        } else if let aim = ruler.aim {
            Text("your plan, \(Int(aim.lowerBound)) to \(Int(aim.upperBound))")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
    }

    private func loadingPill(_ loading: StageLoading) -> some View {
        Button(action: onLoading) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: Symbol.plateCalculator)
                Text(verbatim: loading.text)
            }
            .plateFont(.detailStrong)
            .lineLimit(1)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: 36)
            .background(Color.surface, in: .capsule)
            .contentShape(.capsule.inset(by: -Spacing.xs))
        }
        .buttonStyle(.platePress)
        .foregroundStyle(.inkPrimary)
        .disabled(!loading.isPlates)
        .accessibilityHint(loading.isPlates ? Text("Opens the plate calculator") : Text(verbatim: ""))
    }

    @ViewBuilder
    private var bandChips: some View {
        if !bands.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s) {
                    ForEach(bands) { band in
                        Button(band.name) { onBand(band.name) }
                            .buttonStyle(PickStyle(isPicked: band.isOn))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - Words

    private func name(of metric: StageMetric) -> String {
        switch metric {
        case .weight: String(localized: "Weight")
        case .reps: String(localized: "Reps")
        case .distance: String(localized: "Distance")
        case .time: String(localized: "Time")
        }
    }

    private func unit(of ruler: StageRuler) -> String {
        guard ruler.metric == .weight else { return ruler.unit }
        if isAssisted, (ruler.value ?? -1) < 0 { return String(localized: "\(ruler.unit) help") }
        return isPerHand ? String(localized: "\(ruler.unit) each side") : ruler.unit
    }

    private func label(for ruler: StageRuler) -> ((Double) -> String)? {
        switch ruler.metric {
        case .time: return { Format.duration($0) }
        case .weight where isAssisted:
            return { $0 == 0 ? String(localized: "body") : $0.formatted(.number.precision(.fractionLength(0...2))) }
        case .weight, .reps, .distance: return nil
        }
    }

    private func spoken(_ value: Double, _ ruler: StageRuler) -> String {
        if ruler.metric == .weight, isAssisted, value == 0 { return String(localized: "body") }
        return [ruler.text(value), unit(of: ruler)].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// One of a few, picked or not: black when it is.
struct PickStyle: ButtonStyle {
    let isPicked: Bool
    var isWide = false
    var isOnCanvas = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .plateFont(.detailStrong)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
            .padding(.horizontal, Spacing.m)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: PlateMetrics.target)
            .background(isPicked ? Color.accentColor : isOnCanvas ? .surface : .quietFill, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

private extension View {
    /// The figure being typed, ringed.
    func plateSurfaceTyping(_ isOn: Bool) -> some View {
        overlay {
            if isOn {
                RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
                    .strokeBorder(.tint, lineWidth: PlateMetrics.ring)
                    .padding(-Spacing.s)
                    .allowsHitTesting(false)
            }
        }
    }
}

#Preview("Figures") {
    ScrollView {
        SetFigures(
            rulers: [
                StageRuler(metric: .weight, value: 60, scale: RulerScale(range: 20...520, step: 2.5, marksPerNumber: 4), lastTime: 60, aim: nil, unit: "kg"),
                StageRuler(metric: .reps, value: 10, scale: RulerScale(range: 1...200, step: 1, marksPerNumber: 1), lastTime: 9, aim: 8...12, unit: "reps")
            ],
            isAssisted: false, isPerHand: false,
            loading: StageLoading(text: "20 a side", plates: [20], isPlates: true),
            note: "Seat 4, elbows in", typing: nil, bands: [],
            onChange: { _, _ in }, onStep: { _, _ in }, onFigure: { _ in }, onLastTime: { _ in }, onBand: { _ in }, onLoading: { }
        )
        .padding()
    }
    .background(Color.canvas)
}
