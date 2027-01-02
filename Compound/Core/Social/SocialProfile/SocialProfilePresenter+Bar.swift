//
//  SocialProfilePresenter+Bar.swift
//  Compound
//
//  The reader's plates, anyone's thirteen weeks, and the one thing there is to do.
//

import SwiftUI

/// The words a profile dates things with.
enum ProfileWords {
    /// "December 8", with its year once the same day could be meant twice.
    static func date(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        date.formatted(isLongAgo(date, now: now, calendar: calendar) ? .dateTime.year().month(.wide).day() : .dateTime.month(.wide).day())
    }

    /// "March", or "March 2025"
    static func month(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        date.formatted(isLongAgo(date, now: now, calendar: calendar) ? .dateTime.year().month(.wide) : .dateTime.month(.wide))
    }

    private static func isLongAgo(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        calendar.date(byAdding: .month, value: -11, to: now).map { date < $0 } ?? false
    }
}

extension SocialProfilePresenter {

    // MARK: - Plates

    /// Only the reader sees them: a friend is never told how many plates someone has.
    var plates: [ProfilePlate] {
        showsOwnThings ? ProfilePlate.bar(sessions: sessions, streak: interactor.weeklyStreak.weeks) : []
    }

    /// The plate of a workout finished today.
    var plateEarnedToday: ProfilePlate? {
        plates.last { plate in plate.day.map(Calendar.current.isDateInToday) ?? false }
    }

    /// The one thing worth the screen's orange button.
    enum MainAction: Equatable {
        case startFirstWorkout, sharePlate(ProfilePlate), keepWithAccount
    }

    var mainAction: MainAction? {
        guard showsOwnThings else { return nil }
        if sessions.isEmpty { return .startFirstWorkout }
        if let plate = plateEarnedToday { return .sharePlate(plate) }
        return isGuest ? .keepWithAccount : nil
    }

    func onSharePlatePressed(_ plate: ProfilePlate) {
        guard let image = PlateShareCardView.render(plate) else {
            interactor.trackEvent(eventName: "SocialProfileView_PlateImage_Fail", parameters: nil, type: .severe)
            router.showSimpleAlert(title: String(localized: "Unable to create the image"), subtitle: String(localized: "Please try again."))
            return
        }
        interactor.trackEvent(eventName: "SocialProfileView_SharePlate_Pressed", parameters: nil, type: .analytic)
        router.showShareSheet(items: [image])
    }

    // MARK: - Who it is

    /// The reader gave no name, so there is none to show a friend either.
    var isNameless: Bool { showsOwnThings && user?.fullNameCalculated == nil && user?.commonNameCalculated == nil }

    /// Under the name: how many workouts on the reader's own page, and their handle on a friend's.
    var underName: String {
        guard showsOwnThings else { return subtitle }
        guard let first = sessions.last else { return String(localized: "New here") }
        return String(localized: "\(sessions.count) workouts since \(ProfileWords.month(first.dateCreated))")
    }

    /// Nothing is kept anywhere else for someone with no account.
    var isGuest: Bool { showsOwnThings && interactor.auth?.isAnonymous == true }

    func onKeepWithAccountPressed() {
        interactor.trackEvent(eventName: "SocialProfileView_Account_Pressed", parameters: nil, type: .analytic)
        router.showAuthView()
    }

    // MARK: - A break

    /// The day someone away is back.
    var awayUntil: Date? {
        guard let user, !isLocked, !isBlocked else { return nil }
        return isOwnProfile ? interactor.breakUntil : interactor.friendAwayUntil(user.userId)
    }

    var breakDetail: String {
        guard let awayUntil else { return "" }
        let back = String(localized: "Back on \(ProfileWords.date(awayUntil))")
        guard showsOwnThings, let streak else { return back }
        return back + ". " + String(localized: "Your \(streak) weeks are safe.")
    }

    func onBreakPressed() {
        router.showTakeBreakView()
    }

    // MARK: - Weeks

    /// The weeks met in a row, from two on. A friend's is as fresh as their last workout, so it says nothing once
    /// that is over a week old or they are on a break.
    var streak: Int? {
        if showsOwnThings { return interactor.weeklyStreak.weeks > 1 ? interactor.weeklyStreak.weeks : nil }
        guard let latestStreak, awayUntil == nil, let last = sessions.first else { return nil }
        let week = Calendar.current.weekRange(of: .now).lowerBound
        let before = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
        return last.dateCreated >= before ? latestStreak : nil
    }

