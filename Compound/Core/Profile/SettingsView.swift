//
//  SettingsView.swift
//  Compound
//
//  What you changed comes first, and the rest is ours until you touch it. Every setting is one tap from
//  here, and Find a Setting is for somebody who doesn't know what it's called.
//

import SwiftUI
import StoreKit

struct SettingsView: View {

    @State var presenter: SettingsPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlanPage(title: String(localized: "Settings"), subtitle: "") {
            if presenter.cantReadSettings {
                ErrorPlate(
                    title: String(localized: "We can't read your settings"),
                    detail: String(localized: "The app runs on the usual ones for now. Yours are safe."),
                    isRetrying: presenter.isReloading, failures: presenter.reloadFailures
                ) { presenter.onReloadPressed() }
            }
            ForEach(presenter.elsewhere) { change in elsewhere(change) }
            headline
            groups
            if presenter.group == .yours {
                yours
            } else {
                PlateGrid {
                    ForEach(presenter.pages) { page in pagePlate(page) }
                    ForEach(presenter.places) { place in placePlate(place) }
                }
            }
        }
        .footCard(foldsBesideTab: true) {
            Button("Find a Setting", systemImage: Symbol.search) { presenter.onFindPressed(nil) }
                .buttonStyle(.platePrimaryWide)
        }
        .manageSubscriptionsSheet(isPresented: $presenter.isManageSubscriptionsPresented)
        .sheet(item: $presenter.openKey) { key in
            SettingSheet(key: key, changer: presenter.changer)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func elsewhere(_ change: SettingElsewhere) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Changed somewhere else").plateFont(.plateTitle)
                Text(verbatim: change.key.title).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            HStack(alignment: .top, spacing: Spacing.m) {
                side(String(localized: "Now"), change.key.text(change.now), String(localized: "from your other device"))
                side(String(localized: "Before"), change.key.text(change.before), String(localized: "from this phone"))
            }
            PlateButtonPair {
                Button("Keep It") { presenter.onKeepElsewherePressed(change) }
                Button("Change It Back", systemImage: Symbol.undo) { presenter.onBackFromElsewherePressed(change) }
            }
            .buttonStyle(.plateQuiet)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private func side(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: title).plateFont(.note).foregroundStyle(.inkSecondary)
            Text(verbatim: value).plateFont(.figureSmall)
            Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var headline: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(presenter.figure, format: .number).plateFont(.figureHuge).contentTransition(.numericText())
            Text(verbatim: presenter.figureDetail).plateFont(.plateTitle)
        }
        .accessibilityElement(children: .combine)
    }

    private var groups: some View {
        // Three across from xxLarge: the grid itself halves the six at the accessibility sizes.
        let isThree = dynamicTypeSize >= .xxLarge && !dynamicTypeSize.isAccessibilitySize
        return PlateGrid(spacing: Spacing.xs, columns: isThree ? 3 : SettingGroup.allCases.count) {
            ForEach(SettingGroup.allCases) { group in
                let isPicked = group == presenter.group
                Button { presenter.group = group } label: {
                    VStack(spacing: Spacing.xs) {
                        Image(systemName: group.symbol)
                            .plateFont(.plateTitle)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .frame(height: PlateMetrics.check)
                        Text(verbatim: group.title).plateFont(.noteStrong).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
                    .padding(.vertical, Spacing.s)
                    .padding(.horizontal, Spacing.xxs)
                    .frame(maxWidth: .infinity)
                    .plateSurface(isPicked ? .picked : .surface)
                }
                .buttonStyle(.platePress)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
    }

    // MARK: - What you changed

    @ViewBuilder private var yours: some View {
        let changed = presenter.changer.changed
        if changed.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Nothing to set up").plateFont(.title)
                Text("It all works as it is. If something bothers you, say it in your own words:")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                FlowLayout(spacing: Spacing.s) {
                    ForEach(FindSettingPresenter.examples, id: \.self) { words in
                        Button(words) { presenter.onFindPressed(words) }
                            .buttonStyle(PickStyle(isPicked: false, isOnCanvas: false))
                    }
                }
                .padding(.top, Spacing.xs)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        } else {
            PlateGrid {
                ForEach(changed) { key in changedPlate(key) }
            }
            Button("Put It All Back", systemImage: Symbol.undo) { presenter.onPlacePressed(.startOver) }
                .buttonStyle(.plateQuietWide)
        }
    }

    private func changedPlate(_ key: SettingKey) -> some View {
        Button { presenter.openKey = key } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                SettingPicture(key: key, value: presenter.changer.value(key))
                Spacer(minLength: Spacing.s)
                Text(verbatim: key.title).plateFont(.note).foregroundStyle(.inkSecondary)
                Text(verbatim: presenter.changer.text(key)).plateFont(.plateTitle)
                Text("was \(presenter.changer.oursText(key))").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .plateFace()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: presenter.changer.spoken(key)))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - A group

    private func pagePlate(_ page: SettingPage) -> some View {
        Button { presenter.onPagePressed(page) } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Image(systemName: page.symbol).plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                Text(verbatim: page.title).plateFont(.note).foregroundStyle(.inkSecondary)
                Text(verbatim: presenter.changer.summary(page)).plateFont(.plateTitle)
            }
            .plateFace()
        }
        .buttonStyle(.platePress)
    }

    private func placePlate(_ place: SettingPlace) -> some View {
        Button { presenter.onPlacePressed(place) } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Image(systemName: place.symbol).plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                Text(verbatim: place.title).plateFont(.plateTitle)
                Text(verbatim: presenter.detail(place)).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .foregroundStyle(place == .delete ? Color.danger : .inkPrimary)
            .plateFace()
        }
        .buttonStyle(.platePress)
    }
}

private extension View {
    func plateFace() -> some View {
        multilineTextAlignment(.leading)
            .lineLimit(3)
            .minimumScaleFactor(0.8)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
    }
}

extension CoreBuilder {
    func settingsView(router: AnyRouter) -> some View {
        SettingsView(
            presenter: SettingsPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        )
    }
}

extension CoreRouter {

    func showSettingsView() {
        router.showScreen(.push) { router in
            builder.settingsView(router: router)
        }
    }
}

// MARK: - Previews
#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.settingsView(router: router)
    }
}
