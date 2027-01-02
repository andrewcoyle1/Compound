//
//  ChallengeDetailView.swift
//  Compound
//

import SwiftUI

struct ChallengeDetailDelegate {
    let challenge: ChallengeModel
}

/// A race, with a block to each workout and what is left for you; the one bar everyone fills together; or the
/// question whether to join either.
struct ChallengeDetailView: View {

    @State var presenter: ChallengeDetailPresenter
    @State var today: TodaysWorkoutCardPresenter

    var body: some View {
        let stage = presenter.stage
        PlanPage(title: stage == .asked || stage == .filled ? "" : presenter.challenge.title, subtitle: stage == .race ? presenter.daysLeftText : "") {
            switch stage {
            case .asked: ChallengeAskedPage(presenter: presenter)
            case .race: race
            case .together: ChallengeTogetherPage(presenter: presenter)
            case .filled: ChallengeFilledPage(presenter: presenter)
            }
        }
        .toolbar {
            if presenter.isMember {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Leave Challenge", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            presenter.onLeavePressed()
                        }
                    } label: {
                        Image(systemName: Symbol.more)
                    }
                    .accessibilityLabel("More")
                }
            }
        }
        .footActions(foldsBesideTab: true, staysWhole: stage == .asked || (!presenter.isOver && !presenter.isMember)) { foot(stage) }
        .reducedMotionAnimation(.plate, value: stage)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .task { await presenter.loadStandings() }
    }

    @ViewBuilder
    private func foot(_ stage: ChallengeStage) -> some View {
        if stage == .asked, presenter.isOver {
            Button("New Challenge", systemImage: Symbol.challenge) { presenter.onGoAgainPressed() }.buttonStyle(.plateQuietWide)
        } else if stage == .asked {
            AskedFoot(isAnswering: presenter.isAnswering, onJoin: presenter.onJoinPressed, onNotNow: presenter.onNotNowPressed)
        } else if stage == .filled {
            HStack(spacing: Spacing.s) {
                goAgain
                Button("Share", systemImage: Symbol.share) { presenter.onSharePressed() }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
                    .leftOutWhenFolded()
            }
        } else if presenter.isOver {
            goAgain
        } else if presenter.isMember {
            StartTodayButton(today: today)
        }
    }

    private var goAgain: some View {
        Button("Go Again", systemImage: Symbol.logAgain) { presenter.onGoAgainPressed() }.buttonStyle(.platePrimaryWide)
    }

    // MARK: - A race

    @ViewBuilder
    private var race: some View {
        if presenter.isOver { ending }
        ForEach(presenter.standings) { entry in
            Button { presenter.onMemberPressed(entry) } label: { row(entry) }
                .buttonStyle(.platePress)
        }
        if let note = presenter.waitingNote {
            ProgressNote(symbol: Symbol.waiting, title: note.title, detail: note.detail)
        }
        if let note = presenter.myNote {
            ProgressNote(symbol: Symbol.challenge, title: note.title, detail: note.detail)
        }
    }

    private var ending: some View {
        VStack(spacing: Spacing.m) {
            if presenter.isMember, presenter.mySessions > 0 {
                ChallengePlate(count: presenter.mySessions, word: String(localized: "workouts"), isNew: presenter.isNew)
            } else if presenter.allDone {
                Image(systemName: Symbol.personalRecord)
                    .plateFont(.figureHuge)
                    .foregroundStyle(.personalRecord)
                    .accessibilityHidden(true)
            }
            Text(verbatim: presenter.ending).plateFont(.footFigure).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.l)
    }

    private func row(_ entry: ChallengeStandings.Entry) -> some View {
        let isOwn = entry.userId == presenter.currentUserId
        let hue = isOwn ? nil : SharedBar.hue(for: entry.userId)
        let name = isOwn ? String(localized: "You") : entry.name
        return VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                PersonFace(name: entry.name, imageUrl: entry.imageUrl, hue: hue, size: 32)
                Text(verbatim: name).plateFont(.plateTitle).plateLines(1)
                if entry.isComplete {
                    Image(systemName: Symbol.success).foregroundStyle(.doneMark).accessibilityLabel("Finished")
                }
                Spacer(minLength: 0)
                Figure(entry.sessions.formatted(), font: .figure)
            }
            ChallengeBlocks(done: entry.sessions, target: presenter.challenge.targetSessions, color: Color.person(hue))
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(entry.sessions) of \(presenter.challenge.targetSessions) workouts")
    }
}

/// A block for each workout, or one long one when there are too many to count at a glance.
struct ChallengeBlocks: View {
    let done: Int
    let target: Int
    let color: Color

    private static let height: CGFloat = 22
    /// More than this and the blocks are too narrow to count.
    static let mostBlocks = 14

    var body: some View {
        if target <= Self.mostBlocks {
            HStack(spacing: Spacing.xs) {
                ForEach(0..<max(target, 0), id: \.self) { index in
                    if index < done {
                        RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(color)
                    } else {
                        DashedOutline(radius: Radius.s)
                    }
                }
            }
            .frame(height: Self.height)
        } else {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quietFill)
                    Capsule()
                        .fill(color)
                        .frame(width: geometry.size.width * ChallengeStandings.ringProgress(sessions: done, target: target))
                }
            }
            .frame(height: Self.height / 2)
        }
    }
}

extension CoreBuilder {
    func challengeDetailView(router: AnyRouter, delegate: ChallengeDetailDelegate) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return ChallengeDetailView(
            presenter: ChallengeDetailPresenter(interactor: interactor, router: coreRouter, delegate: delegate),
            today: TodaysWorkoutCardPresenter(interactor: interactor, router: coreRouter)
        )
    }
}

extension CoreRouter {
    func showChallengeDetailView(delegate: ChallengeDetailDelegate) {
        router.showScreen(.push) { router in
            builder.challengeDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.challengeDetailView(router: router, delegate: ChallengeDetailDelegate(challenge: .mock))
    }
}
