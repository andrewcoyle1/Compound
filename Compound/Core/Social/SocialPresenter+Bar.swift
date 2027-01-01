//
//  SocialPresenter+Bar.swift
//  Compound
//
//  The shared bar and what is on the card under it. The foot's one button follows from the card: cheer a
//  workout, nudge someone quiet, or start your own.
//

import SwiftUI

/// What Social shows, worked out once for each drawing.
struct SocialPage {
    let bar: SharedBar
    /// Friends in the strip's order, then the reader.
    let members: [CircleMember]
    let stage: SocialStage

    /// The face with the ring round it, and the plates that stand taller.
    var pickedId: String? {
        switch stage {
        case .workout(let member, _), .quiet(let member, _): member.id
        case .full, .newWeek, .alone: nil
        }
    }

    var isAlone: Bool {
        if case .alone = stage { true } else { false }
    }

    /// Moves the foot when what it is for changes.
    var phase: String {
        switch stage {
        case .workout(let member, _): "workout-\(member.id)"
        case .quiet(let member, _): "quiet-\(member.id)"
        case .full: "full"
        case .newWeek: "newWeek"
        case .alone: "alone"
        }
    }
}

enum SocialStage {
    /// Someone's last workout this week.
    case workout(CircleMember, WorkoutSessionRowPresenter)
    /// Nothing from them yet this week, and the day they last trained.
    case quiet(CircleMember, lastTrained: Date?)
    /// Everyone met their own goal.
    case full
    /// Nothing on the bar yet: how last week went.
    case newWeek(last: SharedBar)
    /// Nobody on the bar but the reader.
    case alone(CircleMember)
}

extension SocialPresenter {

    /// Nil until there is an account to draw.
    func page(now: Date = .now) -> SocialPage? {
        guard let reader = interactor.currentUser else { return nil }
        let strip = circleMembers
        let friends = friendsOnBar(strip)
        let onBar = Set(friends.map(\.userId))
        let mine = strip.first { $0.isCurrentUser } ?? readerAlone(reader, now: now)
        let members = strip.filter { onBar.contains($0.id) } + [mine]
        let bar = makeBar(of: members, readerId: reader.userId, inWeekOf: now)
        return SocialPage(bar: bar, members: members, stage: stage(bar: bar, members: members, mine: mine, now: now))
    }

    /// Only people who follow the reader back: nobody is on a bar without having agreed to it.
    private func friendsOnBar(_ strip: [CircleMember]) -> [UserModel] {
        SharedBar.friends(
            from: strip.filter(\.followsBack).map(\.user), settings: interactor.privateUserSettings, sessions: circleSessions
        )
    }

    /// The friends beside the reader.
    var peopleOnBar: Int { friendsOnBar(circleMembers).count }

    /// How many could be: everyone who follows the reader back.
    var peopleWhoFollowBack: Int { friends.filter(\.followsBack).count }

    /// People are followed, and none of them follows back yet.
    var waitsForFollowBack: Bool { !friends.isEmpty && peopleWhoFollowBack == 0 }

    /// The reader chose them, so it doesn't change with who trained last.
    var hasChosenBar: Bool {
        let picked = Set(interactor.privateUserSettings.barUserIds ?? [])
        return friends.contains { $0.followsBack && picked.contains($0.id) && !isMuted($0) }
    }

    func isMuted(_ member: CircleMember) -> Bool { interactor.privateUserSettings.hasMuted(member.id) }

    func onChooseBarPressed() {
        interactor.trackEvent(eventName: "SocialView_ChooseBar_Press", parameters: nil, type: .analytic)
        router.showBarPeopleView()
    }

    private func readerAlone(_ reader: UserModel, now: Date) -> CircleMember {
        let trained = interactor.workoutSessions.contains { $0.isFinishedWorkout && Calendar.current.isDate($0.dateCreated, inSameDayAs: now) }
        return withWeeklyProgress(CircleMember(user: reader, trainedToday: trained, canNudge: false), readerId: reader.userId, now: now)
    }

