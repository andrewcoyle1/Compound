//
//  PlateCard.swift
//  Compound
//
//  The cards everything sits on. `Plate` is already a weight plate in the plate calculator, so the
//  base card is `PlateCard`.
//

import SwiftUI

// MARK: - Surface

/// What a plate is drawn on.
enum PlateSurface: Equatable {
    /// White in light, dark gray in dark.
    case surface
    /// The screen's gray, for a plate that is itself on a stage.
    case canvas
    /// A metric's color, for a figure that is that metric. Never to decorate.
    case hue(Color)
    /// Something done, or from last time: soft orange.
    case done
    /// The picked one of a few: black in light, white in dark.
    case picked
    /// Dashed: not there yet. Never something that exists.
    case missing

    var ink: Color {
        switch self {
        case .surface, .canvas, .done, .missing: return .inkPrimary
        case .hue(let color): return color == Color.Metric.muscleGroups ? .onMuscle : .onMetric
        case .picked: return .onAccent
        }
    }

    var softInk: Color {
        switch self {
        case .surface, .canvas, .missing: return .inkSecondary
        case .hue, .done: return ink.opacity(0.75)
        case .picked: return ink.opacity(0.7)
        }
    }
}

extension View {
    /// A plate's background, corners and tap shape. `isRinged` marks the one being edited.
    func plateSurface(_ surface: PlateSurface = .surface, isRinged: Bool = false, radius: CGFloat = Radius.xl) -> some View {
        modifier(PlateSurfaceModifier(surface: surface, isRinged: isRinged, radius: radius))
    }
}

private struct PlateSurfaceModifier: ViewModifier {
    let surface: PlateSurface
    let isRinged: Bool
    let radius: CGFloat

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(surface.ink)
            .background { fill }
            .overlay {
                if isRinged { shape.strokeBorder(.tint, lineWidth: PlateMetrics.ring) }
            }
            .clipShape(shape)
            .contentShape(shape)
            .contentShape(.contextMenuPreview, shape)
            .reducedMotionAnimation(.plate, value: surface)
            .reducedMotionAnimation(.plate, value: isRinged)
    }

    @ViewBuilder
    private var fill: some View {
        switch surface {
        case .surface: shape.fill(Color.surface)
        case .canvas: shape.fill(Color.canvas)
        case .hue(let color): shape.fill(color)
        case .done: shape.fill(Color.doneArea)
        case .picked: shape.fill(.tint)
        case .missing: DashedOutline(radius: radius)
        }
    }
}

struct DashedOutline: View {
    var radius: CGFloat = Radius.xl

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.dash, dash: PlateMetrics.dashPattern))
    }
}

// MARK: - Plate

/// A name, one big figure and what it means, two across. The whole plate is one button and opens its
/// own screen by growing into it; only the ⓘ takes a tap of its own.
///
/// `chart` is drawn at the plate's foot, to its edges.
struct PlateCard<Chart: View>: View {
    let title: String
    var figure: String?
    var unit: String?
    /// What the figure means: "0.4 kg down this week", not "−0.4".
    var detail: String?
    var method: MethodInfo?
    var surface: PlateSurface = .surface
    /// The id its screen opens out of, with `opensFromPlate(_:in:)`.
    var zoomID: String?
    var action: (() -> Void)?
    @ViewBuilder var chart: Chart

    var body: some View {
        // The ⓘ is laid over the button rather than in it: a button inside a button never gets its tap.
        plate
            .overlay(alignment: .topTrailing) {
                if let method {
                    MethodInfoButton(method, color: surface.softInk)
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                }
            }
    }

    @ViewBuilder
    private var plate: some View {
        if let action {
            Button(action: action) { face }
                .buttonStyle(.platePress)
                .plateZoomSource(zoomID)
        } else {
            face.accessibilityElement(children: .combine)
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title)
                    .plateFont(.plateTitle)
                    // One long word gets smaller rather than breaking in two.
                    .lineLimit(title.contains(" ") ? 2 : 1)
                    .minimumScaleFactor(0.7)
                    .padding(.trailing, method == nil ? 0 : Spacing.xl)
                if let figure {
                    Figure(figure, unit: unit, unitColor: surface.softInk)
                }
                if let detail {
                    Text(verbatim: detail)
                        .plateFont(.note)
                        .foregroundStyle(surface.softInk)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(PlateMetrics.padding)
            Spacer(minLength: 0)
            chart
        }
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface(surface)
    }
}

