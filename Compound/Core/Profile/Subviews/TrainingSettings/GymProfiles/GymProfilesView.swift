import SwiftUI

/// The gyms, the usual one black. Tap one for what is on its rack.
struct GymProfilesView: View {

    @State var presenter: GymProfilesPresenter

    var body: some View {
        PlanPage(title: String(localized: "Your Gyms"), subtitle: String(localized: "tap one for what's in it")) {
            if presenter.gymProfiles.isEmpty {
                EmptyPlate(
                    title: String(localized: "No Gyms Yet"),
                    detail: String(localized: "Add the gyms you train at and the equipment each one has."),
                    actionTitle: String(localized: "Add a Gym"),
                    scene: .bar
                ) {
                    presenter.onAddGymProfilePressed()
                }
            } else {
                if let usual = presenter.favouriteGymProfile { plate(usual, isUsual: true) }
                ForEach(presenter.nonFavouriteGymProfiles) { plate($0, isUsual: false) }
            }
        }
        .footCard(phase: presenter.gymProfiles.isEmpty, foldsBesideTab: true, staysWhole: presenter.gymProfiles.isEmpty) {
            if !presenter.gymProfiles.isEmpty {
                Button("Add a Gym", systemImage: Symbol.add) { presenter.onAddGymProfilePressed() }
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func plate(_ gym: GymProfileModel, isUsual: Bool) -> some View {
        let surface: PlateSurface = isUsual ? .picked : .surface
        return Button { presenter.onGymProfilePressed(gymProfile: gym) } label: {
            HStack(spacing: Spacing.m) {
                picture(gym)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if isUsual { Text("Your usual gym").plateFont(.noteStrong).foregroundStyle(surface.softInk) }
                    Text(verbatim: gym.name).plateFont(.title)
                    Text("\(gym.activeEquipmentCount) pieces of equipment").plateFont(.detail).foregroundStyle(surface.softInk)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Spacing.l)
            // The menu is laid over this corner.
            .padding(.trailing, PlateMetrics.target - Spacing.l)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .contextMenu { actions(gym, isUsual: isUsual) }
        .overlay(alignment: .trailing) {
            Menu { actions(gym, isUsual: isUsual) } label: {
                Image(systemName: Symbol.more)
                    .plateFont(.plateTitle)
                    .foregroundStyle(surface.ink)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    .contentShape(.rect)
            }
            .accessibilityLabel(Text("More for \(gym.name)"))
        }
    }

    @ViewBuilder
    private func picture(_ gym: GymProfileModel) -> some View {
        if let url = gym.imageUrl {
            ImageLoaderView(urlString: url)
                .frame(width: ControlSize.row, height: ControlSize.row)
                .clipShape(.rect(cornerRadius: Radius.m, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func actions(_ gym: GymProfileModel, isUsual: Bool) -> some View {
        if !isUsual {
            Button("Make It Your Usual", systemImage: Symbol.favorite) { presenter.favouriteGymProfile(profile: gym) }
        }
        Button("Delete", systemImage: Symbol.delete, role: .destructive) { presenter.onDeleteGymProfilePressed(profile: gym) }
    }
}

extension CoreBuilder {
    
    func gymProfilesView(router: AnyRouter) -> some View {
        GymProfilesView(
            presenter: GymProfilesPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
    
}

extension CoreRouter {
    
    func showGymProfilesView() {
        router.showScreen(.push) { router in
            builder.gymProfilesView(router: router)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    
    return RouterView { router in
        builder.gymProfilesView(router: router)
    }
    
}
