//
//  YourPlanSpellViews.swift
//  Compound
//

import SwiftUI

// MARK: - A break from losing

struct YourPlanBreakView: View {
    @Bindable var presenter: YourPlanPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                EatHeadline(kcal: presenter.breakKcal, beside: String(localized: "for a while"))
                SegmentPills(options: [1, 2], selection: $presenter.breakWeeks) { String(localized: "\($0) weeks") }
                ProgressNote(
                    symbol: Symbol.calendar,
                    title: String(localized: "Back to \(presenter.whole(presenter.plan?.days.average?.calories ?? 0)) on \(presenter.day(presenter.breakEnd))"),
                    detail: presenter.breakDetail
                )
                ProgressNote(
                    title: String(localized: "You eat what you burn"),
                    detail: String(localized: "Your weight may go up a little at first. That is expected.")
                )
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .planPart("A Break from Losing", presenter.breakSubtitle)
        .partFoot(presenter) {
            Button("Take \(String(localized: "\(presenter.breakWeeks) weeks"))", systemImage: Symbol.pause) {
                Task { await presenter.onTakeBreakPressed() }
            }
            .buttonStyle(.platePrimaryWide)
        }
    }
}

// MARK: - One bigger day

struct YourPlanBiggerDayView: View {
    @Bindable var presenter: YourPlanPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                FlowLayout(spacing: Spacing.s) {
                    ForEach(Array(presenter.biggerDays.enumerated()), id: \.offset) { index, date in
                        Button(date.formatted(.dateTime.weekday(.abbreviated).day())) { presenter.onBiggerDayPicked(index) }
                            .buttonStyle(PickStyle(isPicked: presenter.biggerIndex == index))
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Figure(presenter.whole(presenter.biggerValue), unit: "kcal", font: .hero)
                    Ruler(String(localized: "Calories"), value: $presenter.biggerValue, scale: presenter.biggerScale) { Format.kcal($0) }
                        .id(presenter.biggerIndex)
                }
                if let days = presenter.biggerSpell?.days {
                    PlanWeekBars(days: days, high: [DietPlan.weekdayIndex(of: presenter.biggerDate)], height: 140)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                ProgressNote(
                    title: presenter.biggerNote,
                    detail: String(localized: "The 7 days add up to the same, and then your week is back as it was."),
                    method: .calorieCycling
                )
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .planPart("One Bigger Day", String(localized: "in your next 7 days"))
        .partFoot(presenter) {
            Button("Save the 7 Days", systemImage: Symbol.selected) { Task { await presenter.onSaveBiggerDayPressed() } }
                .buttonStyle(.platePrimaryWide)
                .disabled(presenter.biggerSpell == nil)
        }
    }
}

// MARK: - Your own numbers

struct YourPlanOwnView: View {
    @Bindable var presenter: YourPlanPresenter

    @State private var open: OwnNumbers.Macro = .protein

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                EatHeadline(kcal: Int(presenter.ownDay.calories.rounded()), beside: String(localized: "adds up from the grams"))
                PlateGrid(columns: 3) {
                    tile("Protein", .protein, .protein)
                    tile("Carbs", .carbs, .carbs)
                    tile("Fat", .fat, .fat)
                }
                Ruler(String(localized: "Grams"), value: grams, scale: RulerScale(range: 0...600, step: 1, marksPerNumber: 10)) { Format.grams($0) }
                    .id(open)
                if presenter.isOwnTooLow {
                    ProgressNote(
                        symbol: Symbol.warning,
                        title: presenter.limitTitle(.floor(kcal: Int(presenter.floorKcal))),
                        detail: presenter.limitDetail(.floor(kcal: Int(presenter.floorKcal))),
                        method: .calorieFloor,
                        isWarning: true
                    )
                } else {
                    ProgressNote(title: String(localized: "Yours stay as you set them"), detail: presenter.ownDetail)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .planPart("Your Own Numbers", String(localized: "from a coach, or from you"))
        .partFoot(presenter) {
            VStack(spacing: Spacing.m) {
                if presenter.isOwn {
                    Button("Work Them Out for Me", systemImage: Symbol.undo) { Task { await presenter.onLetAppWorkItOutPressed() } }
                        .buttonStyle(.plateQuietWide)
                }
                Button("Use These", systemImage: Symbol.selected) { Task { await presenter.onUseOwnPressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.isOwnTooLow)
            }
        }
        .onAppear { presenter.onOwnOpened() }
    }

    private var grams: Binding<Double> {
        Binding(get: { presenter.own?[open] ?? 0 }, set: { presenter.own?[open] = $0 })
    }

    private func tile(_ name: LocalizedStringKey, _ macro: OwnNumbers.Macro, _ color: Color) -> some View {
        Button { open = macro } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Circle().fill(color).frame(width: 12, height: 12).accessibilityHidden(true)
                    Text(name).plateFont(.noteStrong)
                }
                Figure(presenter.whole(presenter.own?[macro] ?? 0), unit: "g", font: .figureSmall)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.target, alignment: .leading)
            .plateSurface()
            .overlay {
                if open == macro {
                    RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(.tint, lineWidth: PlateMetrics.ring)
                }
            }
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(open == macro ? .isSelected : [])
    }
}

// MARK: - Pieces

/// "Eat 2,890 kcal a day", and a word beside it.
private struct EatHeadline: View {
    let kcal: Int
    let beside: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Eat").plateFont(.title).foregroundStyle(.inkSecondary)
            Figure(kcal.formatted(), font: .hero)
            Text("kcal a day").plateFont(.title)
            Text(verbatim: beside).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The foot of a page that saves by itself, and leaves once it has.
    fileprivate func partFoot(_ presenter: YourPlanPresenter, @ViewBuilder _ foot: @escaping () -> some View) -> some View {
        modifier(PartFoot(presenter: presenter, foot: foot))
    }
}

private struct PartFoot<Foot: View>: ViewModifier {
    let presenter: YourPlanPresenter
    @ViewBuilder let foot: () -> Foot

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .footCard(foldsBesideTab: true) { foot().disabled(presenter.isSaving) }
            .onChange(of: presenter.partDone) { dismiss() }
    }
}