    private func makeBar(of members: [CircleMember], readerId: String, inWeekOf date: Date) -> SharedBar {
        SharedBar.make(users: members.map(\.user), readerId: readerId, sessions: circleSessions, inWeekOf: date)
    }

    private func stage(bar: SharedBar, members: [CircleMember], mine: CircleMember, now: Date) -> SocialStage {
        guard members.count > 1 else { return .alone(mine) }
        if let picked = members.first(where: { $0.id == pickedPersonId }) { return card(of: picked, now: now) }
        if bar.isFull { return .full }
        if bar.isEmpty {
            let lastWeek = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: now) ?? now
            return .newWeek(last: makeBar(of: members, readerId: mine.id, inWeekOf: lastWeek))
        }
        // The friend who trained last, else the reader's own.
        let latest = members
            .filter { !$0.isCurrentUser }
            .compactMap { member in lastWorkout(of: member.id, inWeekOf: now).map { (member, $0.dateCreated) } }
            .max { $0.1 < $1.1 }
        return card(of: latest?.0 ?? mine, now: now)
    }

    private func card(of member: CircleMember, now: Date) -> SocialStage {
        if let session = lastWorkout(of: member.id, inWeekOf: now) {
            return .workout(member, workoutCard(for: session, author: member.user))
        }
        let last = circleSessions.filter { $0.authorId == member.id && $0.isFinishedWorkout && $0.dateCreated <= now }.map(\.dateCreated).max()
        return .quiet(member, lastTrained: last)
    }

    /// One that moderation has taken down still counts for its author, and isn't shown.
    private func lastWorkout(of userId: String, inWeekOf date: Date) -> WorkoutSessionModel? {
        WorkoutSessionHighlights.sessions(of: userId, inWeekOf: date, history: circleSessions)
            .filter { !$0.isHidden(from: interactor.currentUser?.userId) }
            .max { $0.dateCreated < $1.dateCreated }
    }

    /// The same one until the workout itself changes, so that a cheer on its way isn't undone by a redraw.
    private func workoutCard(for session: WorkoutSessionModel, author: UserModel) -> WorkoutSessionRowPresenter {
        if let kept = workoutCards[session.id],
           kept.session.likedByUserIds == session.likedByUserIds,
           kept.session.dateModified == session.dateModified {
            return kept
        }
        let card = WorkoutSessionRowPresenter(
            interactor: interactor,
            router: router,
            delegate: WorkoutSessionRowDelegate(session: session, author: author)
        )
        workoutCards[session.id] = card
        return card
    }

    // MARK: - On the card

    /// "40 min ago, 3rd of 4 this week"
    func when(_ card: WorkoutSessionRowPresenter, by member: CircleMember) -> String {
        CircleWords.when(
            card.session.endedAt ?? card.session.dateCreated,
            number: max(card.weeklyWorkoutNumber, 1),
            goal: member.weeklyGoal
        )
    }

    /// The weight lifted, in the reader's own unit; the sets of a workout without weights.
    func figure(of card: WorkoutSessionRowPresenter) -> (value: String, unit: String) {
        let kilograms = card.session.loggedVolumeKg
        guard kilograms > 0 else {
            let sets = card.workingSetCount
            return (sets.formatted(), sets == 1 ? String(localized: "set") : String(localized: "sets"))
        }
        let isPounds = interactor.currentUser?.submittedWeightUnitPreference == .pounds
        let value = UnitConversion.convertWeight(kilograms, to: isPounds ? ExerciseWeightUnit.pounds : .kilograms)
        return (
            value.formatted(.number.precision(.fractionLength(0))),
            (isPounds ? ExerciseWeightUnit.pounds : .kilograms).abbreviation
        )
    }

    /// "48 min, 16 sets"
    func detail(of card: WorkoutSessionRowPresenter) -> String {
        [card.durationText, card.session.loggedVolumeKg > 0 ? Format.sets(Double(card.workingSetCount)) : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    /// The drawing of the first exercise that has one.
    func imageName(of card: WorkoutSessionRowPresenter) -> String? {
        card.session.exercises.lazy.compactMap { $0.imageName(in: self.interactor.allExercises) }.first
    }

    // MARK: - Who cheered

    func cheers(for card: WorkoutSessionRowPresenter, on bar: SharedBar) -> (faces: [FaceStack.Face], text: String) {
        guard card.session.isKeptPrivate != true else { return ([], String(localized: "Only you see this one")) }
        let readerId = interactor.currentUser?.userId
        let known = card.session.likedByUserIds.filter { $0 != readerId }.compactMap { id in
            interactor.followingUsers.first { $0.userId == id }
        }
        var faces = known.map { user in
            FaceStack.Face(
                id: user.userId,
                name: user.firstNameCalculated ?? "?",
                imageUrl: user.profileImageNameCalculated,
                hue: bar.people.first { $0.id == user.userId }?.hue ?? 0
            )
        }
        if card.isLiked, let reader = interactor.currentUser {
            faces.append(FaceStack.Face(id: reader.userId, name: reader.firstNameCalculated ?? "?", imageUrl: reader.profileImageNameCalculated, hue: nil))
        }
        let named = known.prefix(2).map { $0.firstNameCalculated ?? String(localized: "Unknown") }
        let others = card.likeCount - named.count - (card.isLiked ? 1 : 0)
        return (faces, CircleWords.cheers(Array(named), isCheered: card.isLiked, others: max(others, 0)))
    }

    // MARK: - Actions

    func onFacePressed(_ member: CircleMember) {
        interactor.trackEvent(event: Event.circleMemberPressed)
        // A second tap on the same face goes to the person.
        if pickedPersonId == member.id, !member.isCurrentUser {
            onPersonPressed(member)
        } else {
            pickedPersonId = member.id
        }
    }

    func onPersonPressed(_ member: CircleMember) {
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: member.user))
    }

    func onInvitePressed() {
        interactor.trackEvent(eventName: "SocialView_InviteFriend_Press", parameters: nil, type: .analytic)
        router.showInviteFriendView()
    }

    func onFindPeoplePressed() {
        interactor.trackEvent(eventName: "SocialView_FindPeople_Press", parameters: nil, type: .analytic)
        router.showFindPeopleView()
    }

    func onEnterInviteCodePressed() {
        router.showInviteCodeView()
    }

    func onEveryonePressed() {
        interactor.trackEvent(eventName: "SocialView_Everyone_Press", parameters: nil, type: .analytic)
        router.showCirclePeopleView()
    }

    func onSharePressed(_ card: WorkoutSessionRowPresenter) {
        router.showShareSheet(items: [card.webLink.map { "\(card.shareSummary)\n\($0.absoluteString)" } ?? card.shareSummary])
    }

    /// Everyone followed, for "Your People".
    var friends: [CircleMember] { circleMembers.filter { !$0.isCurrentUser } }

    /// Everyone's last workout this week that the reader hasn't cheered.
    func uncheered(on page: SocialPage, now: Date = .now) -> [WorkoutSessionRowPresenter] {
        uncheered(page.members.filter { !$0.isCurrentUser }, now: now)
    }

    func uncheeredToday(now: Date = .now) -> [WorkoutSessionRowPresenter] {
        uncheered(friends.filter(\.trainedToday), now: now)
    }

    private func uncheered(_ members: [CircleMember], now: Date) -> [WorkoutSessionRowPresenter] {
        members
            .compactMap { member in lastWorkout(of: member.id, inWeekOf: now).map { workoutCard(for: $0, author: member.user) } }
            .filter { !$0.isLiked }
    }

    func onCheerEveryonePressed(_ cards: [WorkoutSessionRowPresenter]) {
        interactor.trackEvent(eventName: "SocialView_CheerEveryone_Press", parameters: ["count": cards.count], type: .analytic)
        interactor.playHaptic(option: .success)
        cards.forEach { $0.onLikeButtonPressed() }
    }
}
