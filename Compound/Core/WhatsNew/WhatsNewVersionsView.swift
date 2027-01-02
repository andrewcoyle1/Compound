//
//  WhatsNewVersionsView.swift
//  Compound
//
//  Every version and what it changed, from Settings and from the sheet's "smaller changes". It only shows what ships in
//  the app, so it has no presenter.
//

import SwiftUI

struct WhatsNewVersionsView: View {
    let versions: [WhatsNewVersion]
    let current: AppVersion?

    var body: some View {
        PlanPage(title: String(localized: "What's New"), subtitle: "") {
            ForEach(versions) { version in
                heading(version)
                VStack(alignment: .leading, spacing: Spacing.m) {
                    ForEach(version.big) { change in
                        HStack(spacing: PlateMetrics.padding) {
                            WhatsNewTile(picture: WhatsNewPicture(change.picture), isSmall: true)
                            Text(verbatim: change.title.text).plateFont(.plateTitle)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    ForEach(version.rest) { change in
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                            Text(verbatim: "•").accessibilityHidden(true)
                            Text(verbatim: change.title.text).fixedSize(horizontal: false, vertical: true)
                        }
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                    }
                }
                .padding(Spacing.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface()
            }
        }
    }

    private func heading(_ version: WhatsNewVersion) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) { headingWords(version) }
            VStack(alignment: .leading, spacing: 0) { headingWords(version) }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.top, Spacing.m)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func headingWords(_ version: WhatsNewVersion) -> some View {
        Text(verbatim: version.version.description).plateFont(.title)
        Text(verbatim: version.version == current ? String(localized: "\(version.monthText), the one you have") : version.monthText)
            .plateFont(.detail)
            .foregroundStyle(.inkSecondary)
    }
}

/// The steps for putting the What's Next widget on the Home Screen, which only the phone's owner can do.
struct AddWidgetView: View {
    var body: some View {
        PlanPage(title: String(localized: "How to Add It"), subtitle: "") {
            WhatsNewTile(picture: .widget)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.l)
            step(1, "Touch and hold an empty part of your Home Screen.")
            step(2, "Tap Edit, then Add Widget.")
            step(3, "Search for Compound and swipe to What's Next.")
            step(4, "Tap Add Widget, then Done.")
            Text("It offers a meal once you've had it three times.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
                .padding(.horizontal, Spacing.s)
        }
    }

    private func step(_ number: Int, _ words: LocalizedStringKey) -> some View {
        HStack(spacing: Spacing.l) {
            Text(verbatim: number.formatted()).plateFont(.figure).frame(minWidth: ControlSize.icon)
            Text(words).plateFont(.plateTitle).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

extension CoreBuilder {
    func whatsNewVersionsView() -> some View {
        WhatsNewVersionsView(versions: interactor.whatsNewVersions, current: interactor.appVersion)
    }
}

extension CoreRouter {
    func showWhatsNewVersionsView() {
        router.showScreen(.push) { _ in builder.whatsNewVersionsView() }
    }

    func showAddWidgetView() {
        router.showScreen(.push) { _ in AddWidgetView() }
    }
}

#Preview("Versions") {
    NavigationStack {
        WhatsNewVersionsView(versions: (try? WhatsNewNotes.bundled())?.versions ?? [], current: AppVersion("1.4.0"))
    }
}

#Preview("How to add it") {
    NavigationStack { AddWidgetView() }
}
