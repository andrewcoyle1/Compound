//
//  SetStrip.swift
//  Compound
//
//  Every set of the exercise, across the top. Orange is done, black is now, and a tap opens one to change
//  it. Holding one offers to delete it, or to say it wasn't done. More than five scroll.
//

import SwiftUI

struct SetStrip: View {
    let tiles: [SetTile]
    /// A set just deleted, which a tap puts back.
    let removedName: String?
    let onTile: (SetTile) -> Void
    let onNotDone: (SetTile) -> Void
    let onDelete: (SetTile) -> Void
    let onPutBack: () -> Void
    let onAdd: () -> Void

    private static let height: CGFloat = 66
    private static let narrow: CGFloat = 58
    private static let collar = CGSize(width: 6, height: 34)

    private var scrolls: Bool { tiles.count > ActiveWorkout.tilesThatFit }

    var body: some View {
        Group {
            if scrolls {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) { row }
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                        .onAppear { proxy.scrollTo(nowId, anchor: .center) }
                        .onChange(of: nowId) { _, id in
                            withReducedMotionAnimation(.plate) { proxy.scrollTo(id, anchor: .center) }
                        }
                }
            } else {
                row
            }
        }
        // A tile has room for a figure and its unit, and no more. The largest text has the header's
        // name card in its place.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .reducedMotionAnimation(.plate, value: tiles)
    }

    /// A collar holds the plates on once every set is done.
    private var isExerciseDone: Bool { !tiles.isEmpty && tiles.allSatisfy { $0.state == .done } }

    private var nowId: String? { tiles.first { $0.state == .now }?.id }

    private var row: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(tiles) { tile in
                Button { onTile(tile) } label: { face(of: tile) }
                    .buttonStyle(.platePress)
                    .contextMenu { menu(for: tile) }
                    .pops(when: tile.state == .done)
                    .padding(.leading, tile.joinsPrevious ? -Spacing.xs : 0)
                    .accessibilityLabel(Text(verbatim: tile.spoken))
                    .accessibilityHint(Text("Opens it to change"))
                    .accessibilityAddTraits(tile.state == .now ? .isSelected : [])
                    .id(tile.id)
            }
            if isExerciseDone {
                Capsule()
                    .fill(.inkSecondary)
                    .frame(width: Self.collar.width, height: Self.collar.height)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .accessibilityHidden(true)
            }
            if let removedName {
                Button(action: onPutBack) {
                    VStack(spacing: 0) {
                        Text(verbatim: removedName).plateFont(.noteStrong).strikethrough()
                        Text("Put Back").plateFont(.noteStrong)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, Spacing.s)
                    .frame(minWidth: Self.narrow, maxWidth: scrolls ? nil : .infinity, minHeight: Self.height)
                    .foregroundStyle(.inkSecondary)
                    .background { DashedOutline(radius: PlateMetrics.keyRadius) }
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text("Put back \(removedName)"))
            }
            Button(action: onAdd) {
                Image(systemName: Symbol.add)
                    .plateFont(.action)
                    .frame(width: PlateMetrics.target)
                    .frame(minHeight: Self.height)
                    .foregroundStyle(.inkPrimary)
                    .background { DashedOutline(radius: PlateMetrics.keyRadius) }
                    .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityLabel("Add a set")
            .accessibilityIdentifier("WorkoutTracker.addSet")
        }
    }

    @ViewBuilder
    private func menu(for tile: SetTile) -> some View {
        if tile.isLogged {
            Button("Not Done Yet", systemImage: Symbol.undo) { onNotDone(tile) }
        }
        Button("Delete This Set", systemImage: Symbol.delete, role: .destructive) { onDelete(tile) }
    }

    private func face(of tile: SetTile) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners(of: tile), style: .continuous)
        return VStack(spacing: 0) {
            if tile.state == .now {
                Text(verbatim: tile.label ?? tile.figure ?? "").plateFont(.figure)
            } else {
                if let label = tile.label { Text(verbatim: label).plateFont(.noteStrong) }
                Text(verbatim: tile.figure ?? "?").plateFont(.figureSmall)
                if let detail = tile.detail { Text(verbatim: detail).plateFont(.noteStrong) }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, Spacing.xs)
        .frame(minWidth: scrolls ? Self.narrow : nil, maxWidth: scrolls ? nil : .infinity, minHeight: Self.height)
        .foregroundStyle(ink(of: tile))
        .background(fill(of: tile), in: shape)
        .contentShape(shape)
        .contentShape(.contextMenuPreview, shape)
    }

    private func corners(of tile: SetTile) -> RectangleCornerRadii {
        let radius = PlateMetrics.keyRadius
        let index = tiles.firstIndex { $0.id == tile.id } ?? 0
        let joinsNext = index + 1 < tiles.count && tiles[index + 1].joinsPrevious
        let left = tile.joinsPrevious ? 0 : radius
        let right = joinsNext ? 0 : radius
        return RectangleCornerRadii(topLeading: left, bottomLeading: left, bottomTrailing: right, topTrailing: right)
    }

    private func fill(of tile: SetTile) -> Color {
        switch tile.state {
        case .now: .accentColor
        case .done: tile.isWarmup ? .quietFill : .doneArea
        case .upcoming: .surface
        }
    }

    private func ink(of tile: SetTile) -> Color {
        switch tile.state {
        case .now: .onAccent
        case .done: tile.isWarmup ? .inkSecondary : .inkPrimary
        case .upcoming: .inkSecondary
        }
    }
}

#Preview("Sets") {
    SetStrip(
        tiles: [
            SetTile(id: "w", exerciseId: "e", label: "W", figure: "10", detail: "30 kg", state: .done, isWarmup: true, joinsPrevious: false, spoken: ""),
            SetTile(id: "1", exerciseId: "e", label: "1", figure: "11", detail: "60 kg", state: .done, isWarmup: false, joinsPrevious: false, spoken: ""),
            SetTile(id: "2", exerciseId: "e", label: "2", figure: "10", detail: "60 kg", state: .now, isWarmup: false, joinsPrevious: false, spoken: ""),
            SetTile(id: "3", exerciseId: "e", label: "3", figure: "10", detail: "60 kg", state: .upcoming, isWarmup: false, joinsPrevious: false, spoken: "")
        ],
        removedName: nil, onTile: { _ in }, onNotDone: { _ in }, onDelete: { _ in }, onPutBack: { }, onAdd: { }
    )
    .padding()
    .background(Color.canvas)
}
