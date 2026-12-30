import SwiftUI

struct MuscleGroupsDelegate {

}

/// Every muscle's hard sets in the last seven days, on a drawing of the body.
struct MuscleGroupsView: View {

    @State var presenter: MuscleGroupsPresenter
    let delegate: MuscleGroupsDelegate

    private static let widest: CGFloat = 360

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.trained.isEmpty {
                    EmptyPlate(
                        title: String(localized: "Nothing in 7 Days"),
                        detail: String(localized: "Finish a workout and each muscle it trains shows here."),
                        actionTitle: String(localized: "Start Workout"),
                        scene: .bar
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

    /// The body with this week on it, then every muscle in a plate, which is also what VoiceOver reads.
    private var muscles: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            MuscleMap(shades: presenter.shades, onPick: presenter.onMusclePressed)
                .frame(maxWidth: Self.widest)
                .frame(maxWidth: .infinity)
                .settles(0)
            legend
            PlateGrid(columns: 3) {
                ForEach(presenter.trained) { tile($0) }
            }
        }
    }

    private func tile(_ load: MuscleLoad) -> some View {
        Button { presenter.onMusclePressed(load.muscle) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: load.muscle.name).plateFont(.noteStrong).lineLimit(2, reservesSpace: true)
                Text(load.sets, format: .number.precision(.fractionLength(0...1))).plateFont(.figureSmall).lineLimit(1)
            }
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.leading)
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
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
