//
//  StepsView.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

struct StepsDelegate {
}

/// Steps day by day beside the goal, which is changed here.
struct StepsView: View {

    @State var presenter: StepsPresenter
    let delegate: StepsDelegate

    @State private var picked: Date?

    var body: some View {
        let page = presenter.page
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.entries.isEmpty && page.figures.isEmpty {
                    EmptyPlate(
                        title: String(localized: "No steps yet"),
                        detail: String(localized: "They come from Apple Health by themselves."),
                        actionTitle: String(localized: "Sync from Apple Health")
                    ) { presenter.onAddPressed() }
                    .disabled(presenter.isSyncing)
                } else {
                    filled(page)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle("Steps")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Sync from Apple Health", systemImage: Symbol.regenerate) { presenter.onAddPressed() }
                        .disabled(presenter.isSyncing)
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
        .footAction(String(localized: "Change Your Goal"), symbol: Symbol.goal) { presenter.onChangeGoalPressed() }
        .sheet(isPresented: $presenter.isChangingGoal) {
            StepGoalSheet(goal: presenter.stepGoal) { goal in
                Task { await presenter.onGoalSaved(goal) }
            }
        }
        .onFirstTask { await presenter.onAppear() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private func filled(_ page: StepsPresenter.Page) -> some View {
        let figures = page.figures
        let bar = figures.bars.first { $0.date == picked }
        ProgressHeadline(
            figure: (bar == nil ? figures.average : bar?.reading.amount).map(Self.text) ?? Format.placeholder,
            unit: bar == nil || presenter.range == .year ? String(localized: "steps a day") : String(localized: "steps"),
            side: bar.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) }
                ?? "\(page.daysAtGoal.formatted()) / \(figures.countedDays.count.formatted())",
            sideDetail: bar == nil ? String(localized: "days at your goal") : bar?.isToday == true ? String(localized: "so far") : nil
        )
        .settles(0)
        DayBars(
            bars: figures.bars,
            color: Color.Metric.steps,
            goal: Double(page.goal),
            average: figures.average,
            picked: $picked,
            spoken: spoken
        )
        .settles(1)
        SegmentPills(options: DayRange.allCases, selection: $presenter.range, title: \.title)
        ProgressNote(
            title: figures.change.map { change in
                "\(change.formatted(.number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))) \(presenter.range.beforeText)"
            } ?? String(localized: "The mean of \(figures.countedDays.count) days"),
            detail: String(localized: "Today joins in once it's over. Days with no count are left out.")
        )
        .settles(2)
        AllEntriesPlate(presenter: presenter).settles(3)
    }

    private static func text(_ steps: Double) -> String {
        steps.formatted(.number.precision(.fractionLength(0)))
    }

    private func spoken(_ bar: DailyFigures.Bar) -> String {
        let day = bar.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        guard let amount = bar.reading.amount else { return String(localized: "\(day), nothing counted") }
        return String(localized: "\(day), \(Self.text(amount)) steps")
    }
}

/// The goal on a ruler, or typed.
private struct StepGoalSheet: View {
    let goal: Int
    let onSave: (Int) -> Void

    private static let scale = RulerScale(range: 1_000...30_000, step: 250, marksPerNumber: 4)

    @State private var value: Double
    @State private var typing: KeypadEntry?

    init(goal: Int, onSave: @escaping (Int) -> Void) {
        self.goal = goal
        self.onSave = onSave
        _value = State(initialValue: Double(goal))
    }

    private var text: String { value.formatted(.number.precision(.fractionLength(0))) }

    var body: some View {
        SheetFrame {
            MethodInfoHeader(title: "Your Step Goal", info: .dailyStepGoal).plateFont(.title)
            KeypadField(text: typing?.display() ?? text, unit: String(localized: "steps a day"), isTyping: typing != nil) {
                withReducedMotionAnimation(.plate) {
                    typing = typing == nil ? KeypadEntry(value, fractionDigits: 0, wholeDigits: 5) : nil
                }
            }
            if typing != nil {
                Keypad(entry: Binding(get: { typing ?? KeypadEntry(value, fractionDigits: 0, wholeDigits: 5) }, set: { entry in
                    typing = entry
                    value = entry.value
                }))
            } else {
                Ruler(String(localized: "Step Goal"), value: $value, scale: Self.scale, lastTime: Double(goal)) { value in
                    String(localized: "\(value.formatted(.number.precision(.fractionLength(0)))) steps")
                }
            }
            Button("Save", systemImage: Symbol.selected) { onSave(Int(value)) }
                .buttonStyle(.platePrimaryWide)
                .disabled(value < 1)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.stepsView(router: router, delegate: StepsDelegate())
    }
}

#Preview("Goal") {
    StepGoalSheet(goal: 8_000) { _ in }
}

extension CoreBuilder {

    func stepsView(router: AnyRouter, delegate: StepsDelegate) -> some View {
        StepsView(
            presenter: StepsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {

    /// `themeColor` is what the routers that open it ask with; steps have one color.
    func showStepsView(delegate: StepsDelegate, themeColor: Color? = nil) {
        router.showScreen(.push) { router in
            builder.stepsView(router: router, delegate: delegate)
        }
    }
}
