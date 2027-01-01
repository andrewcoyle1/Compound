//
//  FindSettingView.swift
//  Compound
//
//  Four ways to a setting without its name: point at it on a small copy of a screen, stop what the app
//  just did, say it in your own words, or say only when it bothers you. A search never ends in nothing.
//

import SwiftUI

struct FindSettingView: View {
    @State var presenter: FindSettingPresenter
    let delegate: FindSettingDelegate

    private static let pickedID = "picked"

    var body: some View {
        ScrollViewReader { reader in
            PlanPage(title: String(localized: "Find a Setting"), subtitle: "") {
                if let moment = presenter.moment {
                    pictures(moment)
                } else {
                    modes
                    switch presenter.mode {
                    case .point: point
                    case .justNow: justNow
                    case .say: say
                    }
                }
            }
            .onChange(of: presenter.picked) { _, picked in
                guard picked != nil else { return }
                withReducedMotionAnimation(.plate) { reader.scrollTo(Self.pickedID, anchor: .bottom) }
            }
        }
        .footCard(foldsBesideTab: true) {
            SearchFoot(prompt: String(localized: "Say it in your own words"), text: $presenter.text)
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
    }

    private var modes: some View {
        PlateGrid(columns: FindMode.allCases.count) {
            ForEach(FindMode.allCases) { mode in
                ChoicePlate(title: mode.title, symbol: mode.symbol, isPicked: presenter.mode == mode) { presenter.mode = mode }
            }
        }
    }

    // MARK: - Point at it

    @ViewBuilder private var point: some View {
        SegmentPills(options: FindScene.allCases, selection: $presenter.scene) { $0.title }
        FindSceneView(scene: presenter.scene, unit: presenter.unit, picked: $presenter.picked)
        if let picked = presenter.picked {
            result(picked).id(Self.pickedID)
        } else {
            Text("Everything with a ring can be changed.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
        noWords
    }

    private var noWords: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Not there? When does it bother you?").plateFont(.plateTitle).padding(.top, Spacing.m)
            PlateGrid {
                ForEach(FindMoment.allCases) { moment in
                    ChoicePlate(title: moment.title, detail: moment.detail, symbol: moment.symbol, isPicked: false) { presenter.moment = moment }
                }
            }
        }
    }

    // MARK: - Just now

    @ViewBuilder private var justNow: some View {
        let happened = presenter.justNow()
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("What did we just do?").plateFont(.title)
            Text(happened.isEmpty
                 ? "Nothing by ourselves in the last day. When we beep, buzz or keep the screen on, you can stop it here."
                 : "If it bothered you, stop it here.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
        ForEach(happened) { event in
            let isOff = presenter.changer.value(event.key) == .flag(false)
            HStack(spacing: Spacing.m) {
                Image(systemName: event.key.symbol).plateFont(.plateTitle).symbolColumn().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: event.title).plateFont(.plateTitle)
                    Text(event.date, format: .relative(presentation: .named)).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                Spacer(minLength: Spacing.s)
                Button(isOff ? "Stopped" : "Stop It") { presenter.onStopPressed(event.key) }
                    .buttonStyle(PickStyle(isPicked: isOff, isOnCanvas: false))
                    .accessibilityHint(Text(verbatim: event.key.title))
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
    }

    // MARK: - Say it

    @ViewBuilder private var say: some View {
        if presenter.isSearching {
            let results = presenter.results
            if let answer = results.answer {
                Text(verbatim: answer).plateFont(.plateTitle)
            } else if results.isClosest {
                Text("We don't know that word yet. These are the closest.").plateFont(.plateTitle)
            }
            ForEach(results.found) { find in result(find) }
            tellUs
        } else {
            Text("Try your own words").plateFont(.title)
            FlowLayout(spacing: Spacing.s) {
                ForEach(FindSettingPresenter.examples, id: \.self) { words in
                    Button(words) { presenter.text = words }.buttonStyle(PickStyle(isPicked: false))
                }
            }
            noWords
        }
    }

    private var tellUs: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("None of these?").plateFont(.plateTitle).padding(.top, Spacing.m)
            HStack(spacing: Spacing.s) {
                Button("Point at It") {
                    presenter.text = ""
                    presenter.mode = .point
                }
                Button("Write to Us") { presenter.onTellUsPressed() }
            }
            .buttonStyle(.plateQuietWide)
            Text("A person reads it. Your words go only if you send them.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
    }

    // MARK: - All of them

    @ViewBuilder private func pictures(_ moment: FindMoment) -> some View {
        Button("Back", systemImage: Symbol.back) { presenter.moment = nil }.buttonStyle(.plateQuiet)
        Text(verbatim: moment.title).plateFont(.title)
        ForEach(moment.finds) { find in result(find, saysWhere: moment == .anything) }
        tellUs
    }

    @ViewBuilder private func result(_ find: SettingFind, saysWhere: Bool = true) -> some View {
        switch find {
        case .setting(let key):
            SettingCard(key: key, changer: presenter.changer, saysWhere: saysWhere)
        case .place(let place):
            ChoiceRow(title: place.title, detail: place.detail, symbol: place.symbol, isPicked: false) { presenter.onPlacePressed(place) }
        }
    }
}

extension CoreBuilder {
    func findSettingView(router: AnyRouter, delegate: FindSettingDelegate = FindSettingDelegate()) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        // The places open from this page, so they need its router and not the Settings page's.
        let places = SettingsPresenter(interactor: interactor, router: coreRouter)
        return FindSettingView(
            presenter: FindSettingPresenter(interactor: interactor, router: coreRouter, delegate: delegate) { places.onPlacePressed($0) },
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showFindSettingView(delegate: FindSettingDelegate) {
        router.showScreen(.push) { router in
            builder.findSettingView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.findSettingView(router: router)
    }
}
