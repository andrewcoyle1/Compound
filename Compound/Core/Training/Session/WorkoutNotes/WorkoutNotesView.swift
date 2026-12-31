//
//  WorkoutNotesView.swift
//  Compound
//
//  Created by Andrew Coyle on 05/12/2025.
//

import SwiftUI

/// One note the sheet edits. An exercise's sheet has up to three, one under the other.
struct NoteTab: Identifiable {
    enum Kind: Hashable {
        /// The only note, as on the finish screen: no name.
        case single
        /// This exercise in this workout, saved to its history.
        case session
        /// The exercise's own note, shown every time it is done.
        case exercise
        /// One slot of one mesocycle day plan, shown every week of that day.
        case mesocycle
    }

    let kind: Kind
    var title: String = ""
    var text: Binding<String>
    /// Shown above the notes: the one left on this exercise last time.
    var hint: String?
    /// Beside the name: where the note is kept.
    var footer: String?

    var id: Kind { kind }
}

struct WorkoutNotesDelegate {
    var tabs: [NoteTab]
    /// The note the sheet opens in.
    var selectedTab: NoteTab.Kind = .single
    let onSave: () -> Void
    var title = String(localized: "Workout Notes")
    var saveTitle = String(localized: "Save")
    /// Runs once the sheet is fully gone, whichever button closed it. The finish screen uses it
    /// to end the workout only after its own sheet is out of the way.
    var onDidDismiss: (() -> Void)?

    /// A sheet with one note.
    init(
        notes: Binding<String>,
        onSave: @escaping () -> Void,
        title: String = String(localized: "Workout Notes"),
        hint: String? = nil,
        saveTitle: String = String(localized: "Save"),
        onDidDismiss: (() -> Void)? = nil
    ) {
        self.tabs = [NoteTab(kind: .single, text: notes, hint: hint)]
        self.onSave = onSave
        self.title = title
        self.saveTitle = saveTitle
        self.onDidDismiss = onDidDismiss
    }

    init(tabs: [NoteTab], selectedTab: NoteTab.Kind, onSave: @escaping () -> Void, title: String) {
        self.tabs = tabs
        self.selectedTab = selectedTab
        self.onSave = onSave
        self.title = title
    }

    /// The first tab's note and hint: the only ones on a sheet without tabs.
    var notes: Binding<String> { tabs[0].text }
    var hint: String? { tabs[0].hint }
}

/// Each note is a card, and the one being written has a ring. What was noted last time is on top.
struct WorkoutNotesView: View {

    @State var presenter: WorkoutNotesPresenter

    var delegate: WorkoutNotesDelegate

    @FocusState private var focused: NoteTab.Kind?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                ForEach(delegate.tabs.compactMap(\.hint), id: \.self) { lastTime($0) }
                ForEach(delegate.tabs) { card($0) }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .reducedMotionAnimation(.plate, value: focused)
        .footAction(delegate.saveTitle, symbol: Symbol.selected) {
            delegate.onSave()
            presenter.onDismissPressed()
        }
        .onAppear {
            presenter.onViewAppear()
            focused = presenter.selectedTab
        }
        .onDisappear { presenter.onViewDisappear() }
        .navigationTitle(delegate.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
        }
    }

    private func lastTime(_ note: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label("Last Time", systemImage: Symbol.history).plateFont(.noteStrong)
            Text(verbatim: note).plateFont(.plateTitle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.l)
        .plateSurface(.done)
        .accessibilityElement(children: .combine)
    }

    private func card(_ tab: NoteTab) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if !tab.title.isEmpty {
                AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                    Text(verbatim: tab.title).plateFont(.noteStrong)
                    if let footer = tab.footer {
                        Text(verbatim: footer).plateFont(.note).foregroundStyle(.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            TextField("Write a note", text: tab.text, axis: .vertical)
                .plateFont(.body)
                .lineLimit(3...)
                .focused($focused, equals: tab.kind)
                .accessibilityLabel(Text(verbatim: tab.title.isEmpty ? delegate.title : tab.title))
        }
        .padding(Spacing.l)
        .plateSurface(isRinged: focused == tab.kind)
        .contentShape(.rect)
        .onTapGesture { focused = tab.kind }
    }
}

extension CoreBuilder {
    func workoutNotesView(router: AnyRouter, delegate: WorkoutNotesDelegate) -> some View {
        WorkoutNotesView(
            presenter: WorkoutNotesPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                selectedTab: delegate.selectedTab
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showWorkoutNotesView(delegate: WorkoutNotesDelegate) {
        router.showScreen(.sheet, onDidDismiss: delegate.onDidDismiss) { router in
            builder.workoutNotesView(router: router, delegate: delegate)
        }
    }
}

extension WorkoutNotesDelegate {
    /// For previews and screenshots: all three notes of one exercise.
    static var sample: WorkoutNotesDelegate {
        WorkoutNotesDelegate(
            tabs: [
                NoteTab(
                    kind: .session, title: String(localized: "Just today"),
                    text: .constant(""), hint: "Left shoulder tight, stopped at 8."
                ),
                NoteTab(kind: .exercise, title: String(localized: "Every time"), text: .constant("Feet flat. Pause on the chest.")),
                NoteTab(kind: .mesocycle, title: String(localized: "Every round"), text: .constant("Last set to failure."))
            ],
            selectedTab: .session,
            onSave: { },
            title: "Bench Press"
        )
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.workoutNotesView(router: router, delegate: .sample)
    }
}
