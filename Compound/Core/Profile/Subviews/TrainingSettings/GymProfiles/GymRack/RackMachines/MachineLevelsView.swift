//
//  MachineLevelsView.swift
//  Compound
//
//  A machine with only numbers on it, 1 to 12 or however many. Its sets are logged by level, and no
//  kilos are made up for them.
//

import SwiftUI

enum MachineLevels {
    /// Compound's own choice of what to start from.
    static let usual = 12
    static let range = 2...40

    /// "Level 1 to 12"; `nil` for a machine with weights.
    static func text(_ levels: Int?) -> String? {
        levels.map { String(localized: "Level 1 to \($0)") }
    }
}

struct MachineLevelsDelegate {
    let machineName: String
    let levels: Binding<Int?>
}

@Observable
@MainActor
class MachineLevelsPresenter {
    private let interactor: GlobalInteractor
    private let router: GlobalRouter
    private let delegate: MachineLevelsDelegate

    private(set) var count: Int
    /// It is logged by level already.
    let isOn: Bool

    init(interactor: GlobalInteractor, router: GlobalRouter, delegate: MachineLevelsDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        isOn = delegate.levels.wrappedValue != nil
        count = delegate.levels.wrappedValue ?? MachineLevels.usual
    }

    var machineName: String { delegate.machineName }

    func onViewAppear() {
        interactor.trackEvent(eventName: "MachineLevelsView_Appear", parameters: nil, type: .analytic)
    }

    func onStepped(by change: Int) {
        let new = min(max(count + change, MachineLevels.range.lowerBound), MachineLevels.range.upperBound)
        guard new != count else { return }
        interactor.playHaptic(option: .selection)
        count = new
    }

    func onSavePressed() {
        finish(with: count)
    }

    /// Its stack is as it was before.
    func onHasWeightsPressed() {
        finish(with: nil)
    }

    private func finish(with levels: Int?) {
        delegate.levels.wrappedValue = levels
        interactor.trackEvent(eventName: "MachineLevelsView_Save", parameters: ["levels": levels ?? 0], type: .analytic)
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }
}

struct MachineLevelsView: View {
    @State var presenter: MachineLevelsPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlanPage(title: presenter.machineName, subtitle: String(localized: "only numbers on it")) {
            StageTitle(title: MachineLevels.text(presenter.count) ?? "")
            Text("No kilos on this one? Then we don’t make any up.").plateFont(.body).foregroundStyle(.inkSecondary)
            PlateGrid(spacing: Spacing.s, columns: dynamicTypeSize.isAccessibilitySize ? 3 : 6) {
                ForEach(1...presenter.count, id: \.self) { level in
                    Text(verbatim: level.formatted())
                        .plateFont(.figureMini)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .plateSurface(radius: Radius.l)
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: Spacing.m) {
                Text("The highest number").plateFont(.detailStrong)
                Spacer(minLength: 0)
                Button("One Fewer", systemImage: Symbol.decrease) { presenter.onStepped(by: -1) }
                    .disabled(presenter.count == MachineLevels.range.lowerBound)
                Figure(presenter.count.formatted(), font: .figureSmall)
                Button("One More", systemImage: Symbol.add) { presenter.onStepped(by: 1) }
                    .disabled(presenter.count == MachineLevels.range.upperBound)
            }
            .buttonStyle(.plateRound)
            .buttonRepeatBehavior(.enabled)
            .padding(Spacing.l)
            .plateSurface()
            ProgressNote(
                symbol: Symbol.history,
                title: String(localized: "You still see it go up"),
                detail: String(localized: "Each set says its level, with last time’s beside it.")
            )
            ProgressNote(
                symbol: Symbol.weight,
                title: String(localized: "Not in the weight you lifted"),
                detail: String(localized: "Your sets still count for the muscles they train.")
            )
        }
        .footActions {
            Button("Log by Level", systemImage: Symbol.selected, action: presenter.onSavePressed).buttonStyle(.platePrimaryWide)
            if presenter.isOn {
                Button("It Has Weights", action: presenter.onHasWeightsPressed).buttonStyle(.plateQuietWide)
            }
        }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func machineLevelsView(router: AnyRouter, delegate: MachineLevelsDelegate) -> some View {
        MachineLevelsView(
            presenter: MachineLevelsPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate)
        )
    }
}

extension CoreRouter {
    func showMachineLevelsView(delegate: MachineLevelsDelegate) {
        router.showScreen(.push) { router in
            builder.machineLevelsView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    @Previewable @State var levels: Int?
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.machineLevelsView(router: router, delegate: MachineLevelsDelegate(machineName: "Leg Press", levels: $levels))
    }
}
