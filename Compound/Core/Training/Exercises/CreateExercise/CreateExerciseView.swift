//
//  CreateExerciseView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

/// A new exercise on one page: its name, what you log, what you use and what it trains.
struct CreateExerciseView: View {

    @State var presenter: CreateExercisePresenter

    @FocusState private var isTyping: Bool

    private static let across = 3

    var body: some View {
        PlanPage(title: String(localized: "New Exercise"), subtitle: "") {
            name
            howYouDoIt
            muscles
            more
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onCancelPressed() }
            }
        }
        .footCard(phase: presenter.draft.missing == nil) { foot }
        .reducedMotionAnimation(.plate, value: presenter.draft)
        .reducedMotionAnimation(.plate, value: presenter.showsMore)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Name").plateFont(.noteStrong).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            TextField("Name", text: $presenter.draft.name, prompt: Text("What you call it"), axis: .vertical)
                .plateFont(.title)
                .textInputAutocapitalization(.words)
                .focused($isTyping)
                .accessibilityIdentifier("CreateExercise.name")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface(isRinged: isTyping)
        .onTapGesture { isTyping = true }
    }

    // MARK: - What you log, and what you use

    private var howYouDoIt: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            heading("You log")
            FlowLayout(spacing: Spacing.s) {
                ForEach(ExerciseDraft.Log.allCases, id: \.self) { log in
                    Button(log.name) { presenter.draft.log = log }
                        .buttonStyle(PickStyle(isPicked: presenter.draft.log == log, isOnCanvas: false))
                }
            }
            if presenter.draft.log == .other {
                optionPicker("First", selection: $presenter.draft.firstMetric)
                optionPicker("Second", selection: $presenter.draft.secondMetric)
            }
            heading("You use").padding(.top, Spacing.xs)
            Button("Just your body") { presenter.onBodyweightPressed() }
                .buttonStyle(PickStyle(isPicked: presenter.draft.isBodyweight, isOnCanvas: false))
                .accessibilityIdentifier("CreateExercise.bodyweight")
            ForEach(Array(presenter.draft.ways.enumerated()), id: \.element.id) { index, way in
                equipment(of: way, place: index + 1)
            }
            Button("Another way to do it", systemImage: Symbol.add) { presenter.onAddWayPressed() }
                .buttonStyle(PickStyle(isPicked: false, isOnCanvas: false))
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    @ViewBuilder
    private func equipment(of way: EquipmentVariation, place: Int) -> some View {
        if presenter.draft.ways.count > 1 {
            HStack {
                Text("Way \(place)").plateFont(.detailStrong)
                Spacer()
                Button("Take Out", systemImage: Symbol.close) { presenter.onRemoveWayPressed(way) }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: PlateMetrics.target, minHeight: PlateMetrics.target)
            }
        }
        PlateGrid(columns: Self.across) {
            ForEach(presenter.equipment(of: way), id: \.ref) { item in
                Button { presenter.onPickEquipmentPressed(way) } label: {
                    VStack(spacing: Spacing.xs) {
                        ExerciseArt(imageName: item.imageName, isRimmed: true).frame(height: PlateMetrics.key)
                        Text(verbatim: item.name).plateFont(.noteStrong).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                    }
                    .padding(Spacing.s)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .plateSurface(.canvas, isRinged: true, radius: PlateMetrics.keyRadius)
                }
                .buttonStyle(.platePress)
            }
            Button { presenter.onPickEquipmentPressed(way) } label: {
                VStack(spacing: Spacing.xs) {
                    Image(systemName: Symbol.add).plateFont(.plateTitle)
                    Text("Equipment").plateFont(.noteStrong)
                }
                .foregroundStyle(.inkSecondary)
                .padding(Spacing.s)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.ringSize, maxHeight: .infinity)
                .plateSurface(.missing, radius: PlateMetrics.keyRadius)
            }
            .buttonStyle(.platePress)
            .accessibilityLabel("Pick equipment")
            .accessibilityIdentifier("CreateExercise.equipment.\(place)")
        }
    }

    // MARK: - What it trains

    private var muscles: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                heading("What it trains")
                Text("tap twice if it only helps")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            PlateGrid(columns: Self.across) {
                ForEach(CreateExercisePresenter.muscles, id: \.self) { muscle($0) }
            }
        }
        .padding(.top, Spacing.s)
    }

    /// Black trains it, a ring only helps, and each says so.
    private func muscle(_ muscle: Muscles) -> some View {
        let target = presenter.draft.muscles[muscle]
        return Button { presenter.onMusclePressed(muscle) } label: {
            VStack(spacing: 0) {
                Text(verbatim: muscle.name).plateFont(.detailStrong).lineLimit(1).minimumScaleFactor(0.7)
                switch target {
                case .primary: Text("trains").plateFont(.note)
                case .secondary: Text("helps").plateFont(.note)
                case nil: EmptyView()
                }
            }
            .padding(.horizontal, Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.key, maxHeight: .infinity)
            .plateSurface(target == .primary ? .picked : .surface, isRinged: target == .secondary, radius: PlateMetrics.keyRadius)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(target == nil ? .isButton : [.isButton, .isSelected])
        .accessibilityIdentifier("CreateExercise.muscle.\(muscle.name)")
    }

    // MARK: - More about it

    @ViewBuilder
    private var more: some View {
        Button { presenter.showsMore.toggle() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("More about it").plateFont(.plateTitle)
                    Text("Other names, notes, kind and sides").plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: Symbol.minimize)
                    .rotationEffect(.degrees(presenter.showsMore ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .padding(Spacing.l)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityValue(presenter.showsMore ? Text("Shown") : Text("Hidden"))
        if presenter.showsMore {
            VStack(alignment: .leading, spacing: Spacing.m) {
                TextField("Other names, with commas between", text: Binding(
                    get: { presenter.draft.otherNames },
                    set: { presenter.onOtherNamesChanged($0) }
                ), axis: .vertical)
                Divider()
                TextField("How you do it", text: $presenter.draft.notes, axis: .vertical).lineLimit(2...6)
                Divider()
                optionPicker("Type", selection: $presenter.draft.type)
                optionPicker("Laterality", selection: $presenter.draft.laterality)
                Divider()
                stepper(String(localized: "Range of Motion"), value: $presenter.draft.rangeOfMotion, detail: outOfFive(presenter.draft.rangeOfMotion))
                stepper(String(localized: "Stability"), value: $presenter.draft.stability, detail: outOfFive(presenter.draft.stability))
                Stepper(value: $presenter.draft.bodyShare, in: ExerciseDefinitionRules.contributionRange, step: 5) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your body: \(presenter.draft.bodyShare)%")
                        Text(verbatim: presenter.bodyShareText).plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                }
            }
            .plateFont(.body)
            .padding(Spacing.l)
            .plateSurface()
        }
    }

    private func outOfFive(_ value: Int) -> String {
        value == 0 ? String(localized: "not rated") : String(localized: "\(value) of 5")
    }

    private func stepper(_ title: String, value: Binding<Int>, detail: String) -> some View {
        Stepper(value: value, in: 0...5) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title)
                Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .accessibilityValue(Text(verbatim: detail))
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
    }

    /// A menu of every option, each with its description, plus None for a field left empty.
    private func optionPicker<Item: PickableItem>(_ title: LocalizedStringKey, selection: Binding<Item?>) -> some View {
        LabeledContent {
            Picker(title, selection: selection) {
                Text("None").tag(Item?.none)
                ForEach(Array(Item.allCases), id: \.self) { item in
                    VStack(alignment: .leading) {
                        Text(item.name)
                        if let description = item.description { Text(description) }
                    }
                    .tag(Optional(item))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        } label: {
            Text(title).plateFont(.body)
        }
    }

    private var foot: some View {
        FootFigure(figure: presenter.musclesText, unit: presenter.musclesUnit, detail: presenter.footText) {
            Button("Create") { presenter.onCreatePressed() }
                .buttonStyle(.platePrimary)
                .disabled(!presenter.canCreate)
                .accessibilityIdentifier("CreateExercise.create")
        }
    }
}

extension CoreBuilder {
    func createExerciseView(router: AnyRouter) -> some View {
        CreateExerciseView(
            presenter: CreateExercisePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        )
    }
}

extension CoreRouter {
    func showCreateExerciseView() {
        router.showScreen(.fullScreenCover) { router in
            builder.createExerciseView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createExerciseView(router: router)
    }
}
