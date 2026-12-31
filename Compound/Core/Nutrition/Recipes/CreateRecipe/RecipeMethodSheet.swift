//
//  RecipeMethodSheet.swift
//  Compound
//

import SwiftUI

/// How long a recipe takes and how it is made. All of it can be left out.
struct RecipeMethodSheet: View {
    @Bindable var presenter: CreateRecipePresenter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "Times and Method"), detail: String(localized: "All of it can be left out."))
            PlateRows(title: String(localized: "Time")) {
                NumberRow(name: String(localized: "Preparation"), value: $presenter.draft.prepMinutes, unit: "min")
                NumberRow(name: String(localized: "Cooking"), value: $presenter.draft.cookMinutes, unit: "min")
            }
            Text("Method").plateFont(.title).padding(.top, Spacing.s).accessibilityAddTraits(.isHeader)
            ForEach(Array(presenter.draft.steps.enumerated()), id: \.element.id) { index, step in
                self.step(index, id: step.id)
            }
            Button("Add Step", systemImage: Symbol.add, action: presenter.onAddStepPressed)
                .buttonStyle(PlateCanvasStyle())
            PlateRows(note: String(localized: "What the finished dish weighs, if you want to log it by weight.")) {
                NumberRow(name: String(localized: "Cooked Weight"), value: $presenter.draft.cookedWeight, unit: "g")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { dismiss() }
    }

    private func step(_ index: Int, id: UUID) -> some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Text(verbatim: "\(index + 1)").plateFont(.figureSmall).accessibilityHidden(true)
            TextField("Describe this step", text: text(of: id), axis: .vertical).plateFont(.body)
            Menu {
                Button("Move Up", systemImage: "arrow.up") { move(id, by: -1) }.disabled(index == 0)
                Button("Move Down", systemImage: "arrow.down") { move(id, by: 1) }
                    .disabled(index == presenter.draft.steps.count - 1)
                Button("Delete", systemImage: Symbol.delete, role: .destructive) {
                    presenter.draft.steps.removeAll { $0.id == id }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .plateFont(.plateTitle)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    .contentShape(.rect)
            }
            .padding(-Spacing.s)
            .accessibilityLabel("Step \(index + 1) options")
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .movesByDragging(id.uuidString) { dragged in
            guard let from = presenter.draft.steps.firstIndex(where: { $0.id.uuidString == dragged }),
                  let target = presenter.draft.steps.firstIndex(where: { $0.id == id }) else { return }
            presenter.draft.steps.swapAt(from, target)
        }
    }

    /// Read by the step's id: its place can change, or it can go, while its field is still on screen.
    private func text(of id: UUID) -> Binding<String> {
        Binding(
            get: { presenter.draft.steps.first { $0.id == id }?.text ?? "" },
            set: { new in
                guard let index = presenter.draft.steps.firstIndex(where: { $0.id == id }) else { return }
                presenter.draft.steps[index].text = new
            }
        )
    }

    private func move(_ id: UUID, by places: Int) {
        guard let index = presenter.draft.steps.firstIndex(where: { $0.id == id }),
              presenter.draft.steps.indices.contains(index + places) else { return }
        withReducedMotionAnimation(.plate) { presenter.draft.steps.swapAt(index, index + places) }
    }
}

#Preview {
    let interactor = CoreInteractor(container: DevPreview.shared.container())
    RouterView { router in
        RecipeMethodSheet(presenter: CreateRecipePresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: CoreBuilder(interactor: interactor)),
            delegate: CreateRecipeDelegate()
        ))
    }
}
