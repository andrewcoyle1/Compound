//
//  WeekStoryView.swift
//  Compound
//

import SwiftUI

struct WeekStoryDelegate {
    enum Week {
        /// The seven finished days, with the weekly check-in's questions. `weekStart` is the week it records.
        case checkIn(weekStart: Date)
        /// The week `date` is in, to look back on.
        case past(date: Date)
    }

    let week: Week
}

struct WeekStoryView: View {

    @State var presenter: WeekStoryPresenter
    let delegate: WeekStoryDelegate

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// A finger held down stops the story from turning.
    @State private var isHeld = false

    /// How long a chapter stays before it turns by itself.
    private static let seconds = 8

    var body: some View {
        VStack(spacing: 0) {
            if presenter.chapters.count > 1 { ribbon }
            if let story = presenter.story {
                page(story)
                    .entersStage(from: presenter.isMovingOn ? StageMetrics.travel : -StageMetrics.travel)
                    .id(pageId)
            }
        }
        .frame(maxWidth: StageMetrics.maxWidth)
        .frame(maxWidth: .infinity)
        .background(Color.surface)
        .navigationTitle("Your Week")
        .navigationSubtitle(presenter.story?.review.dateRangeText ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear() }
        .task(id: presenter.chapter) { await turn() }
    }

    /// A question answered in place brings in a new page, as a new chapter does.
    private var pageId: String {
        "\(presenter.chapter.rawValue)-\(presenter.asksForWeighIn)-\(presenter.breakStage)"
    }

    private func turn() async {
        // Reading takes as long as it takes with VoiceOver, and Reduce Motion asks for nothing to move unasked.
        guard !reduceMotion, !voiceOver, presenter.turnsByItself else { return }
        let chapter = presenter.chapter
        var left = Self.seconds
        while left > 0 {
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            if !isHeld { left -= 1 }
        }
        presenter.onTimePassed(on: chapter)
    }

