import SwiftUI

struct MuscleGroupsDelegate {

}

/// Every muscle's hard sets in the last seven days, each as large as its share.
struct MuscleGroupsView: View {

    @State var presenter: MuscleGroupsPresenter
    let delegate: MuscleGroupsDelegate

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Smaller than this many sets and a tile couldn't hold its name.
    private static let smallestTile = 3.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.trained.isEmpty {
                    EmptyPlate(
                        title: String(localized: "Nothing in 7 Days"),
                        detail: String(localized: "Finish a workout and each muscle it trains shows here."),
                        actionTitle: String(localized: "Start Workout")
                    ) {
                        presenter.onStartWorkoutPressed()
                    }
                } else {
                    muscles
                    if presenter.underBandCount > 0 {
                        ProgressNote(
                            title: String(localized: "\(presenter.underBandCount) muscles are under 10 sets"),
                            detail: String(localized: "10 to 20 a week is the range for every muscle."),
                            method: .weeklyVolumeTiers
                        )
                    } else {
                        ProgressNote(title: String(localized: "Every muscle you trained got 10 sets or more"), method: .weeklyVolumeTiers)
                    }
                    if let names = presenter.restingNames {
                        ProgressNote(title: String(localized: "Not trained in 7 days"), detail: names)
                    }
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .navigationTitle("Muscles")
        .navigationSubtitle("hard sets in the last 7 days")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MethodInfoButton(.weeklyHardSets)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Muscle Balance", systemImage: "square.grid.3x3.fill") { presenter.onMuscleBalancePressed() }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private var muscles: some View {
        let trained = presenter.trained
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Spacing.s) {
                ForEach(trained) { load in
                    tile(load).frame(minHeight: PlateMetrics.height)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.s) {
                TreemapLayout(values: trained.map { max($0.sets, Self.smallestTile) }) {
                    ForEach(trained) { tile($0) }
                }
                .frame(height: min(480, 64 * CGFloat(trained.count) + 64))
                legend
            }
            // The tiles share the screen, so their type can only grow so far.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }

    private func tile(_ load: MuscleLoad) -> some View {
        Button { presenter.onMusclePressed(load.muscle) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: load.muscle.name)
                    .plateFont(.detailStrong)
                    .lineLimit(2)
                Spacer(minLength: 0)
                Text(load.sets, format: .number.precision(.fractionLength(0...1)))
                    .plateFont(.figureSmall)
                    .lineLimit(1)
            }
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.leading)
            .padding(Spacing.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .plateSurface(surface(load.tier), radius: Radius.l)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: load.muscle.name))
        .accessibilityValue(Text(verbatim: "\(Format.sets(load.sets)), \(load.tier.label)"))
        .accessibilityAddTraits(.isButton)
    }

    private func surface(_ tier: MuscleBalanceStatus) -> PlateSurface {
        switch tier {
        case .productive, .high: return .hue(Color.Metric.muscleGroups)
        case .maintaining: return .hue(.muscleSoft)
        case .belowMaintenance: return .missing
        }
    }

    private var legend: some View {
        HStack(spacing: Spacing.m) {
            key(String(localized: "10 or more")) { RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(Color.Metric.muscleGroups) }
            key(String(localized: "4 to 9")) { RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(Color.muscleSoft) }
            key(String(localized: "fewer")) { DashedOutline(radius: Radius.s) }
        }
        .accessibilityHidden(true)
    }

    private func key(_ title: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: Spacing.xs) {
            swatch().frame(width: Spacing.l, height: Spacing.l)
            Text(verbatim: title).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
        }
    }
}

extension CoreBuilder {

    func muscleGroupsView(router: AnyRouter, delegate: MuscleGroupsDelegate) -> some View {
        MuscleGroupsView(
            presenter: MuscleGroupsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showMuscleGroupsView(delegate: MuscleGroupsDelegate) {
        router.showScreen(.push) { router in
            builder.muscleGroupsView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = MuscleGroupsDelegate()

    return RouterView { router in
        builder.muscleGroupsView(router: router, delegate: delegate)
    }

}
