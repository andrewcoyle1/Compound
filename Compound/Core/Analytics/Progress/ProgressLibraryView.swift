//
//  ProgressLibraryView.swift
//  Compound
//
//  Everything You Track: what is worth a look, then every figure with something logged, by group.
//

import SwiftUI

struct ProgressLibraryView: View {
    @State var presenter: ProgressLibraryPresenter

    var body: some View {
        PlanPage(title: String(localized: "Everything You Track"), subtitle: "") {
            if presenter.isSearching {
                results
            } else {
                let library = presenter.library
                ProgressRangePicker(range: $presenter.range)
                worthALook(library)
                ForEach(library.sections) { group($0) }
                legend(library)
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.range)
        .reducedMotionAnimation(.plate, value: presenter.opened)
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $presenter.search, prompt: Text("Lifts, measurements, food"))
        .searchToolbarBehavior(.minimize)
        .toolbar {
            DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button("Customize Analytics", systemImage: "slider.horizontal.3") { presenter.onCustomizePressed() }
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    // MARK: - Worth a look

    @ViewBuilder
    private func worthALook(_ library: ProgressLibrary) -> some View {
        if let first = library.findings.first {
            lookTitle
            BigFinding(finding: first, figures: presenter.figures) { presenter.onFindingPressed(first) }
            let others = library.findings.dropFirst()
            if !others.isEmpty {
                let plates = ForEach(others) { finding in
                    SmallFinding(finding: finding, figures: presenter.figures, isAlone: others.count == 1) { presenter.onFindingPressed(finding) }
                }
                // One alone goes across.
                if others.count == 1 { plates } else { PlateGrid { plates } }
            }
        } else if !library.hasChanges {
            lookTitle
            ProgressNote(
                title: String(localized: "Nothing to compare yet"),
                detail: String(localized: "Your weight and the tape need two readings before they can show a change. A lift needs six workouts.")
            )
        } else if !library.looked.isEmpty {
            lookTitle
            ProgressNote(
                title: String(localized: "Nothing stands out"),
                detail: String(localized: "Compound looked at \(library.looked.map(\.name).formatted(.list(type: .and))).")
            )
        }
    }

    private var lookTitle: some View {
        HStack {
            Text("Worth a Look").plateFont(.figure).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.s)
            MethodInfoButton(.worthALook, color: .inkSecondary)
        }
        .padding(.top, Spacing.s)
    }

    // MARK: - A group

    @ViewBuilder
    private func group(_ section: ProgressLibrary.Section) -> some View {
        groupTitle(section.group)
        if !section.isEmpty {
            PlateRows {
                ForEach(presenter.rows(section)) { row($0) }
                if presenter.more(section) > 0 { more(section) }
                if !section.stale.isEmpty {
                    Text("Not logged lately")
                        .plateFont(.noteStrong)
                        .foregroundStyle(.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, Spacing.s)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(section.stale) { row($0) }
                }
            }
        } else if let starter = section.group.starter {
            AddPlate(title: starter.title, detail: starter.detail, symbol: starter.symbol) { presenter.onStarterPressed(starter) }
        }
        PlateButtonPair {
            ForEach(section.group.others) { overview in
                Button(overview.title, systemImage: overview.symbol) { presenter.onOverviewPressed(overview) }
                    .buttonStyle(PlateCanvasStyle())
            }
        }
    }

    private func groupTitle(_ group: ProgressLibrary.Group) -> some View {
        Button { presenter.onOverviewPressed(group.main) } label: {
            HStack(spacing: Spacing.xs) {
                Text(verbatim: group.title).plateFont(.figure)
                Image(systemName: "chevron.forward").plateFont(.plateTitle).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            }
            .frame(minHeight: PlateMetrics.target)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .padding(.top, Spacing.s)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Opens \(group.main.title)")
    }

    private func row(_ row: ProgressRow) -> some View {
        ProgressLibraryRow(row: row, figures: presenter.figures, isHidden: presenter.isHidden(row)) { presenter.onRowPressed(row) }
    }

    private func moreTitle(_ section: ProgressLibrary.Section) -> String {
        let count = presenter.more(section)
        if presenter.opened.contains(section.group) { return String(localized: "Show Fewer") }
        return section.group == .training ? String(localized: "\(count) More Lifts") : String(localized: "\(count) More Measurements")
    }

    private func more(_ section: ProgressLibrary.Section) -> some View {
        Button { presenter.onMorePressed(section.group) } label: {
            HStack {
                Text(verbatim: moreTitle(section)).plateFont(.detailStrong)
                Spacer(minLength: Spacing.s)
                Image(systemName: "chevron.down")
                    .plateFont(.noteStrong)
                    .foregroundStyle(.inkSecondary)
                    .rotationEffect(.degrees(presenter.opened.contains(section.group) ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.s)
            .frame(minHeight: PlateMetrics.action)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
    }

    /// What the two small marks mean. VoiceOver is told beside each.
    private func legend(_ library: ProgressLibrary) -> some View {
        let rows = library.sections.flatMap(\.rows)
        let hasReal = rows.contains { if case .real = $0.change { return !presenter.isHidden($0) } else { return false } }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.l) { marks(rows, hasReal: hasReal) }
            VStack(alignment: .leading, spacing: Spacing.xs) { marks(rows, hasReal: hasReal) }
        }
        .plateFont(.note)
        .foregroundStyle(.inkSecondary)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.s)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func marks(_ rows: [ProgressRow], hasReal: Bool) -> some View {
        if rows.contains(where: \.isOnTab) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: Symbol.onTab)
                Text("on your Progress tab")
            }
        }
        if hasReal {
            HStack(spacing: Spacing.xs) {
                RealChangeMark(isUp: true)
                Text("bigger than its give or take")
            }
        }
    }

    // MARK: - Search

    @ViewBuilder
    private var results: some View {
        let found = presenter.found
        ForEach(found) { found in
            PlateRows(title: found.group.title) {
                ForEach(found.rows) { row($0) }
                ForEach(found.overviews) { overview in
                    TapRow(title: overview.title, symbol: overview.symbol) { presenter.onOverviewPressed(overview) }
                }
            }
        }
        if found.isEmpty {
            ProgressNote(
                symbol: Symbol.search,
                title: String(localized: "Nothing called “\(presenter.search)”"),
                detail: String(localized: "Try a shorter word.")
            )
        }
    }
}

extension CoreRouter {
    func showProgressLibraryView() {
        router.showScreen(.push) { router in
            builder.progressLibraryView(router: router)
        }
    }
}

extension CoreBuilder {
    func progressLibraryView(router: AnyRouter) -> some View {
        ProgressLibraryView(
            presenter: ProgressLibraryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.progressLibraryView(router: router)
    }
}

#Preview("Large Text, Dark") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.progressLibraryView(router: router)
    }
    .dynamicTypeSize(.accessibility3)
    .preferredColorScheme(.dark)
}
