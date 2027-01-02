//
//  ImportProgramPresenter.swift
//  Compound
//
//  Import Program: pick a file, read it off the main actor, map the names the library could not
//  match, then save. Nothing is written until Save: new exercises first, then the mesocycles, then
//  the macrocycle (not started).
//

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// What the screen that opened the importer hears when a program is saved: the macrocycle it
/// became, after the importer has dismissed itself.
struct ImportProgramDelegate {
    /// Opens on taking a photo of a plan rather than picking a file.
    var isPhoto = false
    var onImported: (@MainActor (Macrocycle) -> Void)?
}

@Observable
@MainActor
class ImportProgramPresenter {

    /// What an unmatched name was mapped to on this screen.
    enum Mapping: Equatable {
        case library(ExerciseModel)
        /// A new exercise of the user's, saved with the program.
        case create(ExerciseModel)

        var exercise: ExerciseModel {
            switch self {
            case .library(let exercise), .create(let exercise): return exercise
            }
        }
    }

    /// What the file holds, for the summary section.
    struct Summary: Equatable {
        var blocks = 0
        var weeks = 0
        var days = 0
        var exercises = 0
        /// The set types other than standard, by name.
        var techniques: [String] = []
        var withWarmups = 0
        var withRest = 0
    }

    private let interactor: ImportProgramInteractor
    private let router: ImportProgramRouter

    var isFileImporterPresented = false
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?
    private(set) var fileName: String?
    private(set) var file: ProgramFile?
    /// The names the library did not match, in sheet order. They stay listed once mapped.
    private(set) var reviewNames: [String] = []
    private(set) var mappings: [String: Mapping] = [:]
    /// The nearest library names for each unmatched one, for the review rows to offer.
    private(set) var suggestionsByName: [String: [ExerciseModel]] = [:]
    private(set) var summary: Summary?
    private var matcher = ExerciseNameMatcher(library: [])

    let contentTypes: [UTType] = [UTType(filenameExtension: "xlsx"), .commaSeparatedText, .json].compactMap { $0 }

    private let delegate: ImportProgramDelegate
    private let reader: PhotoReader

    var isCameraPresented = false
    var photoItem: PhotosPickerItem?
    /// The unmatched name being asked about.
    private(set) var askedName: String?

    init(
        interactor: ImportProgramInteractor,
        router: ImportProgramRouter,
        delegate: ImportProgramDelegate = ImportProgramDelegate(),
        reader: PhotoReader = PhotoReader()
    ) {
        self.delegate = delegate
        self.reader = reader
        self.interactor = interactor
        self.router = router
    }

    var hasFile: Bool { file != nil }

    var unmappedNames: [String] {
        reviewNames.filter { mappings[$0] == nil }
    }

    var canSave: Bool {
        hasFile && !isSaving && !isLoading && unmappedNames.isEmpty
    }

    // MARK: - Lifecycle

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onClosePressed() {
        router.dismissEnvironment()
    }

    // MARK: - File

    func onChooseFilePressed() {
        isFileImporterPresented = true
    }