    private var ribbon: some View {
        Ribbon(
            stops: presenter.chapters.enumerated().map { index, chapter in
                RibbonStop(
                    id: chapter.id,
                    symbol: chapter.symbol,
                    caption: chapter.title,
                    spoken: chapter.title,
                    isDone: index <= presenter.chapterIndex && chapter != .target
                )
            },
            behind: presenter.chapterIndex,
            showsNow: false,
            selection: Binding(
                get: { presenter.chapter.id },
                set: { id in WeekStory.Chapter(rawValue: id).map { presenter.onChapterPicked($0) } }
            )
        )
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.m)
    }

    // MARK: - A page

    private func page(_ story: WeekStory) -> some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) { content(story) }
                    .padding(.horizontal, StageMetrics.padding)
                    .padding(.vertical, Spacing.xl)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
                    .contentShape(.rect)
                    // The left third goes back and the rest goes on, as in any story. A question stays put.
                    .onTapGesture { place in
                        if place.x < geometry.size.width / 3 {
                            presenter.onBackPressed()
                        } else if presenter.turnsByItself {
                            presenter.onNextPressed()
                        }
                    }
                    .onLongPressGesture(minimumDuration: .infinity) { } onPressingChanged: { isHeld = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actions
                .padding(.horizontal, StageMetrics.padding)
                .padding(.vertical, Spacing.m)
                .frame(maxWidth: .infinity)
                .background(Color.surface)
                .disabled(presenter.isSaving)
        }
    }

    @ViewBuilder
    private func content(_ story: WeekStory) -> some View {
        switch presenter.chapter {
        case .trained: WeekStoryTrained(story: story, distanceUnit: presenter.distanceUnit)
        case .eaten: WeekStoryEaten(presenter: presenter, story: story)
        case .weight: WeekStoryWeight(presenter: presenter, story: story)
        case .together: WeekStoryTogether(story: story)
        case .target: WeekStoryTargetPage(presenter: presenter, story: story)
        }
    }

    // MARK: - Its buttons

    @ViewBuilder
    private var actions: some View {
        if presenter.chapter == .weight, presenter.asksForWeighIn {
            HStack(spacing: Spacing.s) {
                Button("Log Weight", systemImage: Symbol.selected) { presenter.onLogWeightPressed() }
                    .buttonStyle(.platePrimaryStage)
                Button("Not Now") { presenter.onSkipWeighInPressed() }
                    .buttonStyle(.plateQuietStage)
            }
        } else if presenter.chapter == .target {
            targetActions
        } else if presenter.isOnLastChapter {
            Button("Done", systemImage: Symbol.selected) { presenter.onFinishPressed() }
                .buttonStyle(.platePrimaryStage)
        } else if presenter.isCheckIn, presenter.chapterIndex == presenter.chapters.count - 2 {
            Button("Set This Week") { presenter.onNextPressed() }
                .buttonStyle(.platePrimaryStage)
        } else {
            Button("Next") { presenter.onNextPressed() }
                .buttonStyle(.platePrimaryStage)
        }
    }

    @ViewBuilder
    private var targetActions: some View {
        switch presenter.breakStage {
        case .asking:
            HStack(spacing: Spacing.s) {
                Button("Start a Break") { presenter.onStartBreakPressed() }
                    .buttonStyle(.platePrimaryStage)
                Button("Not Now") { presenter.onNotNowPressed() }
                    .buttonStyle(.plateQuietStage)
            }
        case .started:
            HStack(spacing: Spacing.s) {
                Button("Done", systemImage: Symbol.selected) { presenter.onFinishPressed() }
                    .buttonStyle(.platePrimaryStage)
                Button("End My Break") { presenter.onEndBreakPressed() }
                    .buttonStyle(.plateQuietStage)
            }
        case .none:
            VStack(spacing: Spacing.xs) {
                if presenter.offersBreak {
                    Button("Take a Break from Logging") { presenter.onTakeBreakPressed() }
                        .plateFont(.detailStrong)
                        .foregroundStyle(.inkPrimary)
                        .frame(minHeight: PlateMetrics.target)
                }
                setTarget
            }
        }
    }

    @ViewBuilder
    private var setTarget: some View {
        let current = WeekStoryTarget.whole(presenter.currentTarget?.calories ?? 0)
        switch presenter.target {
        case .change(let proposal):
            HStack(spacing: Spacing.s) {
                Button("Use \(WeekStoryTarget.whole(proposal.proposedTargetKcal))", systemImage: Symbol.selected) {
                    presenter.onAcceptTargetPressed()
                }
                .buttonStyle(.platePrimaryStage)
                Button("Keep \(WeekStoryTarget.whole(proposal.currentTargetKcal))") { presenter.onFinishPressed() }
                    .buttonStyle(.plateQuietStage)
            }
        case .overTarget:
            Button("Keep \(current)", systemImage: Symbol.selected) { presenter.onFinishPressed() }
                .buttonStyle(.platePrimaryStage)
        case .learning, .same:
            Button("Done", systemImage: Symbol.selected) { presenter.onFinishPressed() }
                .buttonStyle(.platePrimaryStage)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { presenter.onDismissPressed() }
        }
        AskCoachToolbarItem { presenter.onAskCoachPressed() }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Share", systemImage: Symbol.share) { presenter.onSharePressed() }
        }
    }
}

extension CoreBuilder {
    func weekStoryView(router: AnyRouter, delegate: WeekStoryDelegate) -> some View {
        WeekStoryView(
            presenter: WeekStoryPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showWeekStoryView(delegate: WeekStoryDelegate) {
        router.showScreen(.fullScreenCover) { router in
            builder.weekStoryView(router: router, delegate: delegate)
        }
    }
}

#Preview("Check-in") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { router in
        builder.weekStoryView(router: router, delegate: WeekStoryDelegate(week: .checkIn(weekStart: .now)))
    }
}

#Preview("A past week") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { router in
        builder.weekStoryView(router: router, delegate: WeekStoryDelegate(week: .past(date: .now.addingTimeInterval(-7 * 86_400))))
    }
}
