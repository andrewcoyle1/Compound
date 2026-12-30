//
//  AmountStage.swift
//  Compound
//
//  One food's amount, as large as the screen lets it be, over its ruler. A logged meal and a food about to
//  be logged both use it.
//

import SwiftUI

struct AmountStage: View {
    let edit: AmountEdit
    let usual: UsualAmount?
    /// The amount that meets the day's protein.
    var protein: Double?
    /// Set while the amount is typed: what is on the keypad.
    var typing: KeypadEntry?
    /// Off where something else picks what it is counted in.
    var showsUnits = true
    let onChange: ((inout AmountEdit) -> Void) -> Void
    let onFigure: () -> Void
    /// Puts a logged amount back. `nil` when it is the one there.
    var onUndo: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    private var scale: RulerScale {
        edit.scale(around: [edit.originalShown, usual.flatMap { edit.position(of: $0.item) }, edit.typedShown].compactMap(\.self))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if isLarge {
                figure(.figureHuge)
                hints
                HStack(spacing: Spacing.s) {
                    Button("Less", systemImage: Symbol.decrease) { onChange { $0.step(by: -1) } }
                    Button("More", systemImage: Symbol.add) { onChange { $0.step(by: 1) } }
                }
                .buttonStyle(PlateRoundStyle(size: 72, isOnCanvas: true))
            } else {
                HStack(alignment: .lastTextBaseline, spacing: Spacing.s) {
                    figure(.hero)
                    Spacer(minLength: 0)
                    hints.layoutPriority(1)
                }
                if typing == nil { ruler }
            }
            if showsUnits, typing == nil, edit.choices.count > 1 { units }
        }
    }

    // MARK: - The figure

    private func figure(_ font: PlateFont) -> some View {
        let text = typing?.display() ?? edit.figure
        return Button(action: onFigure) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(verbatim: text)
                    .plateFont(font)
                    .contentTransition(.numericText())
                Text(verbatim: edit.shownUnit)
                    .plateFont(font == .hero ? .figure : font.unit)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .foregroundStyle(.inkPrimary)
        .reducedMotionAnimation(.plate, value: text)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Amount")
        .accessibilityValue(Text(verbatim: "\(text) \(edit.shownUnit)"))
        .accessibilityHint("Opens the keypad")
        .accessibilityAddTraits(.isButton)
    }

    /// What it was and what it usually is. Each is a tap to go there.
    private var hints: some View {
        VStack(alignment: isLarge ? .leading : .trailing, spacing: Spacing.s) {
            if let onUndo {
                Button(action: onUndo) {
                    Label("was \(edit.text(of: edit.original))", systemImage: Symbol.undo)
                        .plateFont(.detailStrong)
                        .lineLimit(1)
                        .padding(.horizontal, Spacing.m)
                        .frame(minHeight: PlateMetrics.target)
                        .background(Color.surface, in: .capsule)
                }
                .buttonStyle(.platePress)
                .accessibilityHint("Puts it back")
            }
            if let usual {
                hint(usual.isHabit ? "usually" : "last time", figure: edit.text(of: usual.item), color: .doneMark) {
                    onChange { $0.use(usual.item) }
                }
            }
            if let protein {
                hint("meets your protein", figure: AmountFigure.text(protein, isInParts: edit.isInParts), color: .protein) {
                    onChange { $0.show(protein) }
                }
            }
        }
        .foregroundStyle(.inkPrimary)
    }

    private func hint(_ words: LocalizedStringKey, figure: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Circle().fill(color).frame(width: Spacing.m, height: Spacing.m)
                Text(words).plateFont(.detail).foregroundStyle(.inkSecondary)
                Text(verbatim: figure).plateFont(.figureMini)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentShape(.rect.inset(by: -Spacing.m))
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Uses this amount")
    }

    // MARK: - Setting it

    private var ruler: some View {
        let scale = scale
        return Ruler(
            String(localized: "Amount"),
            value: Binding(get: { edit.shown }, set: { shown in onChange { $0.show(shown) } }),
            scale: scale,
            gap: edit.isInParts ? 34 : 11,
            lastTime: usual.flatMap { edit.position(of: $0.item) },
            protein: protein,
            spoken: { "\(AmountFigure.text($0, isInParts: edit.isInParts)) \(edit.shownUnit)" }
        )
        // Another unit, or a larger amount typed, is another ruler.
        .id("\(edit.choice) \(scale.range.upperBound) \(scale.step)")
        .padding(.horizontal, -Spacing.l)
    }

    private var units: some View {
        PlateGrid(columns: min(4, edit.choices.count)) {
            ForEach(edit.choices, id: \.self) { choice in
                Button(edit.title(of: choice)) { onChange { $0.count(as: choice) } }
                    .buttonStyle(PickStyle(isPicked: choice == edit.choice, isWide: true))
            }
        }
    }
}

