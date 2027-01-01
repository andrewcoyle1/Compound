//
//  SettingControl.swift
//  Compound
//
//  One setting as a picture, what it is now and the control that changes it. The same card stands on the
//  settings screens, in the search and in a sheet, so a setting is changed where it is found.
//

import SwiftUI

/// Something to recognize it by before reading.
struct SettingPicture: View {
    let key: SettingKey
    let value: SettingValue
    var isSmall = false

    private enum Metrics {
        static let box: CGFloat = 44
        static let bars: CGFloat = 60
        static let bar: CGFloat = 26
        static let least: CGFloat = 0.12
    }

    var body: some View {
        if case .rest(let times) = value {
            RestBars(times: times, picked: nil, height: Metrics.bars) { _ in }
                .frame(width: Metrics.bar * 3 + Spacing.xs * 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            Image(systemName: key.symbol)
                .plateFont(isSmall ? .plateTitle : .title)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: Metrics.box, height: Metrics.box)
                .background(.quietFill, in: .rect(cornerRadius: Radius.m, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

enum RestKind: Int, CaseIterable, Identifiable {
    case heavy, big, small

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .heavy: String(localized: "Heavy, 6 or fewer")
        case .big: String(localized: "Big lifts")
        case .small: String(localized: "Small lifts")
        }
    }

    var path: WritableKeyPath<RestTimes, Int> {
        switch self {
        case .heavy: \.heavy
        case .big: \.big
        case .small: \.small
        }
    }
}

/// Three rests beside each other, as tall as they are long. Without a `picked` one they are a picture.
struct RestBars: View {
    let times: RestTimes
    let picked: RestKind?
    let height: CGFloat
    let onPick: (RestKind) -> Void

    private static let shortest: CGFloat = 0.3

    var body: some View {
        HStack(alignment: .bottom, spacing: picked == nil ? Spacing.xs : Spacing.s) {
            ForEach(RestKind.allCases) { kind in
                Button { onPick(kind) } label: { bar(kind) }
                    .buttonStyle(.platePress)
                    .accessibilityLabel(Text(verbatim: "\(kind.title), \(SettingKey.restText(times[keyPath: kind.path]))"))
                    .accessibilityAddTraits(picked == kind ? .isSelected : [])
            }
        }
        .frame(height: height, alignment: .bottom)
        .reducedMotionAnimation(.plate, value: times)
    }

    private func bar(_ kind: RestKind) -> some View {
        let isPicked = picked == kind || (picked == nil && kind == .heavy)
        return RoundedRectangle(cornerRadius: picked == nil ? Radius.s : Radius.l, style: .continuous)
            .fill(isPicked ? Color.accentColor : .doneArea)
            .frame(height: height * share(times[keyPath: kind.path]))
            .overlay {
                if picked != nil {
                    VStack(alignment: .leading) {
                        Text(verbatim: kind.title).plateFont(.noteStrong)
                        Spacer(minLength: 0)
                        Text(verbatim: SettingKey.restText(times[keyPath: kind.path])).plateFont(.figureSmall)
                    }
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
                    .padding(Spacing.s)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
    }

    private func share(_ seconds: Int) -> CGFloat {
        let longest = max(times.heavy, times.big, times.small, 1)
        return Self.shortest + (1 - Self.shortest) * CGFloat(seconds) / CGFloat(longest)
    }
}

/// What changes it, with nothing around it.
struct SettingControl: View {
    let key: SettingKey
    let changer: SettingChanger

    @State private var rest: RestKind = .big

    private enum Metrics {
        static let restHeight: CGFloat = 168
        static let restGap: CGFloat = 18
        static let hourGap: CGFloat = 40
        static let rest = RulerScale(range: 15...420, step: 15, marksPerNumber: 4)
        static let hours = RulerScale(range: 6...22, step: 1, marksPerNumber: 2)
    }

    var body: some View {
        switch changer.value(key) {
        case .flag(let isOn):
            SegmentPills(options: [true, false], selection: Binding(get: { isOn }, set: { changer.set(key, to: .flag($0)) })) { isOn in
                SettingKey.switchText(isOn)
            }
        case .option(let id):
            FlowLayout(spacing: Spacing.s) {
                ForEach(key.options) { option in
                    Button(option.title) { changer.set(key, to: .option(option.id)) }
                        .buttonStyle(PickStyle(isPicked: option.id == id, isOnCanvas: false))
                        .accessibilityAddTraits(option.id == id ? .isSelected : [])
                }
            }
        case .hour(let hour):
            VStack(spacing: Spacing.xs) {
                Text(verbatim: SettingKey.hourText(hour)).plateFont(.figure).frame(maxWidth: .infinity)
                Ruler(
                    key.title,
                    value: Binding(get: { Double(hour) }, set: { changer.set(key, to: .hour(Int($0))) }),
                    scale: Metrics.hours, gap: Metrics.hourGap,
                    label: { SettingKey.hourText(Int($0)) }, spoken: { SettingKey.hourText(Int($0)) }
                )
            }
        case .rest(let times):
            restControl(times)
        }
    }

    private func restControl(_ times: RestTimes) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            RestBars(times: times, picked: rest, height: Metrics.restHeight) { rest = $0 }
            Ruler(
                rest.title,
                value: Binding(
                    get: { Double(times[keyPath: rest.path]) },
                    set: { seconds in
                        var changed = times
                        changed[keyPath: rest.path] = Int(seconds)
                        changer.set(key, to: .rest(changed))
                    }
                ),
                scale: Metrics.rest, gap: Metrics.restGap,
                label: { SettingKey.restText(Int($0)) }, spoken: { SettingKey.restText(Int($0)) }
            )
            // Each kind starts at its own time.
            .id(rest)
        }
    }
}

struct SettingCard: View {
    let key: SettingKey
    let changer: SettingChanger
    /// Where it belongs, for a card met away from its page.
    var saysWhere = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top, spacing: Spacing.m) {
                SettingPicture(key: key, value: key == .rest ? .flag(true) : changer.value(key))
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if saysWhere {
                        Text(verbatim: "\(key.group.title), \(key.page.title)").plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    Text(verbatim: key.title).plateFont(.plateTitle)
                    Text(verbatim: key.detail).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                Spacer(minLength: 0)
                if key == .rest { MethodInfoButton(.restIntervals) }
            }
            .accessibilityElement(children: key == .rest ? .contain : .combine)
            SettingControl(key: key, changer: changer)
            if changer.isChanged(key) {
                Button { changer.putBack(key) } label: {
                    Label("Back to \(changer.oursText(key))", systemImage: Symbol.undo)
                }
                .buttonStyle(.plateQuiet)
                .transition(.opacity)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .reducedMotionAnimation(.plate, value: changer.isChanged(key))
        .onDisappear { changer.saveNow() }
    }
}

/// One setting over the screen it was met on.
struct SettingSheet: View {
    let key: SettingKey
    let changer: SettingChanger

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame {
            SettingCard(key: key, changer: changer, saysWhere: true)
        }
        .footCard {
            Button("Done", systemImage: Symbol.selected) { dismiss() }.buttonStyle(.platePrimaryWide)
        }
    }
}
