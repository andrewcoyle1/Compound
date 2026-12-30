//
//  PersonMoreView.swift
//  Compound
//
//  What can be done about a person: hear less, stop them following, report, block. None of it tells them.
//

import SwiftUI

enum PersonMoreChoice: String, Identifiable {
    case mute, unmute, unfollow, remove, report, block, unblock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mute: String(localized: "Mute")
        case .unmute: String(localized: "Unmute")
        case .unfollow: String(localized: "Unfollow")
        case .remove: String(localized: "Remove")
        case .report: String(localized: "Report")
        case .block: String(localized: "Block")
        case .unblock: String(localized: "Unblock")
        }
    }

    var detail: String {
        switch self {
        case .mute: String(localized: "stay friends, hear less")
        case .unmute: String(localized: "back on your bar")
        case .unfollow: String(localized: "you stop seeing them")
        case .remove: String(localized: "they stop following you")
        case .report: String(localized: "to us, not to them")
        case .block: String(localized: "you vanish for each other")
        case .unblock: String(localized: "you can find each other")
        }
    }

    var symbol: String {
        switch self {
        case .mute: Symbol.mute
        case .unmute: Symbol.notifications
        case .unfollow: Symbol.unfollow
        case .remove: Symbol.close
        case .report: Symbol.report
        case .block: Symbol.block
        case .unblock: Symbol.unblock
        }
    }
}

struct PersonMoreDelegate {
    let name: String
    let firstName: String
    let choices: [PersonMoreChoice]
    /// Runs once the sheet has closed, so that what it asks can show.
    let onPicked: (PersonMoreChoice) -> Void
}

struct PersonMoreView: View {
    let delegate: PersonMoreDelegate
    let onPick: (PersonMoreChoice) -> Void
    let onClose: () -> Void

    var body: some View {
        SheetFrame {
            Text(verbatim: delegate.name).plateFont(.footFigure).accessibilityAddTraits(.isHeader)
            PlateGrid {
                ForEach(delegate.choices) { choice in
                    Button { onPick(choice) } label: { tile(choice) }.buttonStyle(.platePress)
                }
            }
            ProgressNote(
                symbol: Symbol.hidden,
                title: String(localized: "\(delegate.firstName) is never told"),
                detail: String(localized: "You can undo Mute and Block in Settings.")
            )
            Button("Close", action: onClose).buttonStyle(.plateQuietWide)
        }
    }

    private func tile(_ choice: PersonMoreChoice) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Image(systemName: choice.symbol).plateFont(.plateTitle).accessibilityHidden(true)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: choice.title).plateFont(.plateTitle)
                Text(verbatim: choice.detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

extension SocialProfilePresenter {

    var isMuted: Bool {
        guard let user, !isOwnProfile else { return false }
        return interactor.privateUserSettings.hasMuted(user.userId)
    }

    /// Muting is for someone followed: nothing of anyone else's comes on its own.
    var moreChoices: [PersonMoreChoice] {
        if isBlocked { return [.unblock, .report] }
        var choices: [PersonMoreChoice] = []
        if isFollowing || isMuted { choices.append(isMuted ? .unmute : .mute) }
        if isFollowing { choices.append(.unfollow) }
        if followsYou { choices.append(.remove) }
        return choices + [.report, .block]
    }

    func onMorePressed() {
        interactor.trackEvent(eventName: "SocialProfileView_More_Pressed", parameters: nil, type: .analytic)
        router.showPersonMoreView(delegate: PersonMoreDelegate(
            name: name, firstName: firstName, choices: moreChoices, onPicked: { [weak self] in self?.onMorePicked($0) }
        ))
    }

    func onMorePicked(_ choice: PersonMoreChoice) {
        switch choice {
        case .mute: setMuted(true)
        case .unmute: setMuted(false)
        case .unfollow: onFollowButtonPressed()
        case .remove: askToRemove()
        case .report: onReportPressed()
        case .block, .unblock: onBlockMenuPressed()
        }
    }

    private func setMuted(_ isMuted: Bool) {
        guard let user else { return }
        let userId = user.userId
        interactor.trackEvent(eventName: "SocialProfileView_Mute", parameters: ["is_muted": isMuted], type: .analytic)
        Task {
            do {
                try await interactor.updatePrivateUserSettings { $0.setMuted(isMuted, userId) }
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(eventName: "SocialProfileView_Mute_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(
                    title: isMuted ? String(localized: "Unable to Mute") : String(localized: "Unable to Unmute"), error: error
                )
            }
        }
    }

    private func askToRemove() {
        router.showAlert(
            title: String(localized: "Remove Follower?"),
            subtitle: String(localized: "\(name) won't be told they were removed."),
            buttons: {
                AnyView(Group {
                    Button("Cancel", role: .cancel) { }
                    Button("Remove", role: .destructive) { Task { await self.removeFollower() } }
                })
            }
        )
    }

    func removeFollower() async {
        guard let user, interactor.ensureOnline(or: router) else { return }
        do {
            try await interactor.removeFollower(userId: user.userId)
            interactor.trackEvent(eventName: "SocialProfileView_RemoveFollower_Success", parameters: nil, type: .analytic)
            interactor.playHaptic(option: .success)
            isRemoved = true
        } catch {
            interactor.trackEvent(eventName: "SocialProfileView_RemoveFollower_Fail", parameters: error.eventParameters, type: .severe)
            router.showSimpleAlert(title: String(localized: "Unable to remove follower"), subtitle: String(localized: "Please try again."))
        }
    }
}

extension CoreRouter {
    func showPersonMoreView(delegate: PersonMoreDelegate) {
        var picked: PersonMoreChoice?
        router.showScreen(
            .sheet,
            onDidDismiss: {
                if let picked { delegate.onPicked(picked) }
            },
            destination: { router in
                PersonMoreView(
                    delegate: delegate,
                    onPick: { choice in
                        picked = choice
                        router.dismissScreen()
                    },
                    onClose: { router.dismissScreen() }
                )
            }
        )
    }
}

#Preview {
    PersonMoreView(
        delegate: PersonMoreDelegate(name: "Jonas Keller", firstName: "Jonas", choices: [.mute, .remove, .report, .block], onPicked: { _ in }),
        onPick: { _ in },
        onClose: { }
    )
}
