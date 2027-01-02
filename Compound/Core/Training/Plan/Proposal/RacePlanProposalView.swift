//
//  RacePlanProposalView.swift
//  Compound
//

import SwiftUI

struct RacePlanProposalView: View {
    @State var presenter: RacePlanProposalPresenter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            if presenter.isOffered {
                StageTitle(title: presenter.title)
                StageMessage(presenter.detail)
                PlateRows(title: presenter.fromWords, method: presenter.method) {
                    ForEach(presenter.changes) { change in row(change) }
                }
                ProgressNote(
                    symbol: presenter.staysSymbol, title: presenter.staysTitle,
                    detail: String(localized: "It starts from what you did and builds from there.")
                )
                ProgressNote(
                    symbol: Symbol.info, title: String(localized: "Nothing changes unless you say so"),
                    detail: String(localized: "Keep yours and Compound won’t ask again for two weeks.")
                )
            } else {
                StageTitle(title: String(localized: "Your plan still fits"))
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
        .footActions {
            if presenter.isOffered {
                PlateButtonPair {
                    Button("Use the New Plan", systemImage: Symbol.selected) { Task { await presenter.onUsePressed() } }
                        .buttonStyle(.platePrimaryWide)
                    // As wide as its own words, so that the longer ones beside it aren't shrunk.
                    Button("Keep Mine") { Task { await presenter.onKeepPressed() } }
                        .buttonStyle(PlateQuietStyle(height: PlateMetrics.actionWide, isWide: dynamicTypeSize.isAccessibilitySize))
                }
                .disabled(presenter.isSaving)
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func row(_ change: RacePlanProposalPresenter.Change) -> some View {
        AdaptiveStack(spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Image(systemName: change.symbol).plateFont(.plateTitle).symbolColumn().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: change.title).plateFont(.plateTitle)
                    Text("now \(change.was)").plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: change.now).plateFont(.figure)
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    RouterView { RacePlanMomentScreen(router: $0, moment: .proposal) }
}