    func onFileImported(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            Task { await importFile(at: url) }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    /// Reads and parses on a background task, then lists what needs mapping.
    func importFile(at url: URL) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let file = try await Task.detached {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return try ProgramFile.read(Data(contentsOf: url), fileExtension: url.pathExtension)
            }.value
            try load(file, fileName: url.deletingPathExtension().lastPathComponent)
            interactor.trackEvent(event: Event.fileLoaded(format: url.pathExtension.lowercased(), unmatched: reviewNames.count))
        } catch {
            self.file = nil
            summary = nil
            reviewNames = []
            errorMessage = Self.message(for: error)
            interactor.trackEvent(event: Event.fileFailed(error: error))
        }
    }

    // MARK: - A photo

    var isPhoto: Bool { delegate.isPhoto }

    func onPhotoItemPicked() async {
        guard let item = photoItem else { return }
        photoItem = nil
        // Silent: a photo that can't be opened has no words in it, and the page says that.
        let data = try? await item.loadTransferable(type: Data.self)
        await readPhoto(data.flatMap(PlatformImage.init(data:)))
    }

    /// Read on this iPhone. What it says goes through the same check as a file.
    func readPhoto(_ image: PlatformImage?) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let text: String?
        if let image { text = await reader.rows(image) } else { text = nil }
        do {
            try load(.sheet(PlanTextParser.parse(text ?? "")), fileName: String(localized: "My Plan"))
            interactor.trackEvent(event: Event.fileLoaded(format: "photo", unmatched: reviewNames.count))
        } catch {
            file = nil
            summary = nil
            reviewNames = []
            errorMessage = String(localized: "No exercises with sets and reps could be read in that photo. Try again closer, in good light.")
            interactor.trackEvent(event: Event.fileFailed(error: error))
        }
    }

    // MARK: - Checking

    /// "2 names need you"
    var checkTitle: String {
        unmappedNames.isEmpty ? String(localized: "Everything has its exercise") : String(localized: "\(unmappedNames.count) names need you")
    }

    /// The name asked about: the one tapped, else the first still open.
    var asked: String? {
        if let askedName, mappings[askedName] == nil { return askedName }
        return unmappedNames.first
    }

    /// A new exercise can still be given its equipment and muscles, or saved without them.
    func onNamePressed(_ name: String) {
        if case .create(let exercise) = mappings[name] { return editNew(exercise, named: name) }
        askedName = name
        interactor.playHaptic(option: .selection)
    }

    /// The nearest in the library, shown as a guess and never taken without a yes.
    func guess(for name: String) -> ExerciseModel? { suggestions(for: name).first }

    var mainTitle: String {
        guard let asked else { return String(localized: "Save Program") }
        return guess(for: asked).map { String(localized: "Yes, \($0.name)") } ?? String(localized: "Find It")
    }

    func onMainPressed() {
        guard let asked else { return onSavePressed() }
        if let guess = guess(for: asked) {
            onSuggestionPressed(name: asked, exercise: guess)
        } else {
            onChooseFromLibraryPressed(name: asked)
        }
    }

    struct Day: Identifiable, Equatable {
        /// Its place, for two days may share a name.
        let id: Int
        let name: String
        let matched: Int
        let total: Int
    }

    /// The first week's days, each with how many of its exercises have been matched.
    var days: [Day] {
        guard case .sheet(let sheet) = file else { return [] }
        let open = Set(unmappedNames)
        return sheet.blocks.flatMap { $0.weeks.first?.days ?? [] }.filter { !$0.isRest }.enumerated().map { place, day in
            Day(id: place, name: day.name, matched: day.rows.filter { !open.contains($0.exerciseName) }.count, total: day.rows.count)
        }
    }

    private func load(_ file: ProgramFile, fileName: String) throws {
        matcher = ExerciseNameMatcher(library: interactor.allExercises)
        mappings = [:]
        askedName = nil
        switch file {
        case .sheet(let sheet):
            reviewNames = ProgramImporter.unmatchedNames(in: sheet, resolve: matcher.match)
            suggestionsByName = Dictionary(uniqueKeysWithValues: reviewNames.map { ($0, matcher.suggestions(for: $0)) })
        case .mesocycles:
            reviewNames = []
        }
        self.file = file
        self.fileName = fileName
        // A trial build with stand-ins for the unmatched names, so a sheet whose weeks disagree
        // is reported now rather than at Save, and the summary reads what Save will create.
        summary = Self.summary(of: try build(stubbingUnmatched: true).mesocycles)
    }

    // MARK: - Mapping

    func status(of name: String) -> String {
        switch mappings[name] {
        case .library(let exercise): return exercise.name
        case .create: return String(localized: "New exercise")
        case nil: return String(localized: "Not matched")
        }
    }

    func suggestions(for name: String) -> [ExerciseModel] {
        suggestionsByName[name] ?? []
    }

    /// The row's subtitle: what it is mapped to, else the suggestions, else that it is unmatched.
    func subtitle(for name: String) -> String {
        if mappings[name] == nil, !suggestions(for: name).isEmpty {
            return String(localized: "Suggested: \(suggestions(for: name).map(\.name).formatted(.list(type: .or)))")
        }
        return status(of: name)
    }

    func onSuggestionPressed(name: String, exercise: ExerciseModel) {
        interactor.trackEvent(event: Event.useSuggestion)
        mappings[name] = .library(exercise)
        interactor.playHaptic(option: .selection)
    }

    func onChooseFromLibraryPressed(name: String) {
        interactor.trackEvent(event: Event.chooseFromLibrary)
        router.showImportExercisePickerView(name: name) { [weak self] exercise in
            self?.mappings[name] = .library(exercise)
            self?.interactor.playHaptic(option: .selection)
        }
    }

    func onCreatePressed(name: String) {
        interactor.trackEvent(event: Event.createExercise)
        mappings[name] = .create(newExercise(named: name))
        interactor.playHaptic(option: .selection)
    }

    private func editNew(_ exercise: ExerciseModel, named name: String) {
        interactor.trackEvent(event: Event.editNewExercise)
        router.showEditExerciseView(delegate: EditExerciseDelegate(exercise: exercise) { [weak self] changed in
            // It may have been matched to another meanwhile.
            guard let self, case .create = mappings[name] else { return }
            mappings[name] = .create(changed)
        })
    }

    /// Under a new exercise: what it still lacks, else what it trains. Nil for any other.
    func detailsNote(of name: String) -> String? {
        guard case .create(let exercise) = mappings[name] else { return nil }
        switch (exercise.gaps.contains(.equipment), exercise.gaps.contains(.muscles)) {
        case (true, true): return String(localized: "tap to add equipment and muscles")
        case (true, false): return String(localized: "tap to add its equipment")
        case (false, true): return String(localized: "tap to say what it trains")
        case (false, false): return exercise.muscleNames
        }
    }

    /// Weight and reps, no equipment or muscles until they are picked; one-sided when the sheet counts its reps per side.
    private func newExercise(named name: String) -> ExerciseModel {
        ExerciseModel(
            authorId: interactor.userId ?? "",
            name: name,
            trackableMetrics: [.weight, .reps],
            type: nil,
            laterality: isPerSide(name) ? .unilateral : .bilateral,
            muscleGroups: [:],
            isBodyweight: false,
            rangeOfMotion: 0,
            stability: 0,
            bodyWeightContribution: 0,
            alternateNames: []
        )
    }

    private func isPerSide(_ name: String) -> Bool {
        guard case .sheet(let sheet) = file else { return false }
        return sheet.blocks.contains { block in
            block.weeks.contains { week in
                week.days.contains { day in day.rows.contains { $0.exerciseName == name && $0.perSide } }
            }
        }
    }

    // MARK: - Save

    func onSavePressed() {
        Task { await save() }
    }

    func save() async {
        guard canSave else { return }
        guard let userId = interactor.userId else {
            router.showSimpleAlert(title: String(localized: "Unable to Import Program"), subtitle: String(localized: "Please try again."))
            return
        }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        interactor.trackEvent(event: Event.saveStart)
        do {
            let result = try build(stubbingUnmatched: false, authorId: userId)
            let created = result.newExercises + reviewNames.compactMap { name -> ExerciseModel? in
                guard case .create(let exercise) = mappings[name] else { return nil }
                return exercise
            }
            for exercise in created {
                try await interactor.saveExerciseModel(exercise: exercise, image: nil)
            }
            for mesocycle in result.mesocycles {
                try await interactor.saveMesocycle(mesocycle: mesocycle)
            }
            try await interactor.saveMacrocycle(result.macrocycle)
            interactor.trackEvent(event: Event.saveSuccess(mesocycles: result.mesocycles.count))
            interactor.playHaptic(option: .success)
            router.dismissEnvironment()
            delegate.onImported?(result.macrocycle)
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            errorMessage = Self.message(for: error)
        }
    }

    private func build(stubbingUnmatched: Bool, authorId: String = "") throws -> ProgramImportResult {
        let style = ProgramImportStyle(
            authorId: authorId,
            icon: PlanLook.icon,
            colour: PlanLook.firstHex
        )
        switch file {
        case .sheet(let sheet):
            let matcher = matcher
            let mappings = mappings
            return try ProgramImporter.build(sheet, style: style) { name in
                mappings[name]?.exercise ?? matcher.match(name) ?? (stubbingUnmatched ? self.newExercise(named: name) : nil)
            }
        case .mesocycles(let mesocycles):
            return try ProgramImporter.build(mesocycles, title: fileName ?? "", style: style, library: interactor.allExercises)
        case nil:
            throw ProgramImportError.unreadableFile
        }
    }

    // MARK: - Summary

    static func summary(of mesocycles: [Mesocycle]) -> Summary {
        let exercises = mesocycles.flatMap(\.workoutTemplates).flatMap(\.exercises)
        let types = Set(exercises.flatMap { $0.setTargets + $0.setTargetsByMicrocycle.flatMap(\.setTargets) }.map(\.setType))
        return Summary(
            blocks: mesocycles.count,
            weeks: mesocycles.map(\.numMicrocycles).reduce(0, +),
            days: mesocycles.flatMap(\.workoutTemplates).filter { !$0.exercises.isEmpty }.count,
            exercises: exercises.count,
            techniques: types.subtracting([.standard]).map(\.name).sorted(),
            withWarmups: exercises.filter { $0.warmupSetCount != nil }.count,
            withRest: exercises.filter { $0.restSeconds != nil }.count
        )
    }

    /// "Row 12: …" where the error has a row.
    static func message(for error: Error) -> String {
        guard let importError = error as? ProgramImportError else { return error.localizedDescription }
        let description = importError.errorDescription ?? ""
        guard let row = importError.row else { return description }
        return String(localized: "Row \(row): \(description)")
    }
}

