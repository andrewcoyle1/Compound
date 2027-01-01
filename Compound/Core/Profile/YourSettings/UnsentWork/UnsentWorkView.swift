//
//  UnsentWorkView.swift
//  Compound
//
//  Before signing out: what is on this phone and hasn't gone up yet. It isn't lost by signing out, because
//  the phone keeps it for this account, but nobody else sees it until they sign in here again.
//

import SwiftUI

struct UnsentWorkDelegate {
    var work: UnsentWork
    var onSignOut: @MainActor () -> Void
}

@MainActor
protocol UnsentWorkInteractor: GlobalInteractor {
    func unsentWork() async -> UnsentWork
}

extension CoreInteractor: UnsentWorkInteractor { }

@Observable
@MainActor
final class UnsentWorkPresenter {
    private let interactor: UnsentWorkInteractor
    private let delegate: UnsentWorkDelegate
    private let pause: Duration

    /// Looked at this often after Send. Compound's own choice.
    static let looks = 15

    private(set) var work: UnsentWork
    private(set) var isSending = false
    private(set) var hasFailed = false

    init(interactor: UnsentWorkInteractor, delegate: UnsentWorkDelegate, pause: Duration = .seconds(1)) {
        self.interactor = interactor
        self.delegate = delegate
        self.pause = pause
        work = delegate.work
    }

    var title: String {
        if work.isEmpty { return String(localized: "All sent") }
        guard work.workouts.isEmpty else { return String(localized: "Wait for \(work.workouts.count) workouts") }
        return String(localized: "Wait for what you logged")
    }

    var detail: String {
        work.isEmpty
            ? String(localized: "Everything you logged is in your account.")
            : String(localized: "Still on this phone, not in your account yet.")
    }

    /// "3 meals, 1 weigh-in"
    var others: String? {
        let parts = [
            work.meals > 0 ? String(localized: "\(work.meals) meals") : nil,
            work.weighIns > 0 ? String(localized: "\(work.weighIns) weigh-ins") : nil
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    func onViewAppear() {
        interactor.trackEvent(eventName: "UnsentWorkView_Appear", parameters: ["workouts": work.workouts.count], type: .analytic)
    }

    /// The phone sends by itself whenever it can, so this only waits and looks.
    func onSendPressed() async {
        guard !isSending else { return }
        guard !interactor.isOffline else {
            hasFailed = true
            return
        }
        isSending = true
        hasFailed = false
        defer { isSending = false }
        for _ in 0..<Self.looks {
            work = await interactor.unsentWork()
            if work.isEmpty {
                interactor.playHaptic(option: .success)
                return
            }
            try? await Task.sleep(for: pause)
        }
        hasFailed = true
    }

    func onSignOutPressed() { delegate.onSignOut() }
}

struct UnsentWorkView: View {
    @State var presenter: UnsentWorkPresenter

    var body: some View {
        PlanPage(title: String(localized: "Sign Out"), subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: presenter.title).plateFont(.figure).accessibilityAddTraits(.isHeader)
                StageMessage(presenter.detail)
            }
            ForEach(presenter.work.workouts) { workout in
                ProgressNote(
                    symbol: Symbol.workout, title: workout.name,
                    detail: workout.date.formatted(.dateTime.weekday(.wide).hour().minute())
                )
            }
            if let others = presenter.others { ProgressNote(symbol: Symbol.meal, title: others) }
            if !presenter.work.isEmpty {
                ProgressNote(
                    symbol: Symbol.offline,
                    title: presenter.hasFailed ? String(localized: "Not sent yet") : String(localized: "It needs a signal"),
                    detail: String(localized: "Sign out now, and it stays on this phone until you sign in here again. Everything else is in your account."),
                    isWarning: presenter.hasFailed
                )
            }
        }
        .footCard(foldsBesideTab: true) { foot }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder private var foot: some View {
        if presenter.work.isEmpty {
            Button("Sign Out", role: .destructive) { presenter.onSignOutPressed() }.buttonStyle(.plateQuietWide)
        } else {
            VStack(spacing: Spacing.s) {
                Button { Task { await presenter.onSendPressed() } } label: {
                    if presenter.isSending { ProgressView() } else { Text("Send It First") }
                }
                .buttonStyle(.platePrimaryWide)
                .disabled(presenter.isSending)
                Button("Sign Out Anyway", role: .destructive) { presenter.onSignOutPressed() }
                    .buttonStyle(.plateQuietWide)
                    .leftOutWhenFolded()
            }
        }
    }
}

extension CoreBuilder {
    func unsentWorkView(delegate: UnsentWorkDelegate) -> some View {
        UnsentWorkView(presenter: UnsentWorkPresenter(interactor: interactor, delegate: delegate))
    }
}

extension CoreRouter {
    func showUnsentWorkView(delegate: UnsentWorkDelegate) {
        router.showScreen(.push) { _ in
            builder.unsentWorkView(delegate: delegate)
        }
    }
}

extension UnsentWork {
    static let mock = UnsentWork(workouts: [
        Workout(id: "1", name: "Pull Day A", date: .now.addingTimeInterval(-7_200)),
        Workout(id: "2", name: "Legs", date: .now.addingTimeInterval(-180_000))
    ], meals: 3)
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return NavigationStack { builder.unsentWorkView(delegate: UnsentWorkDelegate(work: .mock, onSignOut: { })) }
}