    var weeks: [TrainingWeek] {
        // When a friend's break began isn't shared, so only this week is known to be one.
        let breaks = isOwnProfile ? interactor.trainingBreaks : awayUntil.map { [TrainingBreak(from: Calendar.current.startOfDay(for: .now), until: $0)] } ?? []
        return TrainingWeek.all(of: sessions, breaks: breaks)
    }

    /// For the reader's own page, since their first workout where that is fewer. Of a friend only these weeks are loaded.
    var weeksCounted: Int {
        guard isOwnProfile, let first = sessions.last else { return TrainingWeek.shown }
        let calendar = Calendar.current
        let weeks = calendar.dateComponents(
            [.weekOfYear], from: calendar.weekRange(of: first.dateCreated).lowerBound, to: calendar.weekRange(of: .now).lowerBound
        ).weekOfYear ?? 0
        return min(TrainingWeek.shown, weeks + 1)
    }

    /// The one tapped, else this one. For someone away it is the last they trained in.
    func picked(in weeks: [TrainingWeek]) -> TrainingWeek? {
        if let tapped = weeks.first(where: { $0.id == pickedWeekId }) { return tapped }
        guard awayUntil != nil, let last = weeks.last(where: { !$0.sessions.isEmpty }) else { return weeks.last }
        return last
    }

    func onWeekPicked(_ week: TrainingWeek) {
        pickedWeekId = week.id
    }

    /// One workout opens itself, and several open the week they were in.
    func onWeekOpened(_ week: TrainingWeek) {
        interactor.trackEvent(eventName: "SocialProfileView_Week_Pressed", parameters: nil, type: .analytic)
        if week.sessions.count == 1, !isAsFriend {
            onSessionPressed(week.sessions[0])
        } else if !week.sessions.isEmpty {
            router.showProfileWeekView(delegate: ProfileWeekDelegate(week: week, isOwn: showsOwnThings, canOpen: !isAsFriend))
        }
    }

    func onSessionPressed(_ session: WorkoutSessionModel) {
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }

    // MARK: - A friend's last workout

    /// Nil on the reader's own page, where the plates are.
    var lastWorkout: WorkoutSessionModel? { showsOwnThings ? nil : sessions.first }

    func imageName(of session: WorkoutSessionModel) -> String? {
        session.exercises.lazy.compactMap { $0.imageName(in: self.interactor.allExercises) }.first
    }

    /// Cheering is for a friend's workout of the last week.
    var cheer: WorkoutSessionRowPresenter? {
        guard !isOwnProfile, isFollowing, !isBlocked, let cheerRow,
              cheerRow.session.dateCreated > .now.addingTimeInterval(-7 * 86_400) else { return nil }
        return cheerRow
    }

    // MARK: - Friends

    var friendFaces: [FaceStack.Face] {
        interactor.followingUsers.map { friend in
            FaceStack.Face(
                id: friend.userId, name: friend.commonNameCalculated ?? friend.username ?? "",
                imageUrl: friend.profileImageNameCalculated, hue: SharedBar.hue(for: friend.userId)
            )
        }
    }

    func onInvitePressed() {
        interactor.trackEvent(eventName: "SocialProfileView_Invite_Pressed", parameters: nil, type: .analytic)
        router.showInviteFriendView()
    }

    func onWhatFriendsSeePressed() {
        guard let user else { return }
        interactor.trackEvent(eventName: "SocialProfileView_WhatFriendsSee_Pressed", parameters: nil, type: .analytic)
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: user, isAsFriend: true))
    }

    // MARK: - The first workout

    func onStartFirstWorkoutPressed() {
        interactor.trackEvent(eventName: "SocialProfileView_StartWorkout_Pressed", parameters: nil, type: .analytic)
        guard interactor.activeSession != nil else {
            Task { await startWorkout() }
            return
        }
        router.showActiveWorkoutAlert(
            onResume: { [weak self] in
                Task { @MainActor in self?.router.showWorkoutTrackerView() }
            },
            onReplace: { [weak self] in
                Task { @MainActor in
                    try? self?.interactor.deleteActiveSession()
                    await self?.startWorkout()
                }
            }
        )
    }

    func startWorkout() async {
        do {
            try await interactor.startBlankWorkout()
            router.showWorkoutTrackerView()
        } catch {
            interactor.trackEvent(eventName: "SocialProfileView_StartWorkout_Fail", parameters: error.eventParameters, type: .severe)
            router.showSimpleAlert(title: String(localized: "Could Not Start Workout"), subtitle: String(localized: "Please try again."))
        }
    }
}