extension ImportProgramPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case fileLoaded(format: String, unmatched: Int)
        case fileFailed(error: Error)
        case chooseFromLibrary
        case createExercise
        case editNewExercise
        case useSuggestion
        case saveStart
        case saveSuccess(mesocycles: Int)
        case saveFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:             return "ImportProgramView_Appear"
            case .onDisappear:          return "ImportProgramView_Disappear"
            case .fileLoaded:           return "ImportProgramView_File_Loaded"
            case .fileFailed:           return "ImportProgramView_File_Fail"
            case .chooseFromLibrary:    return "ImportProgramView_ChooseFromLibrary"
            case .createExercise:       return "ImportProgramView_CreateExercise"
            case .editNewExercise:      return "ImportProgramView_EditNewExercise"
            case .useSuggestion:        return "ImportProgramView_UseSuggestion"
            case .saveStart:            return "ImportProgramView_Save_Start"
            case .saveSuccess:          return "ImportProgramView_Save_Success"
            case .saveFail:             return "ImportProgramView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .fileLoaded(let format, let unmatched):
                return ["format": format, "unmatched_count": unmatched]
            case .saveSuccess(let mesocycles):
                return ["mesocycle_count": mesocycles]
            case .fileFailed(let error), .saveFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .fileFailed, .saveFail: return .severe
            default: return .analytic
            }
        }
    }
}
