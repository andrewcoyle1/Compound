//
//  WhatsNewPieces.swift
//  Compound
//

import SwiftUI

/// On Today, just over the week: what a new version brought, and a way to put it away.
struct WhatsNewPlate: View {
    let summary: String
    let onPressed: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onPressed) {
                HStack(spacing: Spacing.m) {
                    TodayLinkSymbol(symbol: Symbol.whatsNew)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("What's New").plateFont(.plateTitle)
                        Text(verbatim: summary).plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding([.vertical, .leading], PlateMetrics.padding)
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityIdentifier("Today.whatsNew")
            Button(action: onClose) {
                Image(systemName: Symbol.close)
                    .plateFont(.action)
                    .foregroundStyle(.inkSecondary)
                    .frame(minWidth: PlateMetrics.target + Spacing.s, minHeight: PlateMetrics.target + Spacing.s)
                    .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("Today.whatsNew.close")
        }
        .frame(maxWidth: .infinity)
        .plateSurface()
    }
}

/// What a change is drawn with. A new drawing is a new case here.
enum WhatsNewPicture: Equatable {
    case exercise(String)
    case symbol(String)
    case widget
    case group

    /// From `WhatsNew.json`. Nil for one this version doesn't know.
    init?(_ text: String?) {
        guard let parts = text?.split(separator: ":", maxSplits: 1).map(String.init), parts.count == 2 else { return nil }
        switch (parts[0], parts[1]) {
        case ("exercise", let name):
            guard let image = Constants.exerciseImageName(for: name) else { return nil }
            self = .exercise(image)
        case ("symbol", let name): self = .symbol(name)
        case ("drawing", "widget"): self = .widget
        case ("drawing", "group"): self = .group
        default: return nil
        }
    }
}

/// The picture on a soft tile, big beside a change or small in the list of versions.
struct WhatsNewTile: View {
    let picture: WhatsNewPicture?
    var isSmall = false

    enum Metrics {
        static let width: CGFloat = 124
        static let height: CGFloat = 128
        static let small: CGFloat = 52
        static let widget: CGFloat = 104
        static let face: CGFloat = 42
        static let bar: CGFloat = 16
        /// How far the group in the drawing has come.
        static let filled = 0.7
    }

    var body: some View {
        drawing
            .frame(width: isSmall ? Metrics.small : Metrics.width, height: isSmall ? Metrics.small : nil)
            .frame(minHeight: isSmall ? nil : Metrics.height, maxHeight: isSmall ? nil : .infinity)
            .background(.doneArea)
            .clipShape(.rect(cornerRadius: isSmall ? Radius.l : Radius.xl, style: .continuous))
            // A drawing, whatever the size of the words beside it.
            .dynamicTypeSize(.large)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var drawing: some View {
        switch picture ?? .symbol(Symbol.whatsNew) {
        case .exercise(let name): ExerciseArt(imageName: name).padding(Spacing.xs)
        case .symbol(let name): symbol(name)
        case .widget: if isSmall { food(.oats, Metrics.face) } else { widget }
        case .group: if isSmall { symbol(Symbol.friends) } else { group }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).plateFont(isSmall ? .title : .figureLarge).foregroundStyle(.inkPrimary)
    }

    private func food(_ food: FoodPicture, _ size: CGFloat) -> some View {
        Image(food.assetName).resizable().scaledToFit().frame(width: size, height: size)
    }

    private var widget: some View {
        VStack(spacing: 0) {
            HStack(spacing: -Spacing.s) {
                food(.oats, Metrics.face)
                food(.berries, Metrics.face)
            }
            .frame(maxHeight: .infinity)
            Text("Log")
                .plateFont(.noteStrong)
                .foregroundStyle(.onAction)
                .frame(maxWidth: .infinity, minHeight: Spacing.xxl)
                .background(.action, in: .capsule)
        }
        .padding(Spacing.s)
        .frame(width: Metrics.widget, height: Metrics.widget)
        .background(.surface, in: .rect(cornerRadius: Radius.xl, style: .continuous))
    }

    private var group: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: -Spacing.m) {
                ForEach(0..<3, id: \.self) { _ in
                    Image(systemName: Symbol.profile)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.inkPrimary)
                        .frame(width: Metrics.face, height: Metrics.face)
                        .background(.surface, in: .circle)
                        .padding(Spacing.xxs)
                        .background(.doneArea, in: .circle)
                }
            }
            ZStack {
                Capsule().fill(.surface)
                GrowBar(fraction: Metrics.filled, color: .doneMark, height: Metrics.bar)
            }
            .frame(width: Metrics.widget, height: Metrics.bar)
        }
    }
}

/// One of the three biggest changes: its picture, what it is, and a way to its screen.
struct WhatsNewCard: View {
    let change: WhatsNewChange
    let onOpen: (WhatsNewChange.Destination) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Beside the picture, the largest words would be a few letters a line.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
            : AnyLayout(HStackLayout(spacing: PlateMetrics.padding))
        layout {
            WhatsNewTile(picture: WhatsNewPicture(change.picture)).fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(verbatim: change.title.text).plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                    if let detail = change.detail {
                        Text(verbatim: detail.text).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if let destination = change.opens {
                    Button { onOpen(destination) } label: {
                        HStack(spacing: Spacing.xs) {
                            Text(destination.title)
                            Image(systemName: Symbol.forward).accessibilityHidden(true)
                        }
                        .plateFont(.detailStrong)
                        .frame(minHeight: PlateMetrics.target)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.platePress)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.trailing, Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.s)
        .plateSurface()
    }
}

extension WhatsNewChange.Destination {
    var title: LocalizedStringKey {
        switch self {
        case .addWidget: "How to Add It"
        case .social: "Open Social"
        }
    }
}

#Preview {
    VStack(spacing: PlateMetrics.gap) {
        WhatsNewPlate(summary: "A lighter day, and 2 more") { } onClose: { }
        ForEach((try? WhatsNewNotes.bundled())?.versions.first?.big ?? []) { change in
            WhatsNewCard(change: change) { _ in }
        }
    }
    .padding()
    .background(Color.canvas)
}
