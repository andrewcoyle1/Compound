//
//  PlanNameView.swift
//  Compound
//

import SwiftUI

/// A plan's name and color. It has a name already, from what is in it, so nothing has to be typed.
struct PlanNameView: View {
    @State var presenter: PlanNamePresenter

    @FocusState private var isTyping: Bool

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: String(localized: "Your Plan"), subtitle: String(localized: "it has a name already")) {
            card
            colours
            VStack(spacing: Spacing.s) {
                ForEach(presenter.suggestions) { suggestion in row(suggestion) }
                own
                if presenter.canPutBack {
                    Button("Put Back “\(presenter.openedName)”", systemImage: Symbol.undo) { presenter.onPutBackPressed() }
                        .buttonStyle(PlateCanvasStyle())
                }
            }
            if let finished = presenter.finishedText {
                ProgressNote(symbol: Symbol.edit, title: String(localized: "It changes everywhere"), detail: finished)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .footAction(
            presenter.isStarting ? String(localized: "Start This Plan") : String(localized: "Use This Name"),
            symbol: presenter.isStarting ? Symbol.start : Symbol.selected,
            isEnabled: presenter.canGoOn
        ) { Task { await presenter.onMainPressed() } }
        .onAppear { presenter.onViewAppear() }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            LoadedBar(plates: LoadedBar.Plate.plates(of: editor.plan), colour: Color(hex: editor.plan.colour))
                .padding(.horizontal, -Spacing.l)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: editor.displayName).plateFont(.figureLarge).lineLimit(2).minimumScaleFactor(0.6)
                Text(verbatim: presenter.detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    private var colours: some View {
        FlowLayout(spacing: Spacing.s) {
            ForEach(presenter.colours, id: \.self) { colour in
                let isPicked = presenter.isPicked(colour)
                Button { presenter.onColourPicked(colour) } label: {
                    Circle()
                        .fill(colour)
                        .padding(Spacing.xs)
                        .overlay { if isPicked { Circle().strokeBorder(.tint, lineWidth: PlateMetrics.ring) } }
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(PlanLook.name(of: colour))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
    }

    private func row(_ suggestion: PlanNames.Suggestion) -> some View {
        let surface: PlateSurface = presenter.isPicked(suggestion) ? .picked : .surface
        return Button {
            isTyping = false
            presenter.onSuggestionPicked(suggestion)
        } label: {
            AdaptiveStack(spacing: Spacing.s) {
                Text(verbatim: suggestion.name).plateFont(.plateTitle).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: suggestion.why).plateFont(.note).foregroundStyle(surface.softInk)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.action, alignment: .leading)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(presenter.isPicked(suggestion) ? .isSelected : [])
    }

    private var own: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: Symbol.keypad).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            TextField("Name", text: $presenter.name, prompt: Text("Type your own"))
                .plateFont(.plateTitle)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($isTyping)
                .accessibilityIdentifier("PlanName.name")
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.action)
        .plateSurface(isRinged: isTyping || presenter.isOwn)
        .contentShape(.rect)
        .onTapGesture { isTyping = true }
    }
}

extension CoreBuilder {
    func planNameView(router: AnyRouter, delegate: PlanNameDelegate) -> some View {
        PlanNameView(presenter: PlanNamePresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanNameView(delegate: PlanNameDelegate) {
        router.showScreen(.push) { router in
            builder.planNameView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.planNameView(router: router, delegate: PlanNameDelegate(
            editor: PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
        ))
    }
}
