//
//  FriendsBar.swift
//  Compound
//
//  The bar shared with friends as a workout ends: the plate it put on, and what is still to come.
//

import SwiftUI

struct FriendsBar: Equatable {
    let bar: SharedBar
    let faces: [FaceStack.Face]
    /// The reader, whose plates stand taller.
    let readerId: String
    let isKeptPrivate: Bool
    let title: String
    let detail: String

    private static let mostNamed = 3

    init(bar: SharedBar, session: WorkoutSessionModel, friends: [UserModel]) {
        self.bar = bar
        readerId = session.authorId
        isKeptPrivate = session.isKeptPrivate == true
        faces = friends.map { friend in
            FaceStack.Face(
                id: friend.userId, name: friend.firstNameCalculated ?? "?", imageUrl: friend.profileImageNameCalculated,
                hue: bar.people.first { $0.id == friend.userId }?.hue
            )
        }
        let count = bar.plates.count
        if isKeptPrivate {
            title = String(localized: "This one is only yours")
            detail = String(localized: "Your week has it. Your friends’ bar stays at \(count) of \(bar.total).")
        } else if !bar.plates.contains(where: { $0.id == session.id }) {
            // Past their own goal nothing more goes on.
            title = String(localized: "The bar is at \(count) of \(bar.total)")
            detail = String(localized: "Your part of it was already on.")
        } else if bar.isFull {
            title = String(localized: "Your plate filled it: \(count) of \(bar.total)")
            detail = String(localized: "Everyone reached their own goal")
        } else {
            title = String(localized: "Your plate is on: \(count) of \(bar.total)")
            detail = Self.toCome(on: bar, readerId: session.authorId)
        }
    }

    /// "Maya needs 1 more, Priya 3, Tom 2", or how many are left where only the reader's are, or there are
    /// too many people to name.
    private static func toCome(on bar: SharedBar, readerId: String) -> String {
        let waiting = bar.people.filter { $0.id != readerId && !$0.isDone }
        guard let first = waiting.first, waiting.count <= mostNamed else { return String(localized: "\(bar.missing) more fill it") }
        let others = waiting.dropFirst().map { "\($0.name) \($0.goal - $0.counted)" }
        return ([String(localized: "\(first.name) needs \(first.goal - first.counted) more")] + others).joined(separator: ", ")
    }
}

struct FriendsBarCard: View {
    let friends: FriendsBar

    private static let height: CGFloat = 84

    var body: some View {
        if friends.isKeptPrivate {
            ProgressNote(symbol: Symbol.locked, title: friends.title, detail: friends.detail)
        } else {
            VStack(alignment: .leading, spacing: Spacing.m) {
                AdaptiveStack(spacing: Spacing.s) {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: friends.title).plateFont(.plateTitle)
                        Text(verbatim: friends.detail).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    FaceStack(faces: friends.faces)
                }
                SharedBarView(bar: friends.bar, pickedId: friends.readerId, height: Self.height)
            }
            .padding(Spacing.l)
            .plateSurface()
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview {
    let people = [("me", 4, 3, Int?.none), ("Maya", 4, 3, 0), ("Priya", 5, 2, 1)].map {
        SharedBar.Person(id: $0.0, name: $0.0, goal: $0.1, hue: $0.3, sessions: $0.2)
    }
    let plates = ["Maya", "me", "Maya", "Priya", "me", "Maya", "Priya", "me"].enumerated().map { index, id in
        SharedBar.Plate(id: index == 7 ? "new" : "\(index)", personId: id, hue: id == "me" ? nil : id == "Maya" ? 0 : 1)
    }
    let bar = SharedBar(people: people, plates: plates)
    var session = WorkoutSessionModel(id: "new", authorId: "me", name: "Push", dateCreated: .now, exercises: [])
    let shared = FriendsBar(bar: bar, session: session, friends: [])
    session.isKeptPrivate = true
    return VStack(spacing: Spacing.l) {
        FriendsBarCard(friends: shared)
        FriendsBarCard(friends: FriendsBar(bar: bar, session: session, friends: []))
    }
    .padding()
    .background(Color.canvas)
}
