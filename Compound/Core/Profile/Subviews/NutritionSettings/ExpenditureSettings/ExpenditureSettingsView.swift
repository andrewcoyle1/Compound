import SwiftUI

struct ExpenditureSettingsDelegate {
    
}

struct ExpenditureSettingsView: View {
    
    @State var presenter: ExpenditureSettingsPresenter
    let delegate: ExpenditureSettingsDelegate
    
    var body: some View {
        PlanPage(title: String(localized: "What You Burn"), subtitle: "") {
            estimate
            SettingSection(title: "How It Learns", note: "Dynamic learns from your logged intake and your weight trend, day by day. Fixed holds the figure where it is.") {
                picks(String(localized: "Calculation Mode"), options: presenter.calculationModes, selection: $presenter.calculationMode)
                SwitchPlate(
                    title: String(localized: "Step-Informed Updates"), detail: String(localized: "Use your steps to update expenditure sooner"),
                    isOn: Binding(get: { presenter.stepInformedUpdates }, set: { presenter.stepInformedUpdates = $0 })
                )
                picks(String(localized: "Algorithm"), options: presenter.algorithmVersions, selection: $presenter.algorithmVersion)
            }
            SettingSection(title: "Before It Has Learned", method: .restingMetabolicRate) {
                picks(String(localized: "BMR Equation"), options: presenter.bmrEquations, selection: $presenter.bmrEquation)
                picks(String(localized: "Estimation Method"), options: presenter.estimationMethods, selection: $presenter.estimationMethod)
                ChoiceRow(
                    title: String(localized: "Calculation Start Date"), detail: presenter.calculationStartDateLabel,
                    symbol: Symbol.calendar, isPicked: false
                ) {
                    presenter.onEditStartDatePressed()
                }
            }
        }
        .sheet(isPresented: $presenter.isChoosingStartDate) {
            startDatePicker
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    /// Today's figure and one line saying where it came from. The controls below all change this
    /// number, so it belongs above them rather than on another screen.
    private var estimate: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Text("Today").plateFont(.detailStrong)
                Spacer(minLength: Spacing.s)
                MethodInfoButton(.adaptiveExpenditure)
            }
            Text(verbatim: presenter.expenditureValueText).plateFont(.figureLarge)
            Group {
                if let rangeText = presenter.expenditureRangeText { Text(verbatim: rangeText) }
                Text(verbatim: presenter.expenditureStatusText)
                if let stepText = presenter.stepAdjustmentText { Text(verbatim: stepText) }
            }
            .plateFont(.note)
            .foregroundStyle(.inkSecondary)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private var startDatePicker: some View {
        NavigationStack {
            VStack {
                DatePicker(
                    "Start date",
                    selection: Binding(
                        get: { presenter.calculationStartDate },
                        // Picking a day is the whole choice, so it closes the sheet too.
                        set: {
                            presenter.calculationStartDate = $0
                            presenter.isChoosingStartDate = false
                        }
                    ),
                    in: ...Date(),
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                Button("Use Default") {
                    presenter.onClearStartDatePressed()
                }
                .padding(.top)
                Spacer(minLength: 0)
            }
            .padding(.horizontal)
            .navigationTitle("Calculation Start")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { presenter.onCancelStartDatePressed() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { presenter.isChoosingStartDate = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func picks<Option: Hashable & ExpenditureOptionDescribing>(_ title: String, options: [Option], selection: Binding<Option>) -> some View {
        SettingPicks(title: title, options: options, selection: selection) { $0.title }
    }
}

/// Lets one picker helper serve every expenditure option enum without repeating it four times.
protocol ExpenditureOptionDescribing {
    var title: String { get }
    var subtitle: String { get }
}

extension ExpenditureEstimationMethod: ExpenditureOptionDescribing { }
extension BMREquation: ExpenditureOptionDescribing { }
extension ExpenditureCalculationMode: ExpenditureOptionDescribing { }
extension ExpenditureAlgorithmVersion: ExpenditureOptionDescribing { }

extension CoreBuilder {
    
    func expenditureSettingsView(router: AnyRouter, delegate: ExpenditureSettingsDelegate) -> some View {
        ExpenditureSettingsView(
            presenter: ExpenditureSettingsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showExpenditureSettingsView(delegate: ExpenditureSettingsDelegate) {
        router.showScreen(.push) { router in
            builder.expenditureSettingsView(router: router, delegate: delegate)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = ExpenditureSettingsDelegate()
    
    return RouterView { router in
        builder.expenditureSettingsView(router: router, delegate: delegate)
    }
    
}
