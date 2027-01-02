//
//  WarmupSheet.swift
//  Compound
//
//  The warm-ups worked out for the next set, the lightest first: leave one out, change one, or add an empty one.
//

import SwiftUI

/// One suggested warm-up, in the units shown.
struct WarmupRow: Identifiable, Equatable {
    let id: String
    /// Its figures, each with the steps it moves by.
    let rulers: [StageRuler]
    let loading: StageLoading?
    let isPicked: Bool
    /// The exercise has one of the same weight.
    let isAlreadyIn: Bool
    /// Its steppers show.
    let isOpen: Bool

    /// The weight or level, else the reps.
    var main: StageRuler? { rulers.first { $0.metric != .reps } ?? rulers.first }
    /// The reps, where they aren't the main figure.
    var reps: Int? { main?.metric == .reps ? nil : rulers.first { $0.metric == .reps }?.value.map { Int($0) } }

    var detail: String? {
        let parts = [loading?.text, isAlreadyIn ? String(localized: "already in") : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct WarmupSheetContent: Equatable {
    /// "100 kg × 5", the set they come before.
    let before: String?
    /// That set has no weight to work them out from yet.
    let needsWeight: Bool
    let warmNote: WarmNote?
    let rows: [WarmupRow]

    var pickedCount: Int { rows.filter(\.isPicked).count }
}

struct WarmupSheet: View {
    let content: WarmupSheetContent
    let onPick: (String) -> Void
    let onChange: (String) -> Void
    let onStep: (String, StageRuler, Int) -> Void
    let onAdd: () -> Void
    let onEmpty: () -> Void
    let onPickWeight: () -> Void
    let onClose: () -> Void

    var body: some View {
        SheetFrame(detents: [.fraction(0.75), .large]) {
            header
            if content.needsWeight {
                ReasonPlate(
                    symbol: Symbol.ruler,
                    title: String(localized: "Pick your first set’s weight"),
                    detail: String(localized: "Warm-ups are worked out from it.")
                )
            } else if let note = content.warmNote {
                ReasonPlate(symbol: Symbol.warmup, title: note.title, detail: note.choice)
            }
            ForEach(content.rows) { row in
                WarmupRowPlate(
                    row: row,
                    onPick: { onPick(row.id) },
                    onChange: { onChange(row.id) },
                    onStep: { ruler, marks in onStep(row.id, ruler, marks) }
                )
            }
            emptyButton
        }
        .footActions {
            if content.needsWeight {
                Button("Pick the Weight", systemImage: Symbol.ruler, action: onPickWeight).buttonStyle(.platePrimaryWide)
            } else {
                Button(action: onAdd) { addTitle }
                    .buttonStyle(.platePrimaryWide)
                    .accessibilityIdentifier("WarmupSheet.add")
            }
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Warm Up").plateFont(.title).accessibilityAddTraits(.isHeader)
                if let before = content.before, !content.needsWeight {
                    Text("before \(before)").plateFont(.body).foregroundStyle(.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MethodInfoButton(.warmupSets, color: .inkSecondary)
            Button("Close", systemImage: Symbol.close, action: onClose).buttonStyle(.plateRoundOnCanvas)
        }
    }

    private var addTitle: Text {
        if content.pickedCount > 0 { return Text("Add \(content.pickedCount) Warm-Ups") }
        return content.rows.contains(where: \.isAlreadyIn) ? Text("Done") : Text("Done, No Warm-Ups")
    }

    private var emptyButton: some View {
        Button(action: onEmpty) {
            Label("Empty Warm-Up", systemImage: Symbol.add)
                .plateFont(.action)
                .multilineTextAlignment(.center)
                .padding(Spacing.s)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionStage)
                .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
        .accessibilityHint("Adds one with nothing in it")
        .accessibilityIdentifier("WarmupSheet.empty")
    }
}

private extension WarmNote {
    /// What is picked already, in the sheet.
    var choice: String {
        switch count {
        case 0: String(localized: "You don’t need any here. Tap one to add it.")
        case 1: String(localized: "One is enough. Tap another to add it.")
        default: String(localized: "Two are enough. Tap another to add it.")
        }
    }
}

extension WarmNote {
    /// What the workout has done about it.
    var outcome: String {
        switch count {
        case 0: String(localized: "So this one has no warm-ups.")
        case 1: String(localized: "So you get one warm-up here.")
        default: String(localized: "So you get two warm-ups here.")
        }
    }
}

/// A symbol, a line and why.
struct ReasonPlate: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol).plateFont(.title).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

private struct WarmupRowPlate: View {
    let row: WarmupRow
    let onPick: () -> Void
    let onChange: () -> Void
    let onStep: (StageRuler, Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Button(action: onPick) { face }
                    .buttonStyle(.platePress)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(row.isPicked ? .isSelected : [])
                    .accessibilityHint(row.isPicked ? Text("Leaves it out") : Text("Adds it"))
                Button("Change", systemImage: Symbol.plateCalculator, action: onChange)
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.target, isPicked: row.isOpen))
            }
            if row.isOpen { steppers }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .reducedMotionAnimation(.plate, value: row)
    }

    private var face: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: row.isPicked ? Symbol.success : Symbol.notDone)
                .plateFont(.figure)
                .foregroundStyle(row.isPicked ? .inkPrimary : .inkSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.xs) {
                    if let main = row.main { Figure(main.figure, unit: main.unit, font: .figure) }
                    if let reps = row.reps {
                        if dynamicTypeSize.isAccessibilitySize {
                            Text("\(reps) reps").plateFont(.detailStrong)
                        } else {
                            Text(verbatim: "× \(reps)").plateFont(.figureSmall).lineLimit(1)
                                .accessibilityLabel(Text("\(reps) reps"))
                        }
                    }
                }
                if let detail = row.detail { Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary) }
            }
            .foregroundStyle(row.isPicked ? .inkPrimary : .inkSecondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize, let plates = row.loading?.plates, !plates.isEmpty {
                BarbellPicture(plates: plates)
            }
        }
        .contentShape(.rect)
    }

    private var steppers: some View {
        AdaptiveStack(spacing: Spacing.m) {
            ForEach(row.rulers) { ruler in
                HStack(spacing: Spacing.xs) {
                    Button("Less", systemImage: Symbol.decrease) { onStep(ruler, -1) }
                    VStack(spacing: 0) {
                        Text(verbatim: ruler.figure).plateFont(.figure).contentTransition(.numericText())
                        Text(verbatim: ruler.unit).plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    Button("More", systemImage: Symbol.add) { onStep(ruler, 1) }
                }
                // Which figure it changes, and what it is now.
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "\(ruler.figure) \(ruler.unit)"))
            }
        }
        .buttonStyle(PlateRoundStyle(size: PlateMetrics.target))
    }
}

