//
//  FoodUnitsView.swift
//  Compound
//

import SwiftUI

/// Which units a food's amount offers. Each food remembers its own, so there is little to set.
struct FoodUnitsView: View {
    @State var presenter: FoodUnitsPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                group("Weight and Volume") {
                    choice("Grams and ml", detail: "no ounces", isPicked: presenter.units.system == .metric) { presenter.onSystemPressed(.metric) }
                    choice("Ounces", detail: "no grams", isPicked: presenter.units.system == .imperial) { presenter.onSystemPressed(.imperial) }
                    choice("Both", detail: "for labels from two countries", isPicked: presenter.units.system == .both) { presenter.onSystemPressed(.both) }
                }
                .settles(0)
                group("Cups") {
                    choice("US Cup", detail: "240 ml, as on labels", isPicked: presenter.units.cup == .american) { presenter.onCupPressed(.american) }
                    choice("Metric Cup", detail: "250 ml", isPicked: presenter.units.cup == .metric) { presenter.onCupPressed(.metric) }
                }
                .settles(1)
                Text("Each food opens in the unit you last used for it. What you have logged doesn't change.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .settles(2)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle("Food Units")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
    }

    private func group(_ title: LocalizedStringKey, @ViewBuilder choices: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title).plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            PlateGrid { choices() }
        }
    }

    private func choice(
        _ title: LocalizedStringResource,
        detail: LocalizedStringResource,
        isPicked: Bool,
        action: @escaping () -> Void
    ) -> some View {
        ChoicePlate(title: String(localized: title), detail: String(localized: detail), isPicked: isPicked, action: action)
    }
}

extension CoreBuilder {
    func foodUnitsView(router _: AnyRouter) -> some View {
        FoodUnitsView(presenter: FoodUnitsPresenter(interactor: interactor))
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.foodUnitsView(router: router)
    }
}
