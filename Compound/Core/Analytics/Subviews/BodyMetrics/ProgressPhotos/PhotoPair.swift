//
//  PhotoPair.swift
//  Compound
//

import SwiftUI

/// Two photos of one pose, the older first, and what is known to have changed between them.
struct PhotoPair {
    let before: ProgressPhotoModel
    let after: ProgressPhotoModel
    let figures: ProgressFigures

    /// Nil unless both photos carry the weight of their day.
    var weightChange: String? {
        guard let old = before.weightKg, let new = after.weightKg else { return nil }
        return figures.change(new - old, .bodyWeight)
    }

    var weightUnit: String { figures.label(.bodyWeight) }

    /// "6 weeks", or days for photos closer than two weeks.
    var span: String {
        let calendar = Calendar.current
        let first = calendar.startOfDay(for: before.date)
        let last = max(first, calendar.startOfDay(for: after.date))
        let days = calendar.dateComponents([.day], from: first, to: last).day ?? 0
        guard days > 0 else { return String(localized: "the same day") }
        return (first..<last).formatted(.components(style: .wide, fields: [days < 14 ? .day : .week]))
    }

    static func weight(of photo: ProgressPhotoModel, figures: ProgressFigures) -> String? {
        photo.weightKg.map { "\(figures.figure($0, .bodyWeight)) \(figures.label(.bodyWeight))" }
    }

    /// The year only where it isn't this one.
    static func day(of photo: ProgressPhotoModel, calendar: Calendar = .current) -> String {
        let isThisYear = calendar.isDate(photo.date, equalTo: Date(), toGranularity: .year)
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return photo.date.formatted(isThisYear ? style : style.year())
    }

    /// "Front photo, Nov 17, 84.6 kg", for VoiceOver.
    static func spoken(_ photo: ProgressPhotoModel, figures: ProgressFigures) -> String {
        [photo.pose.photoTitle, day(of: photo), weight(of: photo, figures: figures)].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The older photo over the newer one, wiped away by a finger.
struct PhotoWipe: View {
    let pair: PhotoPair
    /// How much of the older photo shows, from the leading edge.
    @Binding var split: Double
    var ratio: CGFloat = 1
    var showsWeight = true

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        PhotoTile(photo: pair.after, ratio: ratio)
            .overlay {
                GeometryReader { geometry in
                    let width = geometry.size.width * split
                    ZStack(alignment: .leading) {
                        PhotoTile(photo: pair.before, ratio: ratio)
                            .mask(alignment: .leading) { Rectangle().frame(width: width) }
                        Rectangle()
                            .fill(.surface)
                            .frame(width: PlateMetrics.line)
                            .offset(x: width - PlateMetrics.line / 2)
                        Image(systemName: Symbol.swap)
                            .plateFont(.action)
                            .foregroundStyle(.onAccent)
                            .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                            .background(.tint, in: .circle)
                            .offset(x: width - PlateMetrics.target / 2)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: Spacing.s).onChanged { drag in
                            guard geometry.size.width > 0 else { return }
                            let share = drag.location.x / geometry.size.width
                            split = min(1, max(0, layoutDirection == .rightToLeft ? 1 - share : share))
                        }
                    )
                }
            }
            .overlay(alignment: .bottomLeading) { tag(pair.before).opacity(split > 0.15 ? 1 : 0) }
            .overlay(alignment: .bottomTrailing) { tag(pair.after).opacity(split < 0.85 ? 1 : 0) }
            .clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(PhotoPair.spoken(pair.before, figures: pair.figures)) over \(PhotoPair.spoken(pair.after, figures: pair.figures))"
            )
            .accessibilityValue(Text(Format.percent(split)))
            .accessibilityAdjustableAction { direction in
                split = min(1, max(0, split + (direction == .increment ? 0.25 : -0.25)))
            }
    }

    private func tag(_ photo: ProgressPhotoModel) -> some View {
        PhotoTag(
            weight: showsWeight ? PhotoPair.weight(of: photo, figures: pair.figures) : nil,
            day: PhotoPair.day(of: photo)
        )
        .padding(Spacing.m)
    }
}

/// A photo filling a frame of a fixed shape. Its words are the caller's.
struct PhotoTile: View {
    let photo: ProgressPhotoModel
    var ratio: CGFloat = 3 / 4

    var body: some View {
        Color.quietFill
            .aspectRatio(ratio, contentMode: .fit)
            .overlay { ImageLoaderView(urlString: photo.imageUrl ?? "", resizingMode: .fill) }
            .clipped()
    }
}

/// What a photo weighed and when, on a plate that reads over any picture.
struct PhotoTag: View {
    var weight: String?
    let day: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let weight { Text(verbatim: weight).plateFont(.figureMini) }
            Text(verbatim: day)
                .plateFont(.noteStrong)
                .foregroundStyle(weight == nil ? Color.inkPrimary : .inkSecondary)
        }
        .lineLimit(1)
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .background(.surface, in: .rect(cornerRadius: Radius.m, style: .continuous))
        // Larger, and the tags would cover the body they describe.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

extension ProgressPhotoModel.Pose {
    /// `title` is only the stored word with a capital, which can't be translated.
    var name: String {
        switch self {
        case .front: return String(localized: "Front")
        case .side: return String(localized: "Side")
        case .back: return String(localized: "Back")
        }
    }

    var photoTitle: String {
        switch self {
        case .front: return String(localized: "Front photo")
        case .side: return String(localized: "Side photo")
        case .back: return String(localized: "Back photo")
        }
    }

    var symbol: String {
        switch self {
        case .front: return "figure.arms.open"
        case .side: return "figure.stand"
        case .back: return "figure.mixed.cardio"
        }
    }
}

#Preview("Wipe") {
    @Previewable @State var split = 0.5
    PhotoWipe(
        pair: PhotoPair(
            before: ProgressPhotoModel.mocks[0],
            after: ProgressPhotoModel.mocks[1],
            figures: ProgressFigures(weightUnit: .kilograms, lengthUnit: .centimeters, loadUnit: { _ in .kilograms })
        ),
        split: $split
    )
    .padding()
}
