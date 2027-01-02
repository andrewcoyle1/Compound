//
//  ProgramPieces.swift
//  Compound
//
//  What the Programs screens share: a name changed where it stands, a program's blocks in a row, and the way
//  back from something just saved.
//

import SwiftUI

/// The name at the top of a program or a block, with a pencil. A tap puts a field in its place. Leaving the
/// field saves the name, and an empty one keeps the old.
struct NameTitle: View {
    let name: String
    let subtitle: String
    @Binding var isEditing: Bool
    /// Explains the words under the name.
    var onInfo: (() -> Void)?
    let onRename: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if isEditing {
                NameField(name: name, font: .figureLarge, isEditing: $isEditing, onRename: onRename)
                    .padding(Spacing.m)
                    .plateSurface(isRinged: true, radius: PlateMetrics.keyRadius)
            } else {
                Button { isEditing = true } label: {
                    HStack(spacing: Spacing.s) {
                        Text(verbatim: name)
                            .plateFont(.figureLarge)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .multilineTextAlignment(.leading)
                        Image(systemName: Symbol.edit)
                            .plateFont(.detailStrong)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .frame(width: PlateMetrics.stepCircle, height: PlateMetrics.stepCircle)
                            .background(.quietFill, in: .circle)
                    }
                    .frame(minHeight: PlateMetrics.target)
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityHint("Renames it")
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("NameTitle.rename")
            }
            HStack(spacing: Spacing.xs) {
                Text(verbatim: subtitle).plateFont(.detail).foregroundStyle(.inkSecondary)
                if let onInfo {
                    Button("What these words mean", systemImage: Symbol.info, action: onInfo)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.inkSecondary)
                        .frame(minWidth: PlateMetrics.stepCircle, minHeight: PlateMetrics.stepCircle)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .reducedMotionAnimation(.plate, value: isEditing)
    }
}

/// The field a name is changed in. It takes the keyboard as it appears.
struct NameField: View {
    let name: String
    let font: PlateFont
    @Binding var isEditing: Bool
    let onRename: (String) -> Void

    @State private var draft = ""
    @State private var wasFocused = false
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Name", text: $draft, prompt: Text(verbatim: name))
            .plateFont(font)
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .focused($isFocused)
            .onSubmit(finish)
            .onAppear {
                draft = name
                isFocused = true
            }
            .onChange(of: isFocused) { _, isFocused in
                if isFocused { wasFocused = true } else if wasFocused { finish() }
            }
            // Something else took its place while it was open, such as the foot's Done.
            .onDisappear { commit() }
            .accessibilityIdentifier("NameField")
    }

    private func finish() {
        commit()
        isEditing = false
    }

    private func commit() {
        let new = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        // Leaving the field can end in here twice, and by then `name` is the new one.
        draft = ""
        guard !new.isEmpty, new != name else { return }
        onRename(new)
    }
}

/// The foot while a name is being typed: where else it will show, and the way out of the keyboard.
struct NamingFoot: View {
    /// The other programs with the same block.
    let others: [String]
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if !others.isEmpty {
                HStack(spacing: Spacing.m) {
                    Image(systemName: Symbol.superset).plateFont(.plateTitle).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Also in \(others.formatted(.list(type: .and)))").plateFont(.plateTitle)
                        Text("The new name shows there too.").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    // The keyboard leaves little height at the largest text sizes.
                    .minimumScaleFactor(0.6)
                }
                .accessibilityElement(children: .combine)
            }
            Button("Done", systemImage: Symbol.selected, action: onDone)
                .buttonStyle(.plateQuietWide)
                .accessibilityIdentifier("NamingFoot.done")
        }
    }
}

/// What was just saved and its Undo, beside the screen's main button.
struct ChangeFoot<Main: View>: View {
    let change: ProgramChange
    let onUndo: () -> Void
    @ViewBuilder var main: Main

