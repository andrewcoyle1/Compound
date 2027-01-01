//
//  GymKitPieces.swift
//  Compound
//
//  What the pages for a gym's equipment share: a tile that is here or isn't, the page of one thing's
//  weights, and the sheet that adds another.
//

import SwiftUI

/// Something a gym has or hasn't: a tap changes which. Black ring and check when it is here.
struct KitTile<Extra: View>: View {
    let title: String
    var detail: String?
    var colour: Color?
    var imageName: String?
    var hasArt = false
    @Binding var isHere: Bool
    /// What else can be done to it, under the tile's words.
    @ViewBuilder let extra: Extra

    private static var art: CGFloat { 72 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Button { isHere.toggle() } label: { words }
                .buttonStyle(.platePress)
                .sensoryFeedback(.selection, trigger: isHere)
                .accessibilityRepresentation {
                    Toggle(isOn: $isHere) {
                        Text(verbatim: title)
                        if let detail { Text(verbatim: detail) }
                    }
                }
            extra
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface(isRinged: isHere)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if hasArt {
                ExerciseArtSpace(imageName: imageName).frame(maxWidth: .infinity).frame(height: Self.art)
            }
            HStack(alignment: .top, spacing: Spacing.xs) {
                if let colour {
                    // The ring is for a black band on a black plate.
                    Circle().fill(colour).strokeBorder(.inkSecondary, lineWidth: 1).frame(width: PlateMetrics.check, height: PlateMetrics.check).accessibilityHidden(true)
                }
                // Level with its neighbors when there is a picture over it.
                Text(verbatim: title)
                    .plateFont(hasArt ? .noteStrong : .figureMini)
                    .lineLimit(2, reservesSpace: hasArt)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: isHere ? Symbol.selected : Symbol.notDone)
                    .plateFont(.noteStrong)
                    .foregroundStyle(isHere ? Color.inkPrimary : .inkSecondary)
            }
            if let detail, hasArt || !detail.isEmpty {
                Text(verbatim: detail)
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(2, reservesSpace: hasArt)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .opacity(isHere ? 1 : PlateMetrics.leftOut)
        .contentShape(.rect)
    }
}

extension KitTile where Extra == EmptyView {
    init(title: String, detail: String? = nil, colour: Color? = nil, isHere: Binding<Bool>) {
        self.init(title: title, detail: detail, colour: colour, isHere: isHere) { EmptyView() }
    }
}

/// One thing's weights in one unit, each here or not.
struct KitWeightsPage<Before: View, Tile: View, After: View>: View {
    let title: String
    @Binding var unit: ExerciseWeightUnit
    /// The weights in this unit, lightest first.
    let ids: [String]
    var columns = 2
    let addTitle: String
    let onAdd: () -> Void
    let onDelete: (Int) -> Void
    @ViewBuilder let before: Before
    @ViewBuilder let tile: (String) -> Tile
    @ViewBuilder let after: After

    var body: some View {
        PlanPage(title: title, subtitle: String(localized: "what's here")) {
            before
            SegmentPills(options: ExerciseWeightUnit.allCases, selection: $unit) { $0.abbreviation }
            if ids.isEmpty {
                EmptyPlate(
                    title: String(localized: "No \(unit.displayName) weights"),
                    detail: String(localized: "There are no weights for the selected unit."),
                    scene: .bar
                )
            } else {
                Text("Tap one to say whether it's here. Hold it to delete it.").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            PlateGrid(columns: columns) {
                ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                    tile(id)
                        .contextMenu {
                            Button("Delete", systemImage: Symbol.delete, role: .destructive) { onDelete(index) }
                        }
                }
            }
            after
        }
        .footActions(foldsBesideTab: true) {
            Button(addTitle, systemImage: Symbol.add, action: onAdd).buttonStyle(.platePrimaryWide)
        }
    }
}

/// The sheet that adds a weight: what it is, and why it can't be added yet.
struct KitAddSheet<Fields: View>: View {
    var title = String(localized: "Add")
    let detail: String
    /// Why it can't be added; nil when it can.
    let message: String?
    var detents: Set<PresentationDetent> = [.medium, .large]
    let onClose: () -> Void
    let onSave: () -> Void
    @ViewBuilder let fields: Fields

    var body: some View {
        SheetFrame(detents: detents) {
            SheetTitle(title: title, detail: detail)
            fields
            if let message { InlineMessage(.info, message) }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close, action: onClose)
            }
        }
        .footActions {
            Button("Add", systemImage: Symbol.add, action: onSave)
                .buttonStyle(.platePrimaryWide)
                .disabled(message != nil)
        }
    }
}

extension Binding where Value == Double {
    /// For a field that shows its prompt at nothing.
    @MainActor
    var blankAtZero: Binding<Double?> {
        Binding<Double?>(
            get: { wrappedValue == 0 ? nil : wrappedValue },
            set: { wrappedValue = $0 ?? 0 }
        )
    }
}

#Preview {
    @Previewable @State var isHere = true
    HStack {
        KitTile(title: "10 kg", isHere: $isHere)
        KitTile(title: "12.5 kg", colour: .blue, isHere: $isHere)
    }
    .padding()
    .background(Color.canvas)
}
