//
//  PlateRows.swift
//  Compound
//
//  A plate of short rows, a line between each: names and their figures, or fields to fill. For what is too
//  many, or says too little, to give each its own plate.
//

import SwiftUI

extension View {
    /// A row's leading symbol, in a column as wide as every other row's. It grows with the words.
    func symbolColumn() -> some View {
        modifier(SymbolColumn())
    }
}

private struct SymbolColumn: ViewModifier {
    @ScaledMetric(relativeTo: .headline) private var width = ControlSize.icon

    func body(content: Content) -> some View {
        content.frame(width: width)
    }
}

/// What the rows are of, over the plate they share.
struct PlateRows<Content: View>: View {
    var title: String?
    var note: String?
    var method: MethodInfo?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if let title {
                HStack {
                    Text(verbatim: title).plateFont(.title).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.s)
                    if let method { MethodInfoButton(method, color: .inkSecondary) }
                }
                .padding(.top, Spacing.s)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        row
                    }
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.xs)
            .plateSurface()
            if let note { Text(verbatim: note).plateFont(.note).foregroundStyle(.inkSecondary) }
        }
    }
}

/// A name and its figure, only to read.
struct ValueRow: View {
    let name: String
    var detail: String?
    let value: String

    var body: some View {
        AdaptiveStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).plateFont(.body)
                if let detail { Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: value).plateFont(.figureMini).foregroundStyle(.inkSecondary)
        }
        .padding(.vertical, Spacing.s)
        .frame(minHeight: PlateMetrics.target)
        .accessibilityElement(children: .combine)
    }
}

/// A row that is one button: it opens something, or picks it. A picked one has a check.
struct TapRow: View {
    let title: String
    var detail: String?
    var value: String?
    var symbol: String?
    /// Nil where the row opens something rather than picks it.
    var isPicked: Bool?
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: Spacing.m) {
                if let symbol {
                    Image(systemName: symbol)
                        .plateFont(.plateTitle)
                        .symbolColumn()
                        .accessibilityHidden(true)
                }
                AdaptiveStack(spacing: Spacing.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: title).plateFont(.plateTitle)
                        if let detail { Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary) }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let value { Text(verbatim: value).plateFont(.figureMini).foregroundStyle(.inkSecondary) }
                }
                mark
            }
            .foregroundStyle(role == .destructive ? Color.danger : .inkPrimary)
            .padding(.vertical, Spacing.s)
            .frame(minHeight: PlateMetrics.action)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked == true ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(.selection, trigger: isPicked) { _, isPicked in isPicked == true }
    }

    @ViewBuilder
    private var mark: some View {
        if let isPicked {
            Image(systemName: isPicked ? Symbol.success : Symbol.notDone)
                .plateFont(.plateTitle)
                .foregroundStyle(isPicked ? .inkPrimary : .inkTertiary)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
        } else if role != .destructive {
            Image(systemName: "chevron.forward")
                .plateFont(.noteStrong)
                .foregroundStyle(.inkTertiary)
                .accessibilityHidden(true)
        }
    }
}

/// A number to type, with its unit. Left blank it isn't known.
struct NumberRow: View {
    let name: String
    @Binding var value: Double?
    var unit: String?
    var prompt = "0"

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        AdaptiveStack(spacing: Spacing.s) {
            Text(verbatim: name)
                .plateFont(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                AutoSelectNumberField(prompt: prompt, value: $value, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                    .textFieldStyle(.plain)
                    .plateFont(.figureSmall)
                    // A field is as wide as its prompt, and shrinks a longer figure to fit: given the row, it has no need to.
                    .frame(minWidth: PlateMetrics.actionWide, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                    .accessibilityLabel(Text(verbatim: name))
                if let unit { Text(verbatim: unit).plateFont(.detailStrong).foregroundStyle(.inkSecondary) }
            }
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        }
        .padding(.vertical, Spacing.s)
        .frame(minHeight: PlateMetrics.action)
    }
}

/// A day up to now, and a time if it asks for one, from the system's own pickers. Its name goes above
/// them at the accessibility sizes, where beside them the words break.
struct DateRow: View {
    let title: LocalizedStringKey
    @Binding var date: Date
    var hasTime = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        AdaptiveStack(spacing: Spacing.m) {
            Text(title).plateFont(.plateTitle).accessibilityHidden(true)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            // One picker for both cuts the year off.
            AdaptiveStack(spacing: Spacing.s) {
                picker(.date)
                if hasTime { picker(.hourAndMinute) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func picker(_ components: DatePickerComponents) -> some View {
        DatePicker(title, selection: $date, in: ...Date(), displayedComponents: components)
            .datePickerStyle(.compact)
            .labelsHidden()
    }
}

/// One of many, from the system's own menu.
struct MenuRow<Option: Hashable>: View {
    let name: String
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        AdaptiveStack(spacing: Spacing.s) {
            Text(verbatim: name).plateFont(.body).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            Menu {
                Picker(name, selection: $selection) {
                    ForEach(options, id: \.self) { option in Text(verbatim: title(option)).tag(option) }
                }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: title(selection)).plateFont(.detailStrong).multilineTextAlignment(.trailing)
                    Image(systemName: Symbol.choose).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
                }
                .frame(minHeight: PlateMetrics.target)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(Text(verbatim: title(selection)))
        }
        .frame(minHeight: PlateMetrics.action)
    }
}

/// A count with a step either way.
struct StepRow: View {
    let title: String
    var canDecrease = true
    var canIncrease = true
    let onStep: (Int) -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            Text(verbatim: title)
                .plateFont(.plateTitle)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Fewer", systemImage: Symbol.decrease) { onStep(-1) }.disabled(!canDecrease)
            Button("More", systemImage: Symbol.add) { onStep(1) }.disabled(!canIncrease)
        }
        .buttonStyle(PlateRoundStyle(size: PlateMetrics.target))
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canIncrease { onStep(1) }
            case .decrement: if canDecrease { onStep(-1) }
            @unknown default: break
            }
        }
    }
}

