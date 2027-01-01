//
//  ImportProgramView.swift
//  Compound
//

import SwiftUI

/// A plan from a file or a photo: what was read, the names that need a yes, and nothing saved until then.
struct ImportProgramView: View {

    @State var presenter: ImportProgramPresenter
    @State private var isPickingPhoto = false

    var body: some View {
        PlanPage(title: presenter.fileName ?? title, subtitle: presenter.summary.map(subtitle) ?? "") {
            if let message = presenter.errorMessage {
                ProgressNote(symbol: Symbol.warning, title: message, isWarning: true)
            }
            if presenter.isLoading {
                ProgressView(presenter.isPhoto ? "Reading your photo…" : "Reading file…").frame(maxWidth: .infinity, minHeight: PlateMetrics.height)
            } else if let summary = presenter.summary {
                check
                names
                days
                contents(summary)
            } else {
                start
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }
            }
            if presenter.hasFile {
                ToolbarItem(placement: .topBarTrailing) { again }
            }
        }
        .fileImporter(
            isPresented: $presenter.isFileImporterPresented,
            allowedContentTypes: presenter.contentTypes,
            onCompletion: presenter.onFileImported
        )
        .photosPicker(isPresented: $isPickingPhoto, selection: $presenter.photoItem, matching: .images)
        .onChange(of: presenter.photoItem) { Task { await presenter.onPhotoItemPicked() } }
        .fullScreenCover(isPresented: $presenter.isCameraPresented) {
            ProgressPhotoCameraPicker { image in Task { await presenter.readPhoto(image) } }.ignoresSafeArea()
        }
        .footAction(mainTitle, symbol: mainSymbol, isEnabled: isMainEnabled, action: onMainPressed)
        .interactiveDismissDisabled(presenter.hasFile)
        .reducedMotionAnimation(.plate, value: presenter.unmappedNames)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var title: String { presenter.isPhoto ? String(localized: "A Photo of a Program") : String(localized: "Import Program") }

    /// "3 days, 8 weeks"
    private func subtitle(_ summary: ImportProgramPresenter.Summary) -> String {
        "\(String(localized: "\(summary.days) days")), \(String(localized: "\(summary.weeks) weeks"))"
    }

    // MARK: - The one thing to do

    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    private var mainTitle: String {
        if presenter.hasFile { return presenter.mainTitle }
        guard presenter.isPhoto else { return String(localized: "Choose a file") }
        return hasCamera ? String(localized: "Take a Photo") : String(localized: "Choose a Photo")
    }

    private var mainSymbol: String {
        if presenter.hasFile { return Symbol.selected }
        return presenter.isPhoto ? Symbol.camera : Symbol.importFile
    }

    private var isMainEnabled: Bool { !presenter.isLoading && !presenter.isSaving }

    private func onMainPressed() {
        if presenter.hasFile { return presenter.onMainPressed() }
        guard presenter.isPhoto else { return presenter.onChooseFilePressed() }
        if hasCamera { presenter.isCameraPresented = true } else { isPickingPhoto = true }
    }

    @ViewBuilder
    private var again: some View {
        if presenter.isPhoto {
            Button("Another Photo", systemImage: Symbol.photo) { isPickingPhoto = true }
        } else {
            Button("Another File", systemImage: Symbol.importFile) { presenter.onChooseFilePressed() }
        }
    }

    // MARK: - Before there is anything

    @ViewBuilder
    private var start: some View {
        if presenter.isPhoto {
            Text("Keep it. Nothing gets rewritten.").plateFont(.figureLarge)
            ProgressNote(
                symbol: Symbol.camera,
                title: String(localized: "A notebook or a screenshot"),
                detail: String(localized: "Each exercise with its sets and reps, like Bench Press 3 × 8. It is read on this phone and the photo isn’t kept.")
            )
            if hasCamera {
                Button("Choose a Photo", systemImage: Symbol.photo) { isPickingPhoto = true }.buttonStyle(PlateCanvasStyle())
            }
        } else {
            Text("Bring your program").plateFont(.figureLarge)
            ProgressNote(
                symbol: Symbol.importFile,
                title: String(localized: "Spreadsheet, CSV or JSON"),
                detail: String(localized: "A row for each exercise, with its working sets and reps. You check it before anything is saved.")
            )
        }
    }

    // MARK: - What to check

    private var check: some View {
        ProgressNote(
            symbol: presenter.unmappedNames.isEmpty ? Symbol.selected : Symbol.importFile,
            title: presenter.checkTitle,
            detail: String(localized: "Nothing is saved yet. A saved program waits until you start it.")
        )
    }

