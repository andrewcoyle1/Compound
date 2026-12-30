//
//  WeekFan.swift
//  Compound
//
//  Three small cards fanned out beside "Your Week": what the story is about, before it is played.
//

import SwiftUI

struct WeekFan: View {

    struct Content: Equatable {
        /// "4 of 4"
        let workouts: String
        let imageName: String?
        /// Nil without a protein target or a day logged.
        var protein: Protein?
        /// Nil without a change to show.
        var weight: Weight?
    }

    struct Protein: Equatable {
        let days: Int
        /// Each day's share of its target, 0 to 1.
        let shares: [Double]
        let isEnough: [Bool]
    }

    struct Weight: Equatable {
        let change: String
        let unit: String
        let points: [TrendPoint]
    }

    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false

    private enum Metrics {
        static let card = CGSize(width: 134, height: 196)
        static let size = CGSize(width: 210, height: 330)
        static let radius: CGFloat = 26
        static let chart: CGFloat = 70
        static let art: CGFloat = 104
        static let shadow: CGFloat = 14
        static let shadowDrop: CGFloat = 8
        static let shadowOpacity = 0.14
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let weight = content.weight {
                card(angle: 9, offset: CGSize(width: 40, height: 0)) { weightCard(weight) }
            }
            if let protein = content.protein {
                card(angle: 1, offset: CGSize(width: -16, height: 42)) { proteinCard(protein) }
            }
            card(angle: -8, offset: CGSize(width: -64, height: 102)) { workoutCard }
        }
        .frame(width: Metrics.size.width, height: Metrics.size.height, alignment: .topTrailing)
        .onAppear { withReducedMotionAnimation(.plate) { isOpen = true } }
        // The story says all of it in words.
        .accessibilityHidden(true)
    }

    /// Each starts square in the middle of the pile and turns out to its place.
    private func card(angle: Double, offset: CGSize, @ViewBuilder _ body: () -> some View) -> some View {
        let isPlaced = isOpen || reduceMotion
        return VStack(alignment: .leading, spacing: 0, content: body)
            .padding(PlateMetrics.padding)
            .frame(width: Metrics.card.width, height: Metrics.card.height, alignment: .topLeading)
            .background(Color.surface, in: .rect(cornerRadius: Metrics.radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).strokeBorder(Color.quietFill)
            }
            .shadow(color: .black.opacity(Metrics.shadowOpacity), radius: Metrics.shadow, y: Metrics.shadowDrop)
            .rotationEffect(.degrees(isPlaced ? angle : 0))
            .offset(isPlaced ? offset : CGSize(width: 0, height: 42))
    }

    private var workoutCard: some View {
        Group {
            Text(verbatim: content.workouts)
                .plateFont(.figure)
                .foregroundStyle(.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if let imageName = content.imageName {
                ExerciseArt(imageName: imageName)
                    .frame(height: Metrics.art)
            }
        }
    }

    private func proteinCard(_ protein: Protein) -> some View {
        Group {
            Figure(protein.days.formatted(), unit: String(localized: "days"), font: .figure)
            Spacer(minLength: 0)
            HStack(spacing: Spacing.xs) {
                ForEach(Array(protein.shares.enumerated()), id: \.offset) { index, share in
                    RisingBar(
                        fraction: share,
                        index: index,
                        color: protein.isEnough[index] ? .protein : .quietFill,
                        radius: Radius.s / 2
                    )
                }
            }
            .frame(height: Metrics.chart)
        }
    }

    private func weightCard(_ weight: Weight) -> some View {
        Group {
            Figure(weight.change, unit: weight.unit, font: .figure)
            Spacer(minLength: 0)
            TrendLine(points: weight.points, color: Color.Metric.scaleWeight)
                .frame(height: Metrics.chart)
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    let day = { (offset: Int) in Date(timeIntervalSinceNow: Double(offset) * 86_400) }
    WeekFan(content: WeekFan.Content(
        workouts: "4 of 4",
        imageName: "BarbellBenchPress",
        protein: .init(days: 5, shares: [0.94, 0.59, 0.93, 0.97, 0.7, 0.94, 1], isEnough: [true, false, true, true, false, true, true]),
        weight: .init(change: "−0.2", unit: "kg", points: (0..<7).map { TrendPoint(date: day($0), value: 82.6 - Double($0) * 0.03) })
    ))
    .padding(60)
}