private extension WarmupSheet {
    /// For the previews: nothing happens.
    init(_ content: WarmupSheetContent) {
        self.init(
            content: content, onPick: { _ in }, onChange: { _ in }, onStep: { _, _, _ in },
            onAdd: { }, onEmpty: { }, onPickWeight: { }, onClose: { }
        )
    }
}

private extension WarmupRow {
    static func mock(_ weight: Double, _ reps: Double, side: [Double], isPicked: Bool = true, isOpen: Bool = false) -> WarmupRow {
        WarmupRow(
            id: "\(weight)",
            rulers: [
                StageRuler(metric: .weight, value: weight, scale: RulerScale(range: 20...520, step: 2.5, marksPerNumber: 4), lastTime: nil, aim: nil, unit: "kg"),
                StageRuler(metric: .reps, value: reps, scale: RulerScale(range: 1...200, step: 1, marksPerNumber: 1), lastTime: nil, aim: nil, unit: "reps")
            ],
            loading: StageLoading(text: "\(side.reduce(0, +).formatted()) a side", plates: side, isPlates: true),
            isPicked: isPicked, isAlreadyIn: false, isOpen: isOpen
        )
    }
}

#Preview("Nothing warm yet") {
    WarmupSheet(WarmupSheetContent(before: "100 kg × 5", needsWeight: false, warmNote: nil, rows: [
        .mock(45, 8, side: [10, 2.5]), .mock(65, 5, side: [20, 2.5], isOpen: true), .mock(82.5, 3, side: [25, 5, 1.25])
    ]))
}

#Preview("Chest is warm") {
    WarmupSheet(WarmupSheetContent(
        before: "70 kg × 8", needsWeight: false, warmNote: WarmNote(muscles: "chest", exercises: "Bench Press", count: 1),
        rows: [.mock(35, 8, side: [5, 2.5], isPicked: false), .mock(52.5, 3, side: [15, 1.25])]
    ))
}

#Preview("No weight yet") {
    WarmupSheet(WarmupSheetContent(before: nil, needsWeight: true, warmNote: nil, rows: []))
}
