//
//  PersonPicker.swift
//  Compound
//

import SwiftUI

/// Friends in a row of faces, any number of them picked, for a challenge or something to send.
struct PersonPicker: View {
    let users: [UserModel]
    let isPicked: (UserModel) -> Bool
    let onPick: (UserModel) -> Void

    var body: some View {
        PlateGrid(columns: 4) {
            ForEach(users) { user in
                let name = user.firstNameCalculated ?? user.commonNameCalculated ?? String(localized: "Unknown")
                let picked = isPicked(user)
                Button { onPick(user) } label: {
                    VStack(spacing: Spacing.xs) {
                        PersonFace(name: name, imageUrl: user.profileImageNameCalculated, hue: SharedBar.hue(for: user.userId), isPicked: picked, size: 56)
                            .overlay(alignment: .bottomTrailing) {
                                if picked {
                                    Image(systemName: Symbol.selected)
                                        .plateFont(.noteStrong)
                                        .foregroundStyle(.onAccent)
                                        .padding(Spacing.xs)
                                        .background(.tint, in: .circle)
                                }
                            }
                        Text(verbatim: name).plateFont(.noteStrong).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(.inkPrimary)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(name)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: users.filter(isPicked).count)
    }
}

#Preview {
    PersonPicker(users: Array(UserModel.mocks.prefix(4)), isPicked: { $0.userId == UserModel.mocks[0].userId }, onPick: { _ in })
        .padding()
        .background(Color.canvas)
}
