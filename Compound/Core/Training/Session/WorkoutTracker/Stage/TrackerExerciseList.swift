//
//  TrackerExerciseList.swift
//  Compound
//
//  Every exercise of the workout: a tap does one now, and holding one moves it, by dragging it onto
//  another's place or from its menu.
//

import SwiftUI

struct TrackerExerciseList: View {
    let items: [Item]
    let nowId: String?
    let canDoLater: Bool
    let onOpen: (String) -> Void
    let onDoLater: () -> Void
    let onSwap: () -> Void
    let onMove: (Item, Move) -> Void
    let onDrop: (_ id: String, _ target: Item) -> Void
    let onDelete: (String) -> Void
    let onAdd: () -> Void

    struct Item: Identifiable, Equatable {
        let id: String
        let name: String
        let imageName: String?
        let figure: String
        let sets: Int
        let logged: Int
        /// "A", "B" in a superset.
        let letter: String?
        /// Its place in the workout, a superset counting as one.
        let block: Int
        let blocks: Int

        var isDone: Bool { sets > 0 && logged >= sets }
    }

    enum Move {
        case next
        case earlier
        case later
        case last
    }

    /// The one a drag is over.
    @State private var targetId: String?

    var body: some View {
        VStack(spacing: Spacing.s) {
            if let now = items.first(where: { $0.id == nowId }) {
                moving(nowCard(now), now)
                HStack(spacing: Spacing.s) {
                    if canDoLater {
                        Button("Do It Later", systemImage: Symbol.doLater, action: onDoLater)
                    }
                    Button("Swap", systemImage: Symbol.swap, action: onSwap)
                }
                .buttonStyle(PlateCanvasStyle())
            }
            PlateGrid {
                ForEach(items.filter { $0.id != nowId }) { item in moving(card(item), item) }
            }
            Button(action: onAdd) {
                VStack(spacing: Spacing.xs) {
                    Image(systemName: Symbol.add)
                    Text("Add Exercise")
                }
                .plateFont(.action)
                .frame(maxWidth: .infinity, minHeight: 64)
                .plateSurface(.missing)
            }
            .buttonStyle(.platePress)
            .accessibilityIdentifier("WorkoutTracker.addExercise")
        }
        .reducedMotionAnimation(.plate, value: items)
    }

    private func moving(_ card: some View, _ item: Item) -> some View {
        card
            .overlay {
                if targetId == item.id {
                    RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(Color.inkPrimary, lineWidth: 2)
                }
            }
            .draggable(item.id)
            .dropDestination(for: String.self) { ids, _ in
                guard let id = ids.first, id != item.id, items.contains(where: { $0.id == id }) else { return false }
                onDrop(id, item)
                return true
            } isTargeted: { isOver in
                if isOver { targetId = item.id } else if targetId == item.id { targetId = nil }
            }
    }

    private func nowCard(_ item: Item) -> some View {
        Button { onOpen(item.id) } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Now").plateFont(.detailStrong)
                    Text(verbatim: item.name).plateFont(.title).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    progress(item, track: Color.onAccent.opacity(0.3))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ExerciseArt(imageName: item.imageName)
                    .padding(Spacing.xs)
                    .frame(width: 100, height: 100)
                    // The drawing is black and gray, so it keeps a light plate on black.
                    .background(Color.surface, in: .rect(cornerRadius: PlateMetrics.keyRadius, style: .continuous))
            }
            .padding(PlateMetrics.padding)
            .plateSurface(.picked)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Now: \(item.name)"))
        .accessibilityValue(value(of: item))
        .accessibilityAddTraits([.isButton, .isSelected])
        .contextMenu { menu(for: item) }
    }

    private func card(_ item: Item) -> some View {
        Button { onOpen(item.id) } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(alignment: .top) {
                    ExerciseArt(imageName: item.imageName).frame(width: 60, height: 60)
                    Spacer(minLength: 0)
                    if item.isDone {
                        Image(systemName: Symbol.selected).plateFont(.action)
                    } else if let letter = item.letter {
                        Text(verbatim: letter).plateFont(.plateTitle).foregroundStyle(.inkSecondary)
                    }
                }
                Spacer(minLength: 0)
                Text(verbatim: item.name).plateFont(.plateTitle).lineLimit(2).multilineTextAlignment(.leading)
                progress(item, track: .inkQuaternary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(PlateMetrics.padding)
            .plateSurface(item.isDone ? .done : .surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: item.name))
        .accessibilityValue(value(of: item))
        .accessibilityHint("Opens it")
        .accessibilityAddTraits(.isButton)
        .contextMenu { menu(for: item) }
    }

    private func value(of item: Item) -> Text { Text("\(item.logged) of \(item.sets) sets done") }

    /// A pip a set, or the count when there are too many to see at a glance.
    private func progress(_ item: Item, track: Color) -> some View {
        HStack(spacing: Spacing.s) {
            if item.sets <= 5 {
                HStack(spacing: Spacing.xs) {
                    ForEach(0..<item.sets, id: \.self) { index in
                        Capsule()
                            .fill(index < item.logged ? Color.doneMark : track)
                            .frame(maxWidth: 22, minHeight: PlateMetrics.bar, maxHeight: PlateMetrics.bar)
                    }
                }
            } else {
                Text("\(item.logged) of \(item.sets)").plateFont(.detailStrong)
            }
            Text(verbatim: item.figure).plateFont(.detailStrong).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder
    private func menu(for item: Item) -> some View {
        if item.id != nowId, !item.isDone {
            Button("Do Next", systemImage: Symbol.doNext) { onMove(item, .next) }
        }
        if item.block > 0 {
            Button("Move Earlier", systemImage: Symbol.moveEarlier) { onMove(item, .earlier) }
        }
        if item.block < item.blocks - 1 {
            Button("Move Later", systemImage: Symbol.moveLater) { onMove(item, .later) }
            Button("Do It Last", systemImage: Symbol.doLater) { onMove(item, .last) }
        }
        Divider()
        Button("Delete Exercise", systemImage: Symbol.delete, role: .destructive) { onDelete(item.id) }
    }
}

/// White on the canvas, over or beside the orange button.
struct PlateCanvasStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .plateFont(.action)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(configuration.role == .destructive ? Color.danger : .inkPrimary)
            .padding(.horizontal, Spacing.m)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionStage)
            .background(Color.surface, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

#Preview("All exercises") {
    let item = { (id: String, name: String, logged: Int) in
        TrackerExerciseList.Item(id: id, name: name, imageName: nil, figure: "55 kg × 10", sets: 3, logged: logged, letter: nil, block: 1, blocks: 4)
    }
    ScrollView {
        TrackerExerciseList(
            items: [item("a", "T-Bar Row", 1), item("b", "Lat Pulldown", 0), item("c", "Seated Row", 3), item("d", "Preacher Curl", 0)],
            nowId: "a", canDoLater: true,
            onOpen: { _ in }, onDoLater: { }, onSwap: { }, onMove: { _, _ in }, onDrop: { _, _ in }, onDelete: { _ in }, onAdd: { }
        )
        .padding()
    }
    .background(Color.canvas)
}
