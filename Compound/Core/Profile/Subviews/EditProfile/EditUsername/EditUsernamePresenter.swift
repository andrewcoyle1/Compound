import SwiftUI

@Observable
@MainActor
class EditUsernamePresenter {

    enum Status: Equatable {
        /// Nothing typed.
        case idle
        /// The handle the user already has.
        case current
        case invalid(String)
        case checking
        case available
        case taken
        /// The availability read failed, so nothing is known either way.
        case failed
    }

    private let interactor: EditUsernameInteractor
    private let router: EditUsernameRouter
    private let debounce: Duration
    private var checkTask: Task<Void, Never>?

    var text: String
    private(set) var status: Status
    private(set) var isSaving = false
    /// Free ones like the taken one.
    private(set) var suggestions: [String] = []

    static let suggestionsShown = 2

    /// The one held now, which goes back to being free after a change.
    var currentUsername: String? { interactor.currentUser?.username }

    var canSave: Bool {
        status == .available && !isSaving
    }

    /// `debounce` is injectable so tests can pass `.zero`.
    init(interactor: EditUsernameInteractor, router: EditUsernameRouter, debounce: Duration = .milliseconds(300)) {
        self.interactor = interactor
        self.router = router
        self.debounce = debounce
        let current = interactor.currentUser?.username
        self.text = current ?? ""
        self.status = current == nil ? .idle : .current
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// Validates at once, then checks availability once typing has paused for `debounce`.
    func onTextChanged() {
        checkTask?.cancel()
        suggestions = []
        let handle = Username.normalised(text)
        // Stored lowercase, so the field shows what will be stored. Setting it re-enters here with
        // the same value, which is harmless.
        if text != handle { text = handle }

        if handle.isEmpty {
            status = .idle
            return
        }
        if handle == interactor.currentUser?.username {
            status = .current
            return
        }
        if let message = Self.problem(with: handle) {
            status = .invalid(message)
            return
        }

        // Offline, the read answers from the cache, which can call a taken handle available.
        guard !interactor.isOffline else {
            status = .failed
            return
        }
        status = .checking
        checkTask = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            // Not silent: nil maps to `.failed`, which the field shows inline.
            let available = await checkAvailability(handle)
            guard !Task.isCancelled else { return }
            switch available {
            case true?: status = .available
            case false?:
                status = .taken
                await suggest(insteadOf: handle)
            case nil: status = .failed
            }
        }
    }

    private static func problem(with handle: String) -> String? {
        Username.validate(handle).message ?? (BlockedWords.contains(in: handle) ? BlockedWords.detail : nil)
    }

    /// Nil when the read failed. A check cancelled by further typing is not logged as a failure.
    private func checkAvailability(_ handle: String) async -> Bool? {
        do {
            return try await interactor.isUsernameAvailable(handle)
        } catch {
            if !Task.isCancelled {
                interactor.trackEvent(event: Event.checkAvailabilityFail(error: error))
            }
            return nil
        }
    }

    private func suggest(insteadOf handle: String) async {
        for other in Username.alternatives(to: handle) where suggestions.count < Self.suggestionsShown {
            let isFree = await checkAvailability(other)
            guard !Task.isCancelled else { return }
            if isFree == true { suggestions.append(other) }
        }
    }

    func onSuggestionPressed(_ handle: String) {
        interactor.playHaptic(option: .selection)
        text = handle
    }

    func onSavePressed() async {
        guard canSave, interactor.ensureOnline(or: router) else { return }
        isSaving = true
        defer { isSaving = false }
        interactor.trackEvent(event: Event.saveStart)
        do {
            try await interactor.claimUsername(text)
            interactor.trackEvent(event: Event.saveSuccess)
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch UsernameError.taken {
            // Someone reserved it between the check and the save.
            status = .taken
            interactor.playHaptic(option: .error)
            interactor.trackEvent(event: Event.saveFail(error: UsernameError.taken))
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(title: String(localized: "Unable to save"), subtitle: String(localized: "Please check your connection and try again."))
        }
    }
}

extension EditUsernamePresenter {

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveStart
        case saveSuccess
        case saveFail(error: Error)
        case checkAvailabilityFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:    return "EditUsernameView_Appear"
            case .onDisappear: return "EditUsernameView_Disappear"
            case .saveStart:   return "EditUsernameView_Save_Start"
            case .saveSuccess: return "EditUsernameView_Save_Success"
            case .saveFail:    return "EditUsernameView_Save_Fail"
            case .checkAvailabilityFail: return "EditUsernameView_CheckAvailability_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveFail(error: let error), .checkAvailabilityFail(error: let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveFail: return .severe
            case .checkAvailabilityFail: return .warning
            default: return .analytic
            }
        }
    }
}
