//
//  AboutYouView.swift
//  Compound
//

import SwiftUI

@MainActor
protocol AboutYouInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var currentWeightKilograms: Double? { get }
    func saveUserCompleteAccountSetup(input: [String: any DMCodableSendable]) async throws
    func readSexFromAppleHealth() async -> Gender?
    func readDateOfBirthFromAppleHealth() async -> Date?
    func readHeightCentimetersFromAppleHealth() async -> Double?
    func readWeightKilogramsFromAppleHealth() async -> Double?
}

extension CoreInteractor: AboutYouInteractor { }

@MainActor
protocol AboutYouRouter: GlobalRouter { }

extension CoreRouter: AboutYouRouter { }

/// The five answers as plates, with the one being asked in the foot. After the last, what they come to.
struct AboutYouView: View {
    @State var presenter: AboutYouPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The question is too tall for the foot then, and would cover the page.
    private var asksOnPage: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        if presenter.stage == .notice {
            HealthNoticeView(presenter: presenter.notice)
                .onChange(of: presenter.notice.isAccepted) { presenter.onNoticeAccepted() }
        } else {
            answers
        }
    }

    private var answers: some View {
        PlanPage(title: String(localized: "About You"), subtitle: "") {
            number(presenter.stage == .number ? presenter.burnKcal : nil)
            if asksOnPage, let question = presenter.question {
                ask(question)
                    .padding(PlateMetrics.padding)
                    .plateSurface()
                    .id(question)
            }
            PlateGrid(columns: 3) {
                ForEach(AboutYouPresenter.Question.allCases) { plate($0) }
            }
            if presenter.stage == .number {
                ProgressNote(
                    title: String(localized: "That is a start, not a verdict"),
                    detail: String(localized: "A formula can be a few hundred calories off for one person. Your own logs correct it."),
                    method: .formulaExpenditure
                )
            }
        }
        .footCard(phase: presenter.stage) { foot }
        .reducedMotionAnimation(.plate, value: presenter.stage)
        .onAppear { presenter.onViewAppear() }
    }

    private func number(_ burn: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("You burn about").plateFont(.title).foregroundStyle(.inkSecondary)
            Text(verbatim: burn?.formatted() ?? "?")
                .plateFont(.hero)
                .foregroundStyle(burn == nil ? Color.inkTertiary : .inkPrimary)
            Text("kcal a day").plateFont(.title)
        }
        .padding(.bottom, Spacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func plate(_ question: AboutYouPresenter.Question) -> some View {
        let isPicked = presenter.question == question
        let answer = presenter.answer(question)
        return Button { presenter.onQuestionPressed(question) } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(question.name).plateFont(.noteStrong)
                Text(verbatim: answer ?? "?")
                    .plateFont(.figureSmall)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface(isPicked ? .picked : answer == nil ? .missing : .surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(question.name))
        .accessibilityValue(Text(verbatim: answer ?? String(localized: "not answered")))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if let question = presenter.question {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if !asksOnPage { ask(question) }
                Button(
                    presenter.isLast ? String(localized: "Show My Number") : String(localized: "That's Right"),
                    systemImage: Symbol.nextField
                ) { Task { await presenter.onNextPressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.canGoOn || presenter.isSaving)
                    .accessibilityIdentifier("AboutYou.next")
            }
            .id(question)
        } else {
            Button("Done", systemImage: Symbol.selected) { presenter.onDonePressed() }
                .buttonStyle(.platePrimaryWide)
                .accessibilityIdentifier("AboutYou.done")
        }
    }

    private func ask(_ question: AboutYouPresenter.Question) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(question.title).plateFont(.title)
                Text(question.detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            control(question)
            if presenter.canType { RulerKeypadButton(isTyping: presenter.typing != nil, onPress: presenter.onTypePressed) }
            if question != .day, presenter.typing == nil { fill }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func control(_ question: AboutYouPresenter.Question) -> some View {
        switch question {
        case .sex:
            FlowLayout(spacing: Spacing.s) {
                pick(String(localized: "Female"), presenter.sex == .female) { presenter.onSexPicked(.female) }
                pick(String(localized: "Male"), presenter.sex == .male) { presenter.onSexPicked(.male) }
                pick(String(localized: "Rather not"), presenter.sex == .preferNotToSay) { presenter.onSexPicked(.preferNotToSay) }
            }
        case .born:
            Figure(presenter.figure(Int(presenter.year).formatted(.number.grouping(.never))), font: .footFigure)
            rulerOrKeypad {
                Ruler(
                    String(localized: "Year of birth"), value: $presenter.year, scale: presenter.yearScale,
                    label: { Int($0).formatted(.number.grouping(.never)) },
                    spoken: { Int($0).formatted(.number.grouping(.never)) }
                )
            }
        case .height:
            HStack {
                Figure(presenter.figure(presenter.words(height: presenter.height)), font: .footFigure)
                Spacer(minLength: Spacing.s)
                units([LengthUnitPreference.centimeters, .inches], presenter.lengthUnit, presenter.onLengthUnitPicked) {
                    $0 == .inches ? "ft" : "cm"
                }
            }
            rulerOrKeypad {
                Ruler(
                    String(localized: "Height"), value: $presenter.height, scale: presenter.heightScale,
                    label: presenter.lengthUnit == .inches ? { presenter.words(height: $0) } : nil,
                    spoken: presenter.words(height:)
                )
                .id(presenter.lengthUnit)
            }
        case .weight:
            HStack {
                Figure(presenter.figure(presenter.weight.formatted(.number.precision(.fractionLength(1)))), font: .footFigure)
                Spacer(minLength: Spacing.s)
                units([WeightUnitPreference.kilograms, .pounds], presenter.weightUnit, presenter.onWeightUnitPicked, title: \.abbreviation)
            }
            rulerOrKeypad {
                Ruler(
                    String(localized: "Weight"), value: $presenter.weight, scale: presenter.weightScale,
                    spoken: presenter.words(weight:)
                )
                .id(presenter.weightUnit)
            }
        case .day:
            dayPicks
        }
    }

    @ViewBuilder
    private var dayPicks: some View {
        FlowLayout(spacing: Spacing.s) {
            ForEach(ActivityLevel.allCases, id: \.self) { level in
                pick(level.shortName, presenter.day == level) { presenter.onDayPicked(level) }
                    .accessibilityHint(Text(verbatim: level.detailDescription))
            }
        }
        if let day = presenter.day {
            Text(verbatim: day.detailDescription).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
    }

    @ViewBuilder
    private func rulerOrKeypad<Content: View>(@ViewBuilder ruler: () -> Content) -> some View {
        if let typing = presenter.typing {
            Keypad(entry: Binding(get: { presenter.typing ?? typing }, set: { presenter.onTyped($0) }))
        } else {
            ruler()
            if !presenter.isGiven {
                Text(presenter.canType ? "Slide the ruler or type it" : "Slide the ruler")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
        }
    }

    private func pick(_ title: String, _ isPicked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(verbatim: title) }
            .buttonStyle(PickStyle(isPicked: isPicked, isOnCanvas: false))
            .sensoryFeedback(.selection, trigger: isPicked) { _, isPicked in isPicked }
    }

    private func units<Unit: Hashable>(
        _ options: [Unit], _ selection: Unit, _ onPick: @escaping (Unit) -> Void, title: @escaping (Unit) -> String
    ) -> some View {
        HStack(spacing: Spacing.xs) {
            ForEach(options, id: \.self) { unit in
                pick(title(unit), unit == selection) { onPick(unit) }
            }
        }
    }

    @ViewBuilder
    private var fill: some View {
        Button("Fill from Apple Health", systemImage: Symbol.health) { Task { await presenter.onFillFromHealthPressed() } }
            .buttonStyle(.plateQuietWide)
            .disabled(presenter.fill == .loading)
        if presenter.fill == .notFound {
            Text("Nothing found in Apple Health, or access is off.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
    }
}

/// The five answers, then the screen that is worked out from them.
struct AboutYouGate<Questions: View, Content: View>: View {
    @State var isPassed: Bool
    @ViewBuilder let questions: (_ onDone: @escaping () -> Void) -> Questions
    @ViewBuilder let content: () -> Content

    var body: some View {
        if isPassed {
            content()
        } else {
            questions { isPassed = true }
        }
    }
}

extension AboutYouPresenter.Question {
    var name: LocalizedStringKey {
        switch self {
        case .sex: return "Sex"
        case .born: return "Born"
        case .height: return "Height"
        case .weight: return "Weight"
        case .day: return "Your day"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .sex: return "Sex, for the calorie formula"
        case .born: return "What year?"
        case .height: return "How tall?"
        case .weight: return "What do you weigh?"
        case .day: return "What is a usual day like?"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .sex: return "Nobody sees it. Rather not takes the middle."
        case .born: return "Age changes what you burn a little."
        case .height: return "Set it once."
        case .weight: return "A guess will do. Weigh in later and it follows."
        case .day: return "Count your workouts in."
        }
    }
}

extension CoreBuilder {
    func aboutYouView(router: AnyRouter, onDone: (() -> Void)? = nil) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return AboutYouView(presenter: AboutYouPresenter(
            interactor: interactor,
            router: coreRouter,
            notice: HealthNoticePresenter(interactor: interactor, router: coreRouter),
            onDone: onDone
        ))
    }

    /// `content`, once the health notice is accepted and there is a body to work it out for.
    func afterAboutYou<Content: View>(router: AnyRouter, @ViewBuilder content: @escaping () -> Content) -> some View {
        AboutYouGate(
            isPassed: interactor.currentUser?.hasBodyDetails ?? true,
            questions: { onDone in self.aboutYouView(router: router, onDone: onDone) },
            content: { self.afterHealthNotice(router: router, content: content) }
        )
    }
}

extension CoreRouter {
    func showAboutYouView() {
        router.showScreen(.push) { router in
            builder.aboutYouView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.aboutYouView(router: router)
    }
}