/// Words to type, on a plate of their own. The plate is ringed while it is typed in.
struct TextPlate: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var prompt: LocalizedStringKey = ""
    var lines: ClosedRange<Int> = 1...1

    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).plateFont(.note).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            TextField(title, text: $text, prompt: Text(prompt), axis: lines.upperBound > 1 ? .vertical : .horizontal)
                .plateFont(.plateTitle)
                .lineLimit(lines)
                .focused($isTyping)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide, alignment: .leading)
        .plateSurface(isRinged: isTyping)
        .onTapGesture { isTyping = true }
    }
}

/// A sheet's name, at the top of its words.
struct SheetTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: title).plateFont(.title).accessibilityAddTraits(.isHeader)
            if let detail { Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary) }
        }
    }
}

/// How long something takes, on the system's wheels. Nothing changes until the button at the foot.
struct WheelsSheet<Wheels: View>: View {
    let title: String
    var detail: String?
    let onDone: () -> Void
    @ViewBuilder let wheels: Wheels

    var body: some View {
        SheetFrame {
            SheetTitle(title: title, detail: detail)
            HStack(spacing: 0) { wheels }
                .pickerStyle(.wheel)
                .plateFont(.title)
                .padding(.horizontal, PlateMetrics.padding)
                .plateSurface()
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected, action: onDone)
    }
}

/// A day, a time or both, on a plate. Nothing changes until the button at the foot.
struct WhenSheet: View {
    let title: String
    var detail: String?
    var components: DatePickerComponents = [.date, .hourAndMinute]
    var range: ClosedRange<Date> = Date.distantPast...Date.distantFuture
    var actionTitle = String(localized: "Done")
    /// Something else to choose instead of a day.
    var otherTitle: String?
    var onOther: () -> Void = { }
    @State var date: Date
    let onDone: (Date) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: title, detail: detail)
            DatePicker(selection: $date, in: range, displayedComponents: components) { Text(verbatim: title) }
                .datePickerStyle(.graphical)
                .padding(PlateMetrics.padding)
                .plateSurface()
        }
        .footActions {
            Button(actionTitle, systemImage: Symbol.selected) {
                onDone(date)
                dismiss()
            }
            .buttonStyle(.platePrimaryWide)
            if let otherTitle {
                Button(otherTitle) {
                    onOther()
                    dismiss()
                }
                .buttonStyle(.plateQuietWide)
            }
        }
    }
}

#Preview {
    @Previewable @State var sugar: Double? = 12
    @Previewable @State var name = "Garage"
    PlanPage(title: "Rows", subtitle: "") {
        PlateRows(title: "Carbs", note: "One left blank isn't known.") {
            ValueRow(name: "Fiber", value: "12 g")
            NumberRow(name: "Sugar", value: $sugar, unit: "g")
        }
        PlateRows {
            TapRow(title: "Barbell Row", detail: "Back", value: "82.5 kg") { }
            TapRow(title: "Dumbbell Curl", isPicked: true) { }
            TapRow(title: "Delete", symbol: Symbol.delete, role: .destructive) { }
        }
        TextPlate(title: "Name", text: $name)
    }
}

#Preview("When") {
    WhenSheet(title: "Meal Time", date: .now) { _ in }
}