    @ViewBuilder
    private var names: some View {
        if !presenter.reviewNames.isEmpty {
            PlateGrid {
                ForEach(presenter.reviewNames, id: \.self) { name in
                    let isAsked = name == presenter.asked
                    Button { presenter.onNamePressed(name) } label: { plate(name, surface: surface(name, isAsked: isAsked)) }
                        .buttonStyle(.platePress)
                        .contextMenu { choices(name) }
                        .accessibilityAddTraits(isAsked ? .isSelected : [])
                }
            }
            if let asked = presenter.asked {
                Menu { choices(asked) } label: { Label("Something Else", systemImage: Symbol.search) }.buttonStyle(PlateCanvasStyle())
            }
        }
    }

    private func surface(_ name: String, isAsked: Bool) -> PlateSurface {
        if presenter.mappings[name] != nil { return .done }
        return isAsked ? .picked : .surface
    }

    private func plate(_ name: String, surface: PlateSurface) -> some View {
        let isMapped = presenter.mappings[name] != nil
        let guess = presenter.guess(for: name)
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: "“\(name)”").plateFont(.detail).lineLimit(2)
            Spacer(minLength: Spacing.s)
            if isMapped {
                Label(presenter.status(of: name), systemImage: Symbol.selected).plateFont(.plateTitle)
                if let note = presenter.musclesNote(of: name) {
                    Text(verbatim: note).plateFont(.note).foregroundStyle(surface.softInk).lineLimit(2)
                }
            } else {
                Text(verbatim: guess.map { "\($0.name)?" } ?? String(localized: "Not found")).plateFont(.plateTitle)
                Text(guess == nil ? "find it, or make it" : "our best guess").plateFont(.note).foregroundStyle(surface.softInk)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .leading)
        .plateSurface(surface)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func choices(_ name: String) -> some View {
        ForEach(presenter.suggestions(for: name)) { exercise in
            Button("Use \"\(exercise.name)\"") { presenter.onSuggestionPressed(name: name, exercise: exercise) }
        }
        if !presenter.suggestions(for: name).isEmpty { Divider() }
        Button("Choose from library", systemImage: Symbol.library) { presenter.onChooseFromLibraryPressed(name: name) }
        Button("Create \"\(name)\"", systemImage: Symbol.add) { presenter.onCreatePressed(name: name) }
    }

    @ViewBuilder
    private var days: some View {
        if !presenter.days.isEmpty {
            Text("Matched").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            PlateGrid(columns: 3) {
                ForEach(presenter.days) { day in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: day.name).plateFont(.detailStrong).lineLimit(2)
                        Spacer(minLength: Spacing.s)
                        Text(day.matched == day.total ? day.total.formatted() : String(localized: "\(day.matched) of \(day.total)")).plateFont(.figureSmall)
                        Text("exercises").plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    .padding(PlateMetrics.gap)
                    .frame(maxWidth: .infinity, minHeight: PlateMetrics.height * 0.75, maxHeight: .infinity, alignment: .leading)
                    .plateSurface()
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// What else the file held, so that something missing is noticed before it is saved.
    private func contents(_ summary: ImportProgramPresenter.Summary) -> some View {
        let lines = [
            String(localized: "\(summary.exercises) exercises"),
            String(localized: "Warm-ups: \(summary.withWarmups) of \(summary.exercises)"),
            String(localized: "Rest: \(summary.withRest) of \(summary.exercises)"),
            summary.techniques.isEmpty ? nil : summary.techniques.formatted(.list(type: .and))
        ].compactMap { $0 }
        return ProgressNote(
            symbol: Symbol.template,
            title: String(localized: "What came with it"),
            detail: lines.joined(separator: "\n")
        )
    }
}

extension CoreBuilder {
    func importProgramView(router: AnyRouter, delegate: ImportProgramDelegate = ImportProgramDelegate()) -> some View {
        ImportProgramView(
            presenter: ImportProgramPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

    /// The exercise library as a one-tap picker, its search already holding the sheet's name.
    func importExercisePickerView(router: AnyRouter, name: String, onSelect: @escaping @MainActor (ExerciseModel) -> Void) -> some View {
        let presenter = ExerciseListBuilderPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        presenter.searchText = name
        return ExerciseListBuilderView(
            presenter: presenter,
            delegate: ExerciseListBuilderDelegate(onExerciseSelectionChanged: { exercise in
                onSelect(exercise)
                router.dismissScreen()
            }),
            title: String(localized: "Choose from library"),
            subtitle: name
        )
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) {
                    router.dismissScreen()
                }
            }
        }
    }
}

extension CoreRouter {
    func showImportProgramView() {
        showImportProgramView(delegate: ImportProgramDelegate())
    }

    func showImportProgramView(delegate: ImportProgramDelegate) {
        router.showScreen(.sheet) { router in
            builder.importProgramView(router: router, delegate: delegate)
        }
    }

    func showImportExercisePickerView(name: String, onSelect: @escaping @MainActor (ExerciseModel) -> Void) {
        router.showScreen(.sheet) { router in
            builder.importExercisePickerView(router: router, name: name, onSelect: onSelect)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    RouterView { router in
        builder.importProgramView(router: router)
    }
}