    var body: some View {
        AdaptiveStack(spacing: Spacing.s) {
            Button(change.undoTitle, systemImage: Symbol.undo, action: onUndo)
                .buttonStyle(.plateQuietWide)
                .accessibilityIdentifier("ChangeFoot.undo")
            main
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// A program's blocks in a row, each as wide as its rounds: full when done, part full for the one under way.
struct BlockStrip: View {
    struct Item: Identifiable {
        let id: Int
        let name: String
        let rounds: Int
        let fraction: Double
        let isCurrent: Bool
    }

    let items: [Item]
    /// Names under the blocks. A small plate has no room for them.
    var showsNames = false

    var body: some View {
        ProportionalRow(spacing: Spacing.xs, weights: items.map { CGFloat($0.rounds) }) {
            ForEach(items) { block($0) }
        }
        .accessibilityHidden(true)
    }

    private func block(_ item: Item) -> some View {
        let shape = RoundedRectangle(cornerRadius: showsNames ? Radius.m : Radius.s, style: .continuous)
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.xxs) {
                if item.fraction >= 1 { Image(systemName: Symbol.selected) }
                Text(item.rounds, format: .number)
            }
            .plateFont(.figureMini)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: showsNames ? 40 : 30)
            .background {
                GeometryReader { space in
                    Rectangle().fill(.quietFill)
                    Rectangle().fill(.doneMark).frame(width: space.size.width * item.fraction)
                }
            }
            .clipShape(shape)
            .overlay { if item.isCurrent { shape.strokeBorder(.tint, lineWidth: PlateMetrics.ring) } }
            if showsNames {
                Text(verbatim: item.name)
                    .plateFont(.note)
                    .foregroundStyle(item.isCurrent ? .inkPrimary : .inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
    }
}

/// Shares a width out by weight, and no one gets too little to hold a figure.
private struct ProportionalRow: Layout {
    let spacing: CGFloat
    let weights: [CGFloat]

    private static let least: CGFloat = 26

    private func widths(in width: CGFloat) -> [CGFloat] {
        let room = max(0, width - spacing * CGFloat(max(weights.count - 1, 0)))
        let least = min(Self.least, room / CGFloat(max(weights.count, 1)))
        let spare = room - least * CGFloat(weights.count)
        let total = max(weights.reduce(0, +), 1)
        return weights.map { least + spare * $0 / total }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 300, height: 0)).width
        let height = zip(subviews, widths(in: width)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var left = bounds.minX
        for (subview, width) in zip(subviews, widths(in: bounds.width)) {
            subview.place(at: CGPoint(x: left, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            left += width + spacing
        }
    }
}

/// The dashed place for one more, across the page.
struct AddRow: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                Image(systemName: Symbol.add)
                Text(verbatim: title)
            }
            .plateFont(.plateTitle)
            .foregroundStyle(.inkSecondary)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
    }
}

/// A way to another page, half as wide as the screen and one line high.
struct WideLink: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: symbol).accessibilityHidden(true)
                Text(verbatim: title).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .plateFont(.plateTitle)
            .padding(.horizontal, PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }
}

/// A list's own page, for the blocks that don't fit on the one before.
struct BlocksPage<Plate: View>: View {
    let shelf: BlockShelf
    let blocks: [Mesocycle]
    @ViewBuilder let plate: (Mesocycle) -> Plate

    var body: some View {
        PlanPage(
            title: shelf == .readyMade ? String(localized: "Ready Made") : String(localized: "Your Blocks"),
            subtitle: String(localized: "\(blocks.count) blocks")
        ) {
            PlateGrid { ForEach(blocks) { plate($0) } }
        }
    }
}

enum BlockShelf { case readyMade, yours }

extension Mesocycle {
    /// "3 workouts"
    var workoutsText: String { String(localized: "\(workoutTemplates.count { !$0.exercises.isEmpty }) workouts") }
    var roundsText: String { String(localized: "\(max(numMicrocycles, 1)) rounds") }

    /// One drawing from each workout, so that they say more than its first day.
    var pictures: [ExercisePicture] { ExercisePicture.few(of: workoutTemplates.compactMap(\.exercises.first).map(\.exercise)) }
}

extension GlobalRouter {
    /// The only place the textbook words are used.
    func showProgramWords() {
        showSimpleAlert(
            title: String(localized: "Programs, Blocks and Rounds"),
            subtitle: String(localized: "A program is its blocks, one after another: a macrocycle. A block is a few weeks of the same workouts: a mesocycle. A round is each workout of the block once: a microcycle.")
        )
    }
}

extension WorkoutTemplateDetailDelegate {
    /// The next workout of the block under way, ready to start.
    init?(nextIn run: MesocycleSchedule.Run?, sessions: [WorkoutSessionModel], ask: LighterAsk?, onStart: @escaping @Sendable () -> Void) {
        guard let run, let next = MesocycleSchedule.progress(of: run, sessions: sessions).next else { return nil }
        let round = next.cycleIndex + 1
        self.init(
            workoutTemplate: next.dayPlan,
            mesocycleId: run.mesocycle.id,
            onStartWorkoutPressed: onStart,
            lightDay: LightDay(templateId: next.dayPlan.id, round: round, mesocycle: run.mesocycle, ask: ask, now: Date()),
            microcycleIndex: round,
            periodisationPhase: PeriodisationPhase(round: round, of: run.mesocycle)
        )
    }
}
