//
//  TakeDataOutView.swift
//  Compound
//
//  What was logged, as files a spreadsheet can open. They are made on this phone and go only where the
//  person sends them.
//

import SwiftUI

@MainActor
protocol TakeDataOutInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var userMeals: [MealLogModel] { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    var mesocycles: [Mesocycle] { get }
    var userWorkoutTemplates: [WorkoutTemplateModel] { get }
    var currentDietPlan: DietPlan? { get }
}

extension CoreInteractor: TakeDataOutInteractor { }

@MainActor
protocol TakeDataOutRouter: ShareSheetRouter { }

extension CoreRouter: TakeDataOutRouter { }

@Observable
@MainActor
class TakeDataOutPresenter {
    private let interactor: TakeDataOutInteractor
    private let router: TakeDataOutRouter

    private(set) var isMaking = false
    /// The files there is something to put in.
    private(set) var parts: [DataExport.Part] = []

    init(interactor: TakeDataOutInteractor, router: TakeDataOutRouter) {
        self.interactor = interactor
        self.router = router
    }

    private var export: DataExport {
        let inPlans = Set(interactor.mesocycles.flatMap(\.workoutTemplates).map(\.id))
        return DataExport(
            sessions: interactor.workoutSessions,
            meals: interactor.userMeals,
            measurements: interactor.bodyMeasurements,
            plans: interactor.mesocycles,
            workouts: interactor.userWorkoutTemplates.filter { !inPlans.contains($0.id) },
            dietPlan: interactor.currentDietPlan,
            weightUnit: interactor.currentUser?.submittedWeightUnitPreference == .pounds ? .pounds : .kilograms,
            lengthUnit: interactor.currentUser?.submittedLengthUnitPreference ?? .centimeters
        )
    }

    func onViewAppear() {
        interactor.trackEvent(eventName: "TakeDataOutView_Appear", parameters: nil, type: .analytic)
        parts = export.parts
    }

    /// The files stay only as long as this page.
    func onViewDisappear() {
        DataExport.clear()
    }

    func onMakePressed() async {
        guard !isMaking else { return }
        isMaking = true
        defer { isMaking = false }
        do {
            let files = try await export.write()
            interactor.trackEvent(eventName: "TakeDataOutView_Make_Success", parameters: ["files": files.count], type: .analytic)
            interactor.playHaptic(option: .success)
            router.showShareSheet(items: files)
        } catch {
            interactor.trackEvent(eventName: "TakeDataOutView_Make_Fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Make the Files"), error: error)
        }
    }
}

extension DataExport {
    /// Told from what there is, without writing out every row.
    var parts: [Part] {
        Part.allCases.filter { part in
            switch part {
            case .workouts: sessions.contains { $0.isFinishedWorkout && $0.exercises.contains { $0.sets.contains { $0.completedAt != nil } } }
            case .meals: meals.contains { !$0.items.isEmpty }
            case .body: measurements.contains { $0.deletedAt == nil }
            case .plans: !plansAreEmpty
            case .targets: dietPlan?.days.isEmpty == false
            }
        }
    }

    private var plansAreEmpty: Bool {
        (plans.flatMap(\.workoutTemplates) + workouts).allSatisfy { workout in workout.exercises.allSatisfy { $0.setTargets.isEmpty } }
    }
}

struct TakeDataOutView: View {
    @State var presenter: TakeDataOutPresenter

    var body: some View {
        PlanPage(title: String(localized: "Take My Data Out"), subtitle: "") {
            if presenter.parts.isEmpty {
                ProgressNote(
                    symbol: Symbol.spreadsheet,
                    title: String(localized: "Nothing to take yet"),
                    detail: String(localized: "What you log can be taken out from here.")
                )
            } else {
                HeadlineFigure(value: presenter.parts.count.formatted(), unit: presenter.parts.count == 1 ? String(localized: "file") : String(localized: "files"))
                    .accessibilityAddTraits(.isHeader)
                Text("for any app that opens spreadsheets").plateFont(.body).foregroundStyle(.inkSecondary)
                PlateGrid {
                    ForEach(presenter.parts) { part in tile(part) }
                }
                ProgressNote(
                    symbol: Symbol.info,
                    title: String(localized: "Made on this phone"),
                    detail: String(localized: "They go only where you send them. Your photos aren't in them.")
                )
            }
        }
        .modifier(MakeFoot(presenter: presenter))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func tile(_ part: DataExport.Part) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Image(systemName: part.symbol).plateFont(.plateTitle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: part.title).plateFont(.plateTitle)
                Text(verbatim: part.detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

private struct MakeFoot: ViewModifier {
    let presenter: TakeDataOutPresenter

    func body(content: Content) -> some View {
        if presenter.parts.isEmpty {
            content
        } else {
            content.footAction(String(localized: "Make the Files"), symbol: Symbol.spreadsheet, isEnabled: !presenter.isMaking) {
                Task { await presenter.onMakePressed() }
            }
        }
    }
}

extension CoreBuilder {
    func takeDataOutView(router: AnyRouter) -> some View {
        TakeDataOutView(presenter: TakeDataOutPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showTakeDataOutView() {
        router.showScreen(.push) { router in builder.takeDataOutView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { builder.takeDataOutView(router: $0) }
}
