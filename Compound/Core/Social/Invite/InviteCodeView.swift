//
//  InviteCodeView.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class InviteCodePresenter {
    private let interactor: InviteAcceptInteractor
    private let router: InviteAcceptRouter

    var code = "" {
        didSet {
            // A link says it too: `compound://join/LIFT7Q2M`.
            let typed = code.split(separator: "/").last.map(String.init) ?? code
            let kept = String(typed.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(InviteCode.length))
            if kept != code { code = kept }
            if kept != oldValue { problem = nil }
        }
    }
    private(set) var problem: Problem?
    private(set) var isJoining = false

    struct Problem: Equatable {
        let title: String
        let detail: String
    }

    init(interactor: InviteAcceptInteractor, router: InviteAcceptRouter) {
        self.interactor = interactor
        self.router = router
    }

    var canJoin: Bool { code.count == InviteCode.length && !isJoining }

    func onAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "InviteCodeView_Appear"))
    }

    /// A code that isn't anyone's is said here, beside the letters; the rest is `InviteAcceptFlow`'s.
    func onJoinPressed() async {
        guard canJoin, interactor.ensureOnline(or: router) else { return }
        isJoining = true
        defer { isJoining = false }
        interactor.trackEvent(eventName: "Invite_Accept_Start", parameters: nil, type: .analytic)
        do {
            let (inviter, acceptance) = try await interactor.acceptInvite(code: code)
            interactor.trackEvent(eventName: "Invite_Accept_Success", parameters: nil, type: .analytic)
            router.showSocialProfileView(delegate: SocialProfileDelegate(user: inviter))
            let name = inviter.firstNameCalculated ?? String(localized: "your friend")
            interactor.showAppToast(AppToast(style: .success, message: acceptance.message(inviterName: name)))
        } catch {
            interactor.trackEvent(eventName: "Invite_Accept_Fail", parameters: nil, type: .warning)
            interactor.playHaptic(option: .error)
            problem = Self.problem(for: error)
        }
    }

    static func problem(for error: Error) -> Problem {
        switch error as? InviteError {
        case .invalidCode, .notFound:
            Problem(
                title: String(localized: "No one has this code"),
                detail: String(localized: "Check each letter with your friend. N and M look alike, and a code never has a 0, a 1, or the letters I, L and O.")
            )
        case .some(let known):
            Problem(title: String(localized: "This code didn’t work"), detail: known.localizedDescription)
        case nil:
            Problem(title: String(localized: "This code didn’t work"), detail: String(localized: "Please try again."))
        }
    }
}

/// A friend's eight letters, a box to each, for a link opened on another phone.
struct InviteCodeView: View {
    @State var presenter: InviteCodePresenter
    @FocusState private var isTyping: Bool

    private static let boxHeight: CGFloat = 60

    var body: some View {
        PlanPage(title: String(localized: "Enter a Code"), subtitle: String(localized: "eight letters and numbers")) {
            boxes
            if let problem = presenter.problem {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(verbatim: problem.title).plateFont(.title).accessibilityAddTraits(.isHeader)
                    Text(verbatim: problem.detail).plateFont(.body).foregroundStyle(.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.problem)
        .footActions(foldsBesideTab: true) {
            Button(
                presenter.problem == nil ? String(localized: "Join") : String(localized: "Try Again"),
                systemImage: presenter.problem == nil ? Symbol.addFriend : Symbol.logAgain
            ) { Task { await presenter.onJoinPressed() } }
                .buttonStyle(.platePrimaryWide)
                .disabled(!presenter.canJoin)
        }
        .onAppear {
            presenter.onAppear()
            isTyping = true
        }
    }

    /// One real field behind the boxes, so that paste, dictation and VoiceOver work as they always do.
    private var boxes: some View {
        let letters = Array(presenter.code)
        return ZStack {
            TextField("Code", text: $presenter.code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.join)
                .focused($isTyping)
                .onSubmit { Task { await presenter.onJoinPressed() } }
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(height: Self.boxHeight)
            HStack(spacing: Spacing.xs) {
                ForEach(0..<InviteCode.length, id: \.self) { index in
                    Text(verbatim: index < letters.count ? String(letters[index]) : " ")
                        .plateFont(.figure)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.boxHeight)
                        .plateSurface(isRinged: isTyping && index == letters.count, radius: Radius.l)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .contentShape(.rect)
        .onTapGesture { isTyping = true }
    }
}

extension CoreBuilder {
    func inviteCodeView(router: AnyRouter) -> some View {
        InviteCodeView(presenter: InviteCodePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showInviteCodeView() {
        router.showScreen(.push) { router in builder.inviteCodeView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { builder.inviteCodeView(router: $0) }
}