extension PlateCard where Chart == EmptyView {
    init(
        title: String,
        figure: String? = nil,
        unit: String? = nil,
        detail: String? = nil,
        method: MethodInfo? = nil,
        surface: PlateSurface = .surface,
        zoomID: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.init(
            title: title,
            figure: figure,
            unit: unit,
            detail: detail,
            method: method,
            surface: surface,
            zoomID: zoomID,
            action: action
        ) { EmptyView() }
    }
}

// MARK: - Add

/// A dashed outline the size of a plate: something that is not there yet. Always the last in its grid.
struct AddPlate: View {
    let title: String
    /// What it would come to, when that is known.
    var figure: String?
    var unit: String?
    var detail: String?
    var symbol: String = Symbol.add
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                if let figure {
                    Figure(figure, unit: unit, font: .figure).foregroundStyle(.inkSecondary)
                }
                if let detail {
                    Text(verbatim: detail)
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .plateLines(3)
                }
                Spacer(minLength: Spacing.s)
                Image(systemName: symbol)
                    .plateFont(.title)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    .background(.quietFill, in: .circle)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
    }
}

/// The space something just deleted has left, to put it back from.
struct PutBackPlate: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(verbatim: name).plateFont(.plateTitle).strikethrough().foregroundStyle(.inkSecondary)
                Spacer(minLength: 0)
                Label("Put It Back", systemImage: Symbol.undo).plateFont(.plateTitle)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Put back \(name)")
        .accessibilityAddTraits(.isButton)
    }
}

/// A plate that was dashed until now: what is logged fills it from the corner where its + was, with a
/// success tap. `isFilled` false draws the dashed one.
struct PouringPlate<Filled: View, Missing: View>: View {
    let isFilled: Bool
    @ViewBuilder var filled: Filled
    @ViewBuilder var missing: Missing

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: Double

    init(isFilled: Bool, @ViewBuilder filled: () -> Filled, @ViewBuilder missing: () -> Missing) {
        self.isFilled = isFilled
        self.filled = filled()
        self.missing = missing()
        _progress = State(initialValue: isFilled ? 1 : 0)
    }

    var body: some View {
        ZStack {
            missing
                .opacity(isFilled ? 1 - progress : 1)
                .allowsHitTesting(!isFilled)
                .accessibilityHidden(isFilled)
            if isFilled {
                filled
                    .clipShape(PourShape(progress: reduceMotion ? 1 : progress))
                    .opacity(reduceMotion ? progress : 1)
                    .transition(.identity)
            }
        }
        .onChange(of: isFilled) {
            withReducedMotionAnimation(.pour) { progress = isFilled ? 1 : 0 }
        }
        .sensoryFeedback(.success, trigger: isFilled) { _, isFilled in isFilled }
    }
}

// MARK: - Choices

/// One of a few choices, each a plate. The picked one turns black, so it needs no check. Two to six of
/// them: more than that is a search.
struct ChoicePlate: View {
    let title: String
    var detail: String?
    var symbol: String?
    var isOnStage = false
    let isPicked: Bool
    let action: () -> Void

    private var surface: PlateSurface {
        if isPicked { return .picked }
        return isOnStage ? .canvas : .surface
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if let symbol {
                    Image(systemName: symbol)
                        .plateFont(.title)
                        .padding(.bottom, Spacing.xs)
                }
                Text(verbatim: title).plateFont(.plateTitle)
                if let detail {
                    Text(verbatim: detail).plateFont(.note).foregroundStyle(surface.softInk)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isPicked) { _, isPicked in isPicked }
    }
}

/// A setting that is on or off, with what it changes. On is black and says "On", so the color is never
/// the only sign. It takes effect at once.
struct SwitchPlate: View {
    let title: String
    /// What happens when it is on, not how it works.
    let detail: String
    @Binding var isOn: Bool

    private var surface: PlateSurface { isOn ? .picked : .surface }

