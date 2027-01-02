//
//  PersonFace.swift
//  Compound
//

import SwiftUI

/// Someone's picture, or their initial on their own color, inside a ring of their week.
struct PersonFace: View {
    let name: String
    var imageUrl: String?
    var hue: Int?
    /// How far they are to their own goal; nil draws no ring.
    var fraction: Double?
    var isPicked = false
    var size: CGFloat = 58

    private var ring: CGFloat { max(3, size / 15) }

    var body: some View {
        ZStack {
            Circle().fill(Color.surface)
            Circle().fill(Color.person(hue).opacity(hue == nil ? 0.12 : 0.3))
            if let imageUrl, !imageUrl.isEmpty {
                UserAvatarView(imageUrl: imageUrl, size: size)
            } else {
                Text(verbatim: String(name.prefix(1)).uppercased())
                    .plateFont(size > PlateMetrics.ringSize ? .footFigure : size > PlateMetrics.target ? .figureSmall : .noteStrong)
                    .foregroundStyle(.inkPrimary)
                    // It has to fit its circle.
                    .dynamicTypeSize(...DynamicTypeSize.large)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .padding(fraction == nil ? 0 : ring * 1.5)
        .overlay {
            if let fraction {
                SweepRing(fraction: fraction, color: .doneMark, lineWidth: ring) { Color.clear }
            }
        }
        .padding(fraction == nil ? 0 : ring)
        .overlay {
            if isPicked { Circle().strokeBorder(.tint, lineWidth: 2.5) }
        }
        .accessibilityHidden(true)
    }
}

/// A few people side by side: who cheered, or the friends on a profile.
struct FaceStack: View {
    struct Face: Identifiable, Equatable {
        let id: String
        let name: String
        let imageUrl: String?
        let hue: Int?
    }

    let faces: [Face]
    var size: CGFloat = 26
    var most = 3

    var body: some View {
        HStack(spacing: -Spacing.s) {
            ForEach(faces.prefix(most)) { face in
                PersonFace(name: face.name, imageUrl: face.imageUrl, hue: face.hue, size: size)
                    .padding(2)
                    .background(Color.surface, in: .circle)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The people on the bar in a row. Tap one to see their last workout and pick out their plates.
struct FaceRow: View {
    let members: [CircleMember]
    let bar: SharedBar
    let pickedId: String?
    let onPick: (CircleMember) -> Void
    /// Hidden once the bar holds all it can.
    var onInvite: (() -> Void)?

    private static let awayOpacity = 0.45

    @ScaledMetric(relativeTo: .caption) private var cell: CGFloat = 76

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(members) { member in
                    Button { onPick(member) } label: { face(member) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(CircleWords.spoken(member))
                        .accessibilityAddTraits(member.id == pickedId ? .isSelected : [])
                }
                if let onInvite {
                    Button(action: onInvite) { invite }
                        .buttonStyle(.platePress)
                        .accessibilityLabel("Invite a Friend")
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .vibrates(.selection, trigger: pickedId)
    }

    private func face(_ member: CircleMember) -> some View {
        let hue = bar.hue(of: member.id)
        return VStack(spacing: Spacing.xs) {
            PersonFace(
                name: member.name,
                imageUrl: member.user.profileImageNameCalculated,
                hue: hue,
                fraction: member.isAway ? 0 : member.weeklyProgress,
                isPicked: member.id == pickedId,
                size: 50
            )
            .opacity(member.isAway ? Self.awayOpacity : 1)
            .overlay(alignment: .bottomTrailing) {
                if member.isAway {
                    Image(systemName: Symbol.away)
                        .plateFont(.note)
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .padding(Spacing.xs)
                        .background(Color.surface, in: .circle)
                }
            }
            Text(verbatim: member.isCurrentUser ? String(localized: "You") : member.firstName)
                .plateFont(.noteStrong)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            // The same color as their plates, for when there is a photo over it.
            Capsule()
                .fill(Color.person(hue))
                .frame(width: Spacing.l, height: Spacing.xs)
                .opacity(member.isAway ? 0 : 1)
        }
        .foregroundStyle(.inkPrimary)
        .frame(width: cell)
        .contentShape(.rect)
    }

    private var invite: some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: Symbol.addFriend)
                .plateFont(.plateTitle)
                .frame(width: 58, height: 58)
                .overlay {
                    Circle().strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
                }
                .padding(Spacing.xs)
            Text("Invite").plateFont(.noteStrong)
        }
        .foregroundStyle(.inkSecondary)
        .frame(width: cell)
        .contentShape(.rect)
    }
}
