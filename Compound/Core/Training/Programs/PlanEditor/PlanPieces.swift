//
//  PlanPieces.swift
//  Compound
//
//  What the plan editor's screens have in common.
//

import SwiftUI

/// The foot of a plan and of a workout: what it adds up to, the changes waiting, and the one thing to do.
struct PlanFoot: View {
    let figure: String
    let unit: String
    var detail: String?
    var method: MethodInfo?
    /// How many changes wait to be saved; none shows no button.
    let changes: Int
    let onChanges: () -> Void
    let title: String
    let symbol: String
    var isEnabled = true
    var identifier = ""
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: Spacing.m) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s))
                : AnyLayout(HStackLayout(spacing: Spacing.m))
            layout {
                HStack(spacing: Spacing.xs) {
                    Figure(figure, unit: unit, font: .footFigure).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    if let method { MethodInfoButton(method, color: .inkSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if changes > 0 {
                    Button("\(changes) changes", action: onChanges)
                        .buttonStyle(.plateQuiet)
                        .accessibilityHint("Shows what changes, to take any of it back")
                } else if let detail {
                    Text(verbatim: detail).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                }
            }
            .leftOutWhenFolded()
            Button(title, systemImage: symbol, action: action)
                .buttonStyle(.platePrimaryWide)
                .disabled(!isEnabled)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// What a save did, and the way back from it.
struct PlanSavedCard: View {
    let changes: Int
    /// "from your next workout on"
    let detail: String
    let isBusy: Bool
    let onUndo: () -> Void

    var body: some View {
        AdaptiveStack(spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.selected).plateFont(.title).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(changes) changes saved").plateFont(.plateTitle)
                    Text(verbatim: detail).plateFont(.detail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Undo", action: onUndo).buttonStyle(PickStyle(isPicked: false)).disabled(isBusy)
        }
        .padding(PlateMetrics.padding)
        .plateSurface(.done)
    }
}

/// The plan's workouts across the top of one of them, the open one black.
struct PlanDayStrip: View {
    let days: [WorkoutTemplateModel]
    let selectedId: String
    /// "12 sets", or "Rest".
    let detail: (WorkoutTemplateModel) -> String
    let onPick: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s) {
                    ForEach(days) { day in
                        let isPicked = day.id == selectedId
                        Button { onPick(day.id) } label: {
                            VStack(spacing: 0) {
                                Text(verbatim: day.name).plateFont(.detailStrong)
                                Text(verbatim: detail(day)).plateFont(.note)
                            }
                            .lineLimit(1)
                            .padding(.horizontal, Spacing.m)
                            .frame(minWidth: 88, minHeight: 58)
                            .plateSurface(isPicked ? .picked : .surface, radius: PlateMetrics.keyRadius)
                        }
                        .buttonStyle(.platePress)
                        .id(day.id)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(isPicked ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(selectedId, anchor: .center) }
            .onChange(of: selectedId) { _, new in
                withReducedMotionAnimation(.plate) { proxy.scrollTo(new, anchor: .center) }
            }
        }
        .padding(.horizontal, -Spacing.l)
    }
}

/// The frame of an editor's screen: the canvas, one column, a small title with a line under it.
struct PlanPage<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: title))
        .navigationSubtitle(Text(verbatim: subtitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    /// Two plates change places when one is dragged onto the other. The buttons that do the same are
    /// `Earlier` and `Later`.
    func movesByDragging(_ id: String, onDrop: @escaping (_ dragged: String) -> Void) -> some View {
        draggable(id).dropDestination(for: String.self) { ids, _ in
            guard let dragged = ids.first, dragged != id else { return false }
            onDrop(dragged)
            return true
        }
    }
}

extension WorkoutTemplateModel {
    /// The drawing that stands for it: its first exercise that has one.
    var artName: String? {
        exercises.lazy.compactMap { Constants.exerciseImageName(for: $0.exercise) }.first
    }
}
