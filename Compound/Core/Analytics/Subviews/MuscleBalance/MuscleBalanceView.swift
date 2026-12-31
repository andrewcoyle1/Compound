import SwiftUI

/// Each muscle's hard sets this week against the range for growth. Its tier is the plate's color and a
/// word, never the color alone.
struct MuscleBalanceView: View {

    @State var presenter: MuscleBalancePresenter

    var body: some View {
        PlanPage(title: String(localized: "Muscle Balance"), subtitle: String(localized: "hard sets in the last 7 days")) {
            ForEach(presenter.regions, id: \.self) { region in
                section(region)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { MethodInfoButton(.weeklyVolumeTiers) }
        }
        .onFirstAppear { presenter.loadData() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private func section(_ region: BodyRegion) -> some View {
        let rows = presenter.rows(for: region)
        LibraryHeading(title: presenter.header(for: region))
        PlateGrid(columns: 3) {
            ForEach(rows) { tile($0) }
        }
        if let selected = presenter.selectedRow, rows.contains(selected) { trend(selected) }
        if presenter.showsFooter(for: region) {
            ProgressNote(
                title: String(localized: "What counts"),
                detail: String(localized: "Hard sets in the last 7 days. A muscle an exercise only assists counts half a set. Tap a muscle for its 12-week trend."),
                method: .weeklyHardSets
            )
        }
    }

    private func tile(_ row: MuscleBalanceRow) -> some View {
        let isPicked = presenter.selectedMuscle == row.muscle
        let surface: PlateSurface = isPicked ? .picked : row.status.surface
        return Button { presenter.onMusclePressed(row.muscle) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: row.muscle.name).plateFont(.noteStrong).lineLimit(2, reservesSpace: true)
                Text(row.currentSets, format: .number.precision(.fractionLength(0...1))).plateFont(.figureSmall).lineLimit(1)
                Text(verbatim: row.status.label).plateFont(.note).foregroundStyle(surface.softInk).lineLimit(2, reservesSpace: true)
            }
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.leading)
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface(surface, radius: Radius.l)
        }
        .buttonStyle(.platePress)
        // One element: the muscle and its tier first, the range after.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.muscle.name), \(Format.sets(row.currentSets)), \(row.status.label)")
        .accessibilityValue("Productive range \(rangeText(row.range)) sets a week")
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }

    private func trend(_ row: MuscleBalanceRow) -> some View {
        PlateCard(title: String(localized: "\(row.muscle.name) · last 12 weeks"), detail: row.status.explanation) {
            TrendLine(
                points: presenter.sparklineData(for: row).map { TrendPoint(date: $0.date, value: $0.value) },
                color: .Metric.muscleGroups
            )
            .frame(height: ChartHeight.compact)
            .accessibilityHidden(true)
        }
    }

    private func rangeText(_ range: ClosedRange<Double>) -> String {
        Format.repRange(Int(range.lowerBound), Int(range.upperBound))
    }
}

@MainActor
extension MuscleBalanceStatus {
    /// The same colors as the drawing on Muscles: solid from ten sets, pale from four, dashed under that.
    var surface: PlateSurface {
        switch self {
        case .productive, .high: return .hue(Color.Metric.muscleGroups)
        case .maintaining: return .hue(.muscleSoft)
        case .belowMaintenance: return .missing
        }
    }
}

extension CoreBuilder {

    func muscleBalanceView(router: AnyRouter) -> some View {
        MuscleBalanceView(
            presenter: MuscleBalancePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {

    func showMuscleBalanceView() {
        router.showScreen(.push) { router in
            builder.muscleBalanceView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.muscleBalanceView(router: router)
    }
}
