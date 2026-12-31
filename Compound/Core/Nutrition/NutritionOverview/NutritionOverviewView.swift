import SwiftUI

struct NutritionOverviewDelegate {
    var dayKey: String = Date().dayKey
    var eventParameters: [String: Any]? { nil }
}

struct NutritionOverviewView: View {

    @State var presenter: NutritionOverviewPresenter
    let delegate: NutritionOverviewDelegate

    var body: some View {
        PlanPage(title: String(localized: "Nutrition Overview"), subtitle: "") {
            decision
            calories
            contributors
            nutrients(String(localized: "Carb Breakdown"), carbs)
            nutrients(String(localized: "Fat Breakdown"), fats)
            nutrients(String(localized: "Vitamins"), vitamins)
            nutrients(String(localized: "Minerals"), minerals)
            nutrients(String(localized: "Other"), other)
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }

    // MARK: - The one thing to decide

    /// The check-in takes the new target's place while it is due, because the target is the check-in's last
    /// step: the same decision twice, once without the week's figures, invites a stray tap.
    @ViewBuilder
    private var decision: some View {
        if presenter.dueCheckInWeekStart != nil {
            decisionPlate(
                title: String(localized: "Weekly check-in ready"),
                message: String(localized: "Review the week and update your program.")
            ) {
                Button("Start", action: presenter.onStartCheckInPressed).buttonStyle(.platePrimary)
                Button("Skip This Week", action: presenter.onSkipCheckInPressed).buttonStyle(.plateQuiet)
            }
        } else if let summary = presenter.proposalSummary {
            decisionPlate(title: String(localized: "New targets suggested"), message: summary, method: .targetProposal) {
                Button("Accept", action: presenter.onAcceptProposalPressed).buttonStyle(.platePrimary)
                Button("Not now", action: presenter.onDismissProposalPressed).buttonStyle(.plateQuiet)
            }
        }
    }

    private func decisionPlate(
        title: String,
        message: String,
        method: MethodInfo? = nil,
        @ViewBuilder buttons: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top) {
                SheetTitle(title: title, detail: message).frame(maxWidth: .infinity, alignment: .leading)
                if let method { MethodInfoButton(method, color: .inkSecondary) }
            }
            AdaptiveStack(spacing: Spacing.s, content: buttons)
        }
        .padding(Spacing.l)
        .plateSurface()
    }

    // MARK: - Calories and macros

    private var calories: some View {
        let totals = presenter.totals
        return VStack(alignment: .leading, spacing: Spacing.m) {
            ProgressHeadline(
                figure: totals.calories.formatted(.number.precision(.fractionLength(0))),
                unit: "kcal",
                sideDetail: presenter.target.map { String(localized: "of \($0.calories.formatted(.number.precision(.fractionLength(0))))") }
            )
            if let target = presenter.target {
                GrowBar(fraction: presenter.caloriesProgress, color: .calories).accessibilityHidden(true)
                MacroBars(
                    eaten: .init(protein: totals.proteinGrams, carbs: totals.carbGrams, fat: totals.fatGrams),
                    targets: .init(protein: target.proteinGrams, carbs: target.carbGrams, fat: target.fatGrams)
                )
            } else {
                PlateGrid(columns: 3) {
                    macro(.protein, totals.proteinGrams)
                    macro(.carbs, totals.carbGrams)
                    macro(.fat, totals.fatGrams)
                }
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .overlay(alignment: .topTrailing) {
            MethodInfoButton(.macroSplit, color: .inkSecondary).frame(width: PlateMetrics.target, height: PlateMetrics.target)
        }
    }

    private func macro(_ macro: Macro, _ grams: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(macro.title).plateFont(.noteStrong)
            Text(verbatim: grams > 0 ? Format.grams(grams) : Format.placeholder).plateFont(.figureSmall)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Where it came from

    @ViewBuilder
    private var contributors: some View {
        Button(
            presenter.showsContributors ? "Hide What It Came From" : "What It Came From",
            systemImage: Symbol.nutrition
        ) {
            withReducedMotionAnimation(.plate) { presenter.showsContributors.toggle() }
        }
        .buttonStyle(PlateCanvasStyle())
        if presenter.showsContributors && !presenter.topContributors.isEmpty {
            PlateRows(title: String(localized: "Top Contributors")) {
                ForEach(presenter.topContributors) { contributor in
                    ValueRow(
                        name: contributor.displayName,
                        detail: [
                            String(localized: "\(Format.grams(contributor.proteinGrams)) P"),
                            String(localized: "\(Format.grams(contributor.fatGrams)) F"),
                            String(localized: "\(Format.grams(contributor.carbGrams)) C")
                        ].joined(separator: " · "),
                        value: Format.kcal(contributor.calories)
                    )
                }
            }
        }
    }

    // MARK: - Nutrient breakdowns

    /// The nutrients the day has figures for; none, and there is no plate.
    @ViewBuilder
    private func nutrients(_ title: String, _ items: [NutrientAmount]) -> some View {
        let available = items.filter { $0.value != nil }
        if !available.isEmpty {
            PlateRows(title: title) {
                ForEach(available, id: \.name) { nutrient in
                    ValueRow(name: nutrient.name, value: nutrient.formattedValue)
                }
            }
        }
    }

    private var carbs: [NutrientAmount] {
        let breakdown = presenter.breakdown
        return [
            NutrientAmount(name: String(localized: "Fiber"), value: breakdown.fiberGrams, unit: "g"),
            NutrientAmount(name: String(localized: "Sugar"), value: breakdown.sugarGrams, unit: "g"),
            NutrientAmount(name: String(localized: "Net Carbs"), value: breakdown.netCarbsGrams, unit: "g")
        ]
    }

    private var fats: [NutrientAmount] {
        let breakdown = presenter.breakdown
        return [
            NutrientAmount(name: String(localized: "Saturated"), value: breakdown.fatSaturatedGrams, unit: "g"),
            NutrientAmount(name: String(localized: "Monounsaturated"), value: breakdown.fatMonounsaturatedGrams, unit: "g"),
            NutrientAmount(name: String(localized: "Polyunsaturated"), value: breakdown.fatPolyunsaturatedGrams, unit: "g")
        ]
    }

    private var vitamins: [NutrientAmount] {
        let breakdown = presenter.breakdown
        return [
            NutrientAmount(name: String(localized: "Vitamin A"), value: breakdown.vitaminAMcg, unit: "mcg"),
            NutrientAmount(name: String(localized: "Vitamin B6"), value: breakdown.vitaminB6Mg, unit: "mg"),
            NutrientAmount(name: String(localized: "Vitamin B12"), value: breakdown.vitaminB12Mcg, unit: "mcg"),
            NutrientAmount(name: String(localized: "Vitamin C"), value: breakdown.vitaminCMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Vitamin D"), value: breakdown.vitaminDMcg, unit: "mcg"),
            NutrientAmount(name: String(localized: "Vitamin E"), value: breakdown.vitaminEMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Vitamin K"), value: breakdown.vitaminKMcg, unit: "mcg"),
            NutrientAmount(name: String(localized: "Thiamin"), value: breakdown.thiaminMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Riboflavin"), value: breakdown.riboflavinMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Niacin"), value: breakdown.niacinMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Pantothenic Acid"), value: breakdown.pantothenicAcidMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Folate"), value: breakdown.folateMcg, unit: "mcg")
        ]
    }

    private var minerals: [NutrientAmount] {
        let breakdown = presenter.breakdown
        return [
            NutrientAmount(name: String(localized: "Sodium"), value: breakdown.sodiumMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Potassium"), value: breakdown.potassiumMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Calcium"), value: breakdown.calciumMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Iron"), value: breakdown.ironMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Magnesium"), value: breakdown.magnesiumMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Zinc"), value: breakdown.zincMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Copper"), value: breakdown.copperMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Manganese"), value: breakdown.manganeseMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Phosphorus"), value: breakdown.phosphorusMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Selenium"), value: breakdown.seleniumMcg, unit: "mcg")
        ]
    }

    private var other: [NutrientAmount] {
        let breakdown = presenter.breakdown
        return [
            NutrientAmount(name: String(localized: "Cholesterol"), value: breakdown.cholesterolMg, unit: "mg"),
            NutrientAmount(name: String(localized: "Caffeine"), value: breakdown.caffeineMg, unit: "mg")
        ]
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = NutritionOverviewDelegate()

    return RouterView { router in
        builder.nutritionOverviewView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func nutritionOverviewView(router: AnyRouter, delegate: NutritionOverviewDelegate) -> some View {
        NutritionOverviewView(
            presenter: NutritionOverviewPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showNutritionOverviewView(delegate: NutritionOverviewDelegate) {
        router.showScreen(.push) { router in
            builder.nutritionOverviewView(router: router, delegate: delegate)
        }
    }

}