/// The food's energy and macros. One that isn't known is a "?", never a zero.
struct NutrientLine: View {
    let nutrients: NutrientMap

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.s) { figures }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .lastTextBaseline, spacing: Spacing.l) { figures }
                VStack(alignment: .leading, spacing: Spacing.s) { figures }
            }
        }
    }

    @ViewBuilder
    private var figures: some View {
        Figure(nutrients[.calories].map(Self.whole) ?? "?", unit: "kcal", font: .footFigure)
            .accessibilityValue(nutrients[.calories] == nil ? Text("not known") : Text(verbatim: ""))
        MacroFigures(items: [nutrients], font: .figure)
    }

    static func whole(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }
}

/// Protein, carbs and fat side by side. When one of the foods doesn't say, the total says "at least".
struct MacroFigures: View {
    let items: [NutrientMap]
    var font: PlateFont = .figureLarge

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            macro(.protein, name: String(localized: "protein"), color: .protein)
            macro(.carbs, name: String(localized: "carbs"), color: .carbs)
            macro(.fatTotal, name: String(localized: "fat"), color: .fat)
        }
    }

    private func macro(_ key: NutrientKey, name: String, color: Color) -> some View {
        let known = items.compactMap { $0[key] }
        let isPartial = !known.isEmpty && known.count < items.count
        return VStack(alignment: .leading, spacing: 0) {
            Figure(known.isEmpty ? "?" : NutrientLine.whole(known.reduce(0, +)), unit: known.isEmpty ? nil : "g", font: font)
            HStack(spacing: Spacing.xs) {
                Circle().fill(color).frame(width: Spacing.s, height: Spacing.s)
                Text(verbatim: isPartial ? String(localized: "\(name), at least") : name)
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(spoken(known, isPartial: isPartial))
    }

    private func spoken(_ known: [Double], isPartial: Bool) -> Text {
        guard !known.isEmpty else { return Text("not known") }
        let total = Format.grams(known.reduce(0, +))
        return isPartial ? Text("at least \(total)") : Text(verbatim: total)
    }
}

/// What the day has left, over the main button: gray for what was eaten before, blue for this.
struct DayLeftCard: View {
    let day: DayLeft
    /// Inside a card already, it has none of its own.
    var isInCard = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    title
                    figures
                }
            } else {
                // Its title goes above where the words are long.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                        title.frame(maxWidth: .infinity, alignment: .leading)
                        // Or they shrink to an equal share while the title has room to spare.
                        Group { figures }.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        title
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) { figures }
                    }
                }
            }
            if let shares = day.shares { bar(shares.before, shares.adding) }
        }
        .padding(isInCard ? 0 : PlateMetrics.padding)
        .background {
            if !isInCard { Color.clear.plateSurface() }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(verbatim: day.title()).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
    }

    @ViewBuilder
    private var figures: some View {
        part(day.energy)
        if let protein = day.protein { part(protein) }
    }

    private func part(_ part: DayLeft.Part) -> some View {
        Figure(part.figure, unit: part.words, font: .figure)
    }

    private func bar(_ before: Double, _ adding: Double) -> some View {
        GeometryReader { geometry in
            HStack(spacing: Spacing.xxs) {
                Rectangle().fill(.inkTertiary).frame(width: max(0, geometry.size.width * before))
                Rectangle().fill(Color.calories).frame(width: max(0, geometry.size.width * adding))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quietFill)
            .clipShape(.capsule)
            .reducedMotionAnimation(.plate, value: adding)
        }
        .frame(height: Spacing.m)
        .accessibilityHidden(true)
    }
}

#Preview("Amount") {
    @Previewable @State var edit = AmountEdit(item: FoodModel.mockChickenBreast.mealItem(amount: 180), food: .mockChickenBreast, usual: nil)
    ScrollView {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            AmountStage(
                edit: edit,
                usual: UsualAmount(item: FoodModel.mockChickenBreast.mealItem(amount: 150), times: 4),
                onChange: { $0(&edit) }, onFigure: { }, onUndo: { }
            )
            NutrientLine(nutrients: edit.item.nutrients)
            DayLeftCard(day: DayLeft(
                moment: .afterThis,
                before: .init(calories: 900, protein: 60),
                adding: .init(calories: edit.item.calories ?? 0, protein: edit.item.proteinGrams ?? 0),
                target: .mock
            ))
        }
        .padding()
    }
    .background(Color.canvas)
}
