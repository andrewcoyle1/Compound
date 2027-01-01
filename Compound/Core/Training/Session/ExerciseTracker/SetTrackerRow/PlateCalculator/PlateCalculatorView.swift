//
//  PlateCalculatorView.swift
//  Compound
//
//  Opened from the loading bar above the weight keyboard: the set's weight on the bar, the bar
//  the gym loads, and the plates it has. Done saves both to the gym; Close discards them.
//

import SwiftUI

struct PlateCalculatorView: View {

    @State var presenter: PlateCalculatorPresenter

    private static let columns = 4

    var body: some View {
        PlanPage(title: String(localized: "Plates"), subtitle: presenter.subtitle ?? "") {
            bar
            barSection
            PlateGrid(columns: Self.columns) {
                ForEach(presenter.plateChoices) { choice in
                    Button { presenter.onPlateToggled(choice) } label: {
                        PlateDisc(
                            weight: WeightStepper.format(choice.weight), hex: presenter.colour(of: choice.weight),
                            detail: presenter.detail(of: choice), isUsed: presenter.count(of: choice.weight) > 0, isOn: choice.isOn
                        )
                    }
                    .buttonStyle(.platePress)
                    .accessibilityAddTraits(choice.isOn ? .isSelected : [])
                }
            }
            Text("Tap a plate your gym doesn't have to leave it out.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .toolbar {
            // Done saves the bar and plates to the gym; Close leaves the gym as it was.
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }
            }
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .onAppear { presenter.onViewAppear() }
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let loading = presenter.loading {
                HeadlineFigure(value: WeightStepper.format(loading.perSide.reduce(0, +)), unit: presenter.sideUnit)
                BarSleeveDiagram(perSide: loading.perSide, plates: presenter.step.plates)
                    .frame(height: ChartHeight.compact)
                    .accessibilityHidden(true)
                Text(verbatim: loading.remainder).plateFont(.detail).foregroundStyle(.inkSecondary)
            } else if let text = presenter.notLoadableText {
                Label(text, systemImage: Symbol.warning).plateFont(.plateTitle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.l)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var barSection: some View {
        let choices = presenter.barChoices
        if choices.count > 1 {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                LabeledContent {
                    Picker("Bar Weight", selection: Binding(
                        get: { presenter.chosenBarId ?? "" },
                        set: { presenter.onBarChosen($0) }
                    )) {
                        ForEach(choices) { choice in
                            Text(choice.title).tag(choice.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                } label: {
                    Text("Bar Weight").plateFont(.plateTitle)
                }
                Text("Used for every exercise on this bar at this gym.").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .padding(Spacing.l)
            .plateSurface()
        }
    }
}

/// One weight of plate: its color, and how many go on each side.
private struct PlateDisc: View {
    let weight: String
    let hex: String?
    let detail: String
    let isUsed: Bool
    let isOn: Bool

    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = 40

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Circle()
                .fill(hex.map { Color(hex: $0) } ?? Color.quietFill)
                .frame(width: size, height: size)
                // The number sits on the gym's own color, whatever that is, so it brings its own ground.
                .overlay {
                    Text(verbatim: weight)
                        .plateFont(.noteStrong)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(.inkPrimary)
                        .padding(.horizontal, Spacing.xs)
                        .background(Color.surface, in: .capsule)
                }
                .opacity(isOn ? 1 : 0.3)
            Text(verbatim: detail)
                .plateFont(.note)
                .foregroundStyle(isUsed ? .inkPrimary : .inkSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, Spacing.s)
        .padding(.horizontal, Spacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .plateSurface(isOn ? .surface : .missing, isRinged: isUsed)
        .accessibilityElement(children: .combine)
    }
}

extension CoreBuilder {
    func plateCalculatorView(router: AnyRouter, delegate: PlateCalculatorDelegate) -> some View {
        PlateCalculatorView(
            presenter: PlateCalculatorPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showPlateCalculatorView(delegate: PlateCalculatorDelegate) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.plateCalculatorView(router: router, delegate: delegate)
        }
    }
}

extension PlateCalculatorDelegate {
    /// For previews and screenshots.
    static var sample: PlateCalculatorDelegate {
        PlateCalculatorDelegate(
            gym: .mock,
            equipment: EquipmentRef(kind: .loadableBar, id: "barbell"),
            unit: .kilograms,
            total: 70,
            onSave: { _ in }
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.plateCalculatorView(
            router: router,
            delegate: .sample
        )
    }
}
