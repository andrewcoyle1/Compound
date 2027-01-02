//
//  SocialPresenter+Groups.swift
//  Compound
//
//  The named groups beside the reader's own bar: which one is on screen, and who is in it.
//

import SwiftUI

extension SocialPresenter {

    var groups: [FriendGroup] { interactor.groups }

    /// The group on screen; nil for the reader's own bar.
    var group: FriendGroup? { groups.first { $0.id == pickedGroupId } }

    var pageTitle: String {
        if let group { return group.name }
        return groups.isEmpty ? String(localized: "Social") : String(localized: "Your Bar")
    }

    /// For somebody with a friend to ask.
    var offersGroup: Bool { peopleWhoFollowBack > 0 }

    func groupPage(now: Date = .now) -> GroupPage? {
        guard let group, let reader = interactor.currentUser else { return nil }
        let away = group.memberIds.filter { ($0 == reader.userId ? interactor.breakUntil : interactor.friendAwayUntil($0)) != nil }
        return GroupPage.make(
            group: group, weeks: interactor.groupWeeks(groupId: group.id), users: knownUsers, readerId: reader.userId,
            away: Set(away), pickedId: pickedGroupPersonId, now: now
        )
    }

    /// Friends, the reader, and the members fetched because nobody follows them.
    private var knownUsers: [String: UserModel] {
        var users = groupUsers
        for user in interactor.followingUsers { users[user.userId] = user }
        if let reader = interactor.currentUser { users[reader.userId] = reader }
        return users
    }

    func loadGroups() async {
        // Silent: what is on screen stays if it fails.
        do {
            try await interactor.refreshGroups()
        } catch {
            interactor.trackEvent(eventName: "SocialView_LoadGroups_Fail", parameters: error.eventParameters, type: .warning)
        }
        await loadGroupUsers()
    }

    /// Fetched as the group on screen changes too.
    func loadGroupUsers() async {
        for id in Set((groups + groupInvitations).flatMap { $0.memberIds + $0.invitedIds }) where knownUsers[id] == nil {
            groupUsers[id] = try? await interactor.getUser(userId: id)
        }
    }

    func onGroupPicked(_ id: String?) {
        interactor.trackEvent(eventName: "SocialView_Group_Pick", parameters: nil, type: .analytic)
        pickedGroupId = id
        pickedGroupPersonId = nil
    }

    func onGroupPersonPressed(_ person: BarPerson) {
        guard !person.isWaiting else { return }
        // A second tap on the same face goes to the person.
        if pickedGroupPersonId == person.id, !person.isReader {
            openGroupPerson(person)
        } else {
            pickedGroupPersonId = person.id
        }
    }

    func openGroupPerson(_ person: BarPerson) {
        guard !person.isReader, let user = knownUsers[person.id] else { return }
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: user))
    }

    // MARK: - On the card

    /// "Rosa, 3 hr. ago"
    func above(_ card: GroupPage.Card) -> String {
        [card.person.name, card.lastTrained.map { CircleWords.ago($0) }].compactMap { $0 }.joined(separator: ", ")
    }

    func title(of card: GroupPage.Card) -> String {
        guard card.count > 0 else { return String(localized: "A quiet week so far") }
        return card.count > card.goal
            ? String(localized: "\(CircleWords.ordinal(card.count)) this week")
            : String(localized: "\(CircleWords.ordinal(card.count)) of \(card.goal) this week")
    }

    /// Whether their workouts can be opened is as it always was: the group changes nothing about it.
    func detail(of card: GroupPage.Card) -> String {
        let person = card.person
        if person.isReader { return String(localized: "Your goal is \(card.goal) workouts.") }
        guard let user = knownUsers[person.id], let reader = interactor.currentUser else { return "" }
        if reader.follows(person.id) || user.isPrivate != true { return String(localized: "Tap to see \(person.name)’s workouts.") }
        return user.follows(reader.userId)
            ? String(localized: "You don’t follow \(person.name), so the workout itself stays closed.")
            : String(localized: "You don’t follow each other, so the workout itself stays closed.")
    }

    /// Nil for the reader and for anyone followed already.
    func followOffer(for card: GroupPage.Card) -> (title: String, user: UserModel)? {
        guard !card.person.isReader, let user = knownUsers[card.person.id] else { return nil }
        switch interactor.followState(for: user) {
        case .following: return nil
        case .requested: return (String(localized: "Requested"), user)
        case .follow: return (user.isPrivate == true ? String(localized: "Ask to Follow") : String(localized: "Follow"), user)
        }
    }

    func onFollowPressed(_ user: UserModel) {
        interactor.playHaptic(option: .light)
        FollowFlow(interactor: interactor, router: router).onButtonPressed(user: user)
    }

    // MARK: - Asked, making and leaving

    var groupInvitations: [FriendGroup] { interactor.groupInvitations }

    func onGroupInvitationPressed(_ group: FriendGroup) {
        interactor.trackEvent(eventName: "SocialView_GroupInvitation_Press", parameters: nil, type: .analytic)
        router.showGroupInvitationView(delegate: GroupInvitationDelegate(group: group))
    }

    func onNewGroupPressed() {
        interactor.trackEvent(eventName: "SocialView_NewGroup_Press", parameters: nil, type: .analytic)
        router.showNewGroupView(delegate: NewGroupDelegate())
    }

    /// Only its owner can ask, and only while there is room.
    func canAskMore(into group: FriendGroup) -> Bool { group.ownerId == interactor.currentUser?.userId && group.room > 0 }

    func onAskMorePressed(_ group: FriendGroup) { router.showNewGroupView(delegate: NewGroupDelegate(group: group)) }

    func onLeaveGroupPressed(_ group: FriendGroup) {
        router.showAlert(
            title: String(localized: "Leave \(group.name)?"),
            subtitle: String(localized: "Your plates come off its bar. Nobody is told."),
            buttons: {
                AnyView(VStack {
                    Button("Leave", role: .destructive) { self.leave(group) }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    func leave(_ group: FriendGroup) {
        Task {
            do {
                try await interactor.leaveGroup(group)
                interactor.trackEvent(eventName: "SocialView_LeaveGroup_Success", parameters: nil, type: .analytic)
                pickedGroupId = nil
            } catch {
                interactor.trackEvent(eventName: "SocialView_LeaveGroup_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Leave"), error: error)
            }
        }
    }

    /// From a push, or after joining or making one: the group itself for a member, else the question.
    func open(groupId id: String) async throws {
        if groups.contains(where: { $0.id == id }) {
            onGroupPicked(id)
            await loadGroupUsers()
            return
        }
        let group = try await interactor.fetchGroup(id: id)
        guard let readerId = interactor.currentUser?.userId else { return }
        if group.memberIds.contains(readerId) {
            await loadGroups()
            onGroupPicked(id)
        } else {
            router.showGroupInvitationView(delegate: GroupInvitationDelegate(group: group))
        }
    }
}
