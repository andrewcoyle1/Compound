//
//  BarFaces.swift
//  Compound
//

import SwiftUI

/// Someone under a bar that isn't only the reader's own friends.
struct BarPerson: Identifiable, Equatable {
    let id: String
    let name: String
    let imageUrl: String?
    let hue: Int?
    var isReader = false
    /// Asked, and not in it yet.
    var isWaiting = false
    /// "2 of 4", in a group. A challenge has no count beside a name.
    var week: String?
}

/// Everyone under the bar, and the ones who haven't answered, faded.
struct BarFaces: View {
    let people: [BarPerson]
    var pickedId: String?
    let onPick: (BarPerson) -> Void

    private static let size: CGFloat = 50
    private static let waitingOpacity = 0.5

    @ScaledMetric(relativeTo: .caption) private var cell: CGFloat = 76

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(people) { person in
                    Button { onPick(person) } label: { face(person) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(spoken(person))
                        .accessibilityAddTraits(person.id == pickedId ? .isSelected : [])
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: pickedId)
    }

    private func spoken(_ person: BarPerson) -> String {
        [person.name, person.isWaiting ? String(localized: "asked") : person.week].compactMap { $0 }.joined(separator: ", ")
    }

    private func face(_ person: BarPerson) -> some View {
        VStack(spacing: Spacing.xs) {
            PersonFace(name: person.name, imageUrl: person.imageUrl, hue: person.hue, isPicked: person.id == pickedId, size: Self.size)
                .opacity(person.isWaiting ? Self.waitingOpacity : 1)
                .overlay {
                    if person.isWaiting {
                        Circle().strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
                    }
                }
            Text(verbatim: person.name).plateFont(.noteStrong).lineLimit(1).minimumScaleFactor(0.7)
            if person.isWaiting {
                Text("asked").plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                // The same color as their plates, for when there is a photo over it.
                Capsule().fill(Color.person(person.hue)).frame(width: Spacing.l, height: Spacing.xs)
                if let week = person.week {
                    Text(verbatim: week).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .foregroundStyle(.inkPrimary)
        .frame(width: cell)
        .contentShape(.rect)
    }
}

#Preview {
    @Previewable @State var picked: String? = "2"
    BarFaces(
        people: [
            BarPerson(id: "1", name: "Maya", imageUrl: nil, hue: 0, week: "2 of 4"),
            BarPerson(id: "2", name: "Rosa", imageUrl: nil, hue: 1, week: "4 of 5"),
            BarPerson(id: "3", name: "Tom", imageUrl: nil, hue: 2, isWaiting: true)
        ],
        pickedId: picked, onPick: { picked = $0.id }
    )
    .padding()
    .background(Color.canvas)
}