    var body: some View {
        Button { isOn.toggle() } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.note).foregroundStyle(surface.softInk)
                Spacer(minLength: Spacing.s)
                Text(isOn ? "On" : "Off").plateFont(.figureSmall)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityRepresentation {
            Toggle(isOn: $isOn) {
                Text(verbatim: title)
                Text(verbatim: detail)
            }
        }
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// One of several things that can be left out, such as a food found in a photo. Left out, it fades and
/// stays where it was, so that it can come back.
struct FoodPlate: View {
    let name: String
    let amount: String
    let figure: String
    var unit: String?
    @Binding var isIncluded: Bool

    var body: some View {
        Button { isIncluded.toggle() } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(alignment: .top, spacing: Spacing.s) {
                    Text(verbatim: name).plateFont(.plateTitle).plateLines(2)
                    Spacer(minLength: 0)
                    Image(systemName: isIncluded ? Symbol.success : Symbol.notDone)
                        .plateFont(.title)
                        .foregroundStyle(isIncluded ? Color.accentColor : .inkTertiary)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(verbatim: amount).plateFont(.note).foregroundStyle(.inkSecondary)
                Spacer(minLength: Spacing.s)
                Figure(figure, unit: unit, font: .figure)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
            .opacity(isIncluded ? 1 : PlateMetrics.leftOut)
            .reducedMotionAnimation(.plate, value: isIncluded)
        }
        .buttonStyle(.platePress)
        .accessibilityRepresentation {
            Toggle(isOn: $isIncluded) {
                Text(verbatim: name)
                Text(verbatim: [amount, [figure, unit].compactMap { $0 }.joined(separator: " ")].joined(separator: ", "))
            }
        }
        .sensoryFeedback(.selection, trigger: isIncluded)
    }
}

/// A food with its amount, and a step either way. A tap on the amount opens the ruler at the foot, and
/// `isEditing` rings the plate while it is there.
struct StepperPlate: View {
    let name: String
    let amount: String
    let figure: String
    var unit: String?
    var isEditing = false
    let onDecrease: () -> Void
    let onIncrease: () -> Void
    let onAmountPressed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Button(action: onAmountPressed) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: name).plateFont(.plateTitle).plateLines(2)
                    Figure(figure, unit: unit, font: .figure)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Spacer(minLength: Spacing.s)
            HStack(spacing: 0) {
                step(Symbol.decrease, action: onDecrease)
                Button(action: onAmountPressed) {
                    Text(verbatim: amount)
                        .plateFont(.figureMini)
                        .contentTransition(.numericText())
                        .reducedMotionAnimation(.plate, value: amount)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                step(Symbol.add, action: onIncrease)
            }
            // The circles are smaller than what they answer to.
            .padding(.horizontal, (PlateMetrics.stepCircle - PlateMetrics.target) / 2)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface(isRinged: isEditing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: [amount, [figure, unit].compactMap { $0 }.joined(separator: " ")].joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onAmountPressed)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onIncrease()
            case .decrement: onDecrease()
            @unknown default: break
            }
        }
        .sensoryFeedback(.selection, trigger: amount)
    }

    private func step(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .plateFont(.detailStrong)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: PlateMetrics.stepCircle, height: PlateMetrics.stepCircle)
                .background(.quietFill, in: .circle)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.platePress)
    }
}

// MARK: - Links and notes

/// A small plate that only goes somewhere, four across: a symbol and one word. If it has a figure, it
/// is a `PlateCard`.
struct LinkPlate: View {
    let title: String
    let symbol: String
    var zoomID: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.s) {
                Image(systemName: symbol)
                    .plateFont(.title)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(height: PlateMetrics.check)
                Text(verbatim: title)
                    .plateFont(.noteStrong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, PlateMetrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .plateZoomSource(zoomID)
    }
}

/// Words a person wrote. Last time's is soft orange, so that it is read before the first set.
struct NotePlate: View {
    let text: String
    /// When it was written, and how long it stays: "stays with the exercise".
    let detail: String
    var isFromLastTime = false
    var isEditing = false
    var action: (() -> Void)?

    private var surface: PlateSurface { isFromLastTime ? .done : .surface }

    var body: some View {
        if let action {
            Button(action: action) { face }.buttonStyle(.platePress)
        } else {
            face.accessibilityElement(children: .combine)
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: text).plateFont(.plateTitle)
            Text(verbatim: detail).plateFont(.note).foregroundStyle(surface.softInk)
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface(surface, isRinged: isEditing)
    }
}
