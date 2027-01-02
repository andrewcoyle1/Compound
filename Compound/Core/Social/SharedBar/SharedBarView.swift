//
//  SharedBarView.swift
//  Compound
//

import SwiftUI

extension Color {
    /// A person's color on the shared bar: the accent for the reader.
    static func person(_ hue: Int?) -> Color {
        guard let hue else { return .accentColor }
        return friends[hue % friends.count]
    }
}

/// A bar with a plate for each workout, in its owner's color, and a dashed one for each still to come. The
/// picked person's plates stand taller, so that they can be told apart without the color.
struct SharedBarView: View {
    let bar: SharedBar
    var pickedId: String?
    var height: CGFloat = 104

    private enum Metrics {
        static let bar: CGFloat = 6
        static let collar = CGSize(width: 6, height: 18)
        static let grip: CGFloat = 60
        static let gap: CGFloat = 4
        static let tightGap: CGFloat = 1.5
        static let widest: CGFloat = 14
        static let radius: CGFloat = 5
        /// Each plate is a little shorter than the one inside it, down to `shortest`.
        static let step: CGFloat = 0.03
        static let shortest: CGFloat = 0.7
        static let rest: CGFloat = 0.86
        /// From here on the plates are thin, so the gaps are too.
        static let crowded = 9
        /// A challenge can have fifty a side: then the gap is a hair, or nothing would be left for the plates.
        static let packed = 16
        static let hairGap: CGFloat = 0.5
    }

    private struct Place: Identifiable {
        let id: Int
        let plate: SharedBar.Plate?
    }

    /// Plates go on one side and then the other, from the collar out.
    private func side(_ side: Int) -> [Place] {
        let total = max(bar.total, bar.plates.count)
        return stride(from: side, to: total, by: 2).map { index in
            Place(id: index, plate: index < bar.plates.count ? bar.plates[index] : nil)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sleeve(Array(side(0).reversed()), isLeading: true)
            collar
            Color.clear.frame(width: Metrics.grip)
            collar
            sleeve(side(1), isLeading: false)
        }
        .frame(height: height)
        .background { Capsule().fill(.inkTertiary).frame(height: Metrics.bar) }
        .reducedMotionAnimation(.plate, value: bar.plates)
        .reducedMotionAnimation(.plate, value: pickedId)
        .accessibilityHidden(true)
    }

    private var collar: some View {
        RoundedRectangle(cornerRadius: Metrics.collar.width / 2, style: .continuous)
            .fill(.inkSecondary)
            .frame(width: Metrics.collar.width, height: Metrics.collar.height)
    }

    private func sleeve(_ places: [Place], isLeading: Bool) -> some View {
        HStack(spacing: Self.gap(for: places.count)) {
            ForEach(places) { place in
                face(place.plate, line: places.count >= Metrics.packed ? 0.5 : 1.5)
                    .frame(maxWidth: Metrics.widest)
                    .frame(height: height * tallness(place))
            }
        }
        .padding(isLeading ? .trailing : .leading, Metrics.gap)
        .frame(maxWidth: .infinity, alignment: isLeading ? .trailing : .leading)
    }

    private static func gap(for count: Int) -> CGFloat {
        if count >= Metrics.packed { return Metrics.hairGap }
        return count >= Metrics.crowded ? Metrics.tightGap : Metrics.gap
    }

    private func tallness(_ place: Place) -> CGFloat {
        let fromCollar = CGFloat(place.id / 2)
        let base = max(Metrics.shortest, 1 - Metrics.step * fromCollar)
        guard let pickedId, let plate = place.plate else { return base * Metrics.rest }
        return plate.personId == pickedId ? base : base * Metrics.rest
    }

    @ViewBuilder
    private func face(_ plate: SharedBar.Plate?, line: CGFloat) -> some View {
        if let plate {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).fill(Color.person(plate.hue))
        } else {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: line, dash: [4, 4]))
        }
    }
}

#Preview {
    let people = [("a", 4, 3, 0), ("b", 5, 1, 1), ("c", 3, 0, 2)].map {
        SharedBar.Person(id: $0.0, name: $0.0, goal: $0.1, hue: $0.3, sessions: $0.2)
    }
    let plates = ["a", "b", "a", "me", "a", "me"].enumerated().map { index, id in
        SharedBar.Plate(id: "\(index)", personId: id, hue: id == "me" ? nil : id == "a" ? 0 : 1)
    }
    return VStack(spacing: Spacing.xxl) {
        SharedBarView(bar: SharedBar(people: people, plates: plates))
        SharedBarView(bar: SharedBar(people: people, plates: plates), pickedId: "a")
    }
    .padding()
    .background(Color.canvas)
}
