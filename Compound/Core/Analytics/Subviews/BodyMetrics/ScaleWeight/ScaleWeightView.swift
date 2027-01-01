import SwiftUI

struct ScaleWeightDelegate {

}

/// Every weigh-in on its own plate, a month at a time. One far off the others is marked, and what it
/// was probably meant to be is one tap.
struct ScaleWeightView: View {

    @State var presenter: ScaleWeightPresenter
    let delegate: ScaleWeightDelegate

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let weighIns = presenter.weighIns
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: PlateMetrics.gap) {
                ForEach(weighIns.months()) { month in
                    Section {
                        ForEach(month.items) { plate($0) }
                    } header: {
                        Text(month.start, format: .dateTime.month(.wide).year())
                            .plateFont(.plateTitle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, Spacing.s)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .overlay {
            if weighIns.items.isEmpty {
                EmptyPlate(title: String(localized: "No Weigh-Ins"), detail: String(localized: "Weigh in to draw the line."))
                    .padding(.horizontal, Spacing.l)
            }
        }
        .navigationTitle("Every Weigh-In")
        .navigationBarTitleDisplayMode(.inline)
        .footCard(phase: phase, foldsBesideTab: true, staysWhole: presenter.pickedId != nil || presenter.deleted != nil) { foot(weighIns) }
        .task { await presenter.onAppear() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap), count: dynamicTypeSize.isAccessibilitySize ? 1 : 3)
    }

    private var phase: String {
        "\(presenter.pickedId ?? "") \(presenter.changing != nil) \(presenter.deleted?.id ?? "")"
    }

    private func plate(_ item: WeighIns.Item) -> some View {
        let isPicked = item.id == presenter.pickedId
        return Button { presenter.onPicked(item) } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    Text(item.entry.date, format: .dateTime.month(.abbreviated).day())
                        .plateFont(.note)
                        .opacity(0.7)
                    Spacer(minLength: 0)
                    if item.isFarOff {
                        Image(systemName: Symbol.warning)
                            .plateFont(.noteStrong)
                            .foregroundStyle(isPicked ? Color.onAccent : .warning)
                    }
                }
                Text(verbatim: presenter.figure(item.kilograms)).plateFont(.figure)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(Spacing.m)
            .plateSurface(isPicked ? .picked : .surface, radius: PlateMetrics.keyRadius)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.entry.date, format: .dateTime.month(.wide).day().year()))
        .accessibilityValue(Text(verbatim: "\(presenter.figure(item.kilograms)) \(presenter.weightUnit.abbreviation)"))
        .accessibilityHint(item.isFarOff ? Text("Far off the others") : Text(verbatim: ""))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - The foot

    @ViewBuilder
    private func foot(_ weighIns: WeighIns) -> some View {
        if let item = weighIns.items.first(where: { $0.id == presenter.pickedId }) {
            if presenter.changing != nil {
                change(item)
            } else {
                picked(item, likely: presenter.likelyMeant(item, in: weighIns))
            }
        } else {
            VStack(spacing: Spacing.s) {
                if presenter.deleted != nil {
                    Button("Put It Back", systemImage: Symbol.undo) { Task { await presenter.onPutBackPressed() } }
                        .buttonStyle(.plateQuietWide)
                }
                Button("Weigh In", systemImage: Symbol.add) { presenter.onAddPressed() }
                    .buttonStyle(.platePrimaryWide)
            }
        }
    }

    private func picked(_ item: WeighIns.Item, likely: Double?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if item.isFarOff {
                    Text("Far off the others").plateFont(.plateTitle)
                    Text("So it isn't in your trend. If the next one is like it, the trend follows.")
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                } else {
                    Text(item.entry.date, format: .dateTime.weekday(.wide).month(.wide).day()).plateFont(.plateTitle)
                    Text(item.entry.date, format: .dateTime.hour().minute())
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                }
            }
            PlateButtonPair {
                Button("Delete", systemImage: Symbol.delete, role: .destructive) { Task { await presenter.onDeletePressed(item) } }
                    .buttonStyle(.plateQuietWide)
                if likely != nil {
                    Button("Change", systemImage: Symbol.edit) { presenter.onChangePressed(item) }
                        .buttonStyle(.plateQuietWide)
                }
            }
            if let likely {
                let figure = likely.formatted(.number.precision(.fractionLength(1)))
                Button("Change to \(figure)", systemImage: Symbol.edit) { Task { await presenter.onSavePressed(likely, for: item) } }
                    .buttonStyle(.platePrimaryWide)
            } else {
                Button("Change", systemImage: Symbol.edit) { presenter.onChangePressed(item) }
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .disabled(presenter.isSaving)
    }

    private func change(_ item: WeighIns.Item) -> some View {
        let weight = Binding(get: { presenter.changing ?? 0 }, set: { presenter.changing = $0 })
        let unit = presenter.weightUnit.abbreviation
        return VStack(alignment: .leading, spacing: Spacing.m) {
            Figure(weight.wrappedValue.formatted(.number.precision(.fractionLength(1))), unit: unit, font: .footFigure)
            Ruler(String(localized: "Weight"), value: weight, scale: presenter.scale) { value in
                "\(value.formatted(.number.precision(.fractionLength(1)))) \(unit)"
            }
            .id(item.id)
            .reachesEdges(past: PlateMetrics.footPadding)
            PlateButtonPair {
                Button("Cancel") { presenter.onCancelChangePressed() }
                    .buttonStyle(.plateQuietWide)
                Button("Save", systemImage: Symbol.selected) { Task { await presenter.onSavePressed(weight.wrappedValue, for: item) } }
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .disabled(presenter.isSaving)
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.scaleWeightView(router: router, delegate: ScaleWeightDelegate())
    }
}

extension CoreBuilder {

    func scaleWeightView(router: AnyRouter, delegate: ScaleWeightDelegate) -> some View {
        ScaleWeightView(
            presenter: ScaleWeightPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {

    /// The color is for the detail screens beside this one, which draw a chart in it.
    func showScaleWeightView(delegate: ScaleWeightDelegate, themeColor: Color? = nil) {
        router.showScreen(.push) { router in
            builder.scaleWeightView(router: router, delegate: delegate)
        }
    }
}
