//
//  RacePlanWeekView.swift
//  Compound
//

import SwiftUI

struct RacePlanWeekView: View {
    @State var presenter: RacePlanWeekPresenter

    var body: some View {
        PlanPage(title: presenter.title, subtitle: "") {
            if let content = presenter.content {
                WeekHoursTitle(content: content, wording: presenter.wording)
                ForEach(presenter.notes) { note in
                    ProgressNote(symbol: note.symbol, title: note.title, detail: note.detail, isWarning: note.isWarning)
                }
                ForEach(content.matches.offers) { offer in
                    RacePlanOfferPlate(
                        offer: offer, detail: presenter.detail(of: offer), isBusy: presenter.isSaving
                    ) { Task { await presenter.onCountPressed(offer, in: content) } }
                }
                sessions(content)
                extra(content)
                if presenter.asksHowYouAre(content) { howAreYou(content) }
            } else {
                StageMessage(String(localized: "This week isn’t in your plan any more."))
            }
        }
        .toolbar {
            if presenter.canShare {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Share", systemImage: Symbol.share) { presenter.onSharePressed() }
                }
            }
        }
        .task { await presenter.onViewAppear() }
    }

    private func sessions(_ content: RacePlanWeek) -> some View {
        VStack(spacing: 0) {
            let rows = presenter.rows(of: content)
            ForEach(rows) { row in
                switch row.content {
                case .session(let planned):
                    PlanSessionRow(
                        planned: planned, workout: content.workouts[planned.index], thresholds: presenter.thresholds,
                        wording: presenter.wording, showsDay: row.showsDay,
                        action: planned.session.kind == .lift ? nil : { presenter.onSessionPressed(planned) }
                    )
                case .race(let race):
                    PlanRaceRow(race: race, wording: presenter.wording, showsDay: row.showsDay)
                }
            }
            if rows.isEmpty {
                Text("Nothing to do this week").plateFont(.body).foregroundStyle(.inkSecondary).padding(.vertical, Spacing.l)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.xs)
        .plateSurface()
    }

    @ViewBuilder
    private func extra(_ content: RacePlanWeek) -> some View {
        if !content.matches.extra.isEmpty {
            PlateRows(title: String(localized: "Also done")) {
                ForEach(content.matches.extra) { session in
                    TapRow(
                        title: session.kind.known?.title ?? session.kind.rawValue.capitalized,
                        detail: presenter.wording.weekday(session.day), value: presenter.wording.length(session.minutes)
                    ) { presenter.onExtraPressed(session) }
                }
            }
        }
    }

    private func howAreYou(_ content: RacePlanWeek) -> some View {
        let state = presenter.state(content)
        return TodayLinkPlate(
            title: state ?? String(localized: "How are you this week?"),
            detail: state == nil
                ? String(localized: "Sore, ill or back from a break? The week changes to fit.")
                : String(localized: "Tap to change how you are")
        ) { presenter.onHowPressed() } leading: { TodayLinkSymbol(symbol: Symbol.health) }
    }
}

/// A race on its own day.
private struct PlanRaceRow: View {
    let race: SeasonRace
    let wording: PlanWording
    let showsDay: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.m) {
            if !dynamicTypeSize.isAccessibilitySize {
                Text(verbatim: showsDay ? wording.shortWeekday(race.day) : "")
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkSecondary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .frame(width: PlanSessionRow.dayWidth, alignment: .leading)
            }
            Image(systemName: Symbol.race)
                .plateFont(.detailStrong)
                .foregroundStyle(Color.onAccent)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: ControlSize.thumbnail, height: ControlSize.thumbnail)
                .background(Color.accentColor, in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: race.distance.title).plateFont(.plateTitle)
                Text("Race day").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.s)
        .frame(minHeight: PlateMetrics.actionWide)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(wording.weekday(race.day)), race day, \(race.distance.title)"))
    }
}

/// Something Apple Health has that isn't counted yet.
private struct RacePlanOfferPlate: View {
    let offer: PlanMatches.Offer
    let detail: String
    let isBusy: Bool
    let onCount: () -> Void

    var body: some View {
        AdaptiveStack(spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                TodayLinkSymbol(symbol: offer.sport.symbol)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).plateFont(.plateTitle)
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Count It", action: onCount).buttonStyle(PickStyle(isPicked: false, isOnCanvas: false)).disabled(isBusy)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    private var title: LocalizedStringKey {
        switch offer.sport {
        case .swim: "A swim in Apple Health"
        case .ride: "A ride in Apple Health"
        case .run: "A run in Apple Health"
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.racePlanWeekView(router: $0, weekId: builder.interactor.racePlan?.weeks.first?.id ?? "") }
}
