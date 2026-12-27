import ExpoModulesCore
import ExpoUI
import SwiftUI

final class CardGridProps: UIBaseViewProps {
  /// Fits as many columns as can be this wide, for cells that hold no text to grow.
  @Field var narrowest: Double?
  @Field var spacing: Double?
}

/// Two columns of cards on a phone and up to four as the screen widens; one at the accessibility text
/// sizes (`AnalyticsCardGrid` at tag `swift-final`).
struct CardGridView: ExpoSwiftUI.View {
  @ObservedObject var props: CardGridProps

  private static let narrowestCard: CGFloat = 220
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var width: CGFloat = 0

  private var columnCount: Int {
    dynamicTypeSize.isAccessibilitySize ? 1 : min(4, max(2, Int(width / Self.narrowestCard)))
  }

  private var spacing: CGFloat? { props.spacing.map { CGFloat($0) } }

  private var columns: [GridItem] {
    if let narrowest = props.narrowest {
      return [GridItem(.adaptive(minimum: narrowest), spacing: spacing)]
    }
    return Array(repeating: GridItem(), count: columnCount)
  }

  var body: some View {
    LazyVGrid(columns: columns, spacing: spacing) {
      Children()
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
  }
}

final class TimerBarProps: UIBaseViewProps {
  @Field var from: Date?
  @Field var to: Date?
}

/// A line that fills between two times. Expo UI's own adds a clock under it.
struct TimerBarView: ExpoSwiftUI.View {
  @ObservedObject var props: TimerBarProps

  var body: some View {
    if let from = props.from, let to = props.to, from <= to {
      SwiftUI.ProgressView(timerInterval: from...to, countsDown: false) {
        EmptyView()
      } currentValueLabel: {
        EmptyView()
      }
      .progressViewStyle(.linear)
    }
  }
}

final class RingProps: UIBaseViewProps {
  /// Where the drawn part starts and ends, 0 to 1 along the ring.
  @Field var from: Double = 0
  @Field var to: Double = 0
  /// How much of a circle the ring is. Less than 1 leaves a gap at the foot.
  @Field var sweep: Double = 1
  @Field var color: Color = .accentColor
  @Field var lineWidth: Double = 8
}

/// A ring over its track.
struct RingView: ExpoSwiftUI.View {
  @ObservedObject var props: RingProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let style = StrokeStyle(lineWidth: props.lineWidth, lineCap: .round)
    ZStack {
      arc(0, 1).stroke(.quaternary, style: style)
      if props.to > props.from {
        arc(props.from, props.to).stroke(props.color, style: style)
      }
    }
    .padding(props.lineWidth / 2)
    .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: [props.from, props.to])
  }

  private func arc(_ start: Double, _ end: Double) -> some Shape {
    // A full circle starts at the top; a gauge at the left of its gap.
    Circle()
      .trim(from: start * props.sweep, to: end * props.sweep)
      .rotation(.degrees(90 + 180 * (props.sweep == 1 ? 1 : 1 - props.sweep)))
  }
}

struct TargetRowRecord: Record {
  @Field var symbol: String = ""
  @Field var color: Color = .accentColor
  /// Seven of each, from the week's first day.
  @Field var eaten: [Double] = []
  @Field var targets: [Double] = []
  /// What VoiceOver says for each day, and for the figures at the end.
  @Field var dayLabels: [String] = []
  @Field var dayValues: [String] = []
  @Field var amount: String = ""
  @Field var target: String = ""
  @Field var summaryLabel: String = ""
  @Field var summaryValue: String = ""
}

final class TargetGridProps: UIBaseViewProps {
  @Field var rows: [TargetRowRecord] = []
  @Field var days: [String] = []
  @Field var today: Int = 0
  @Field var selectedDay: Int?
  @Field var weekLabel: String = ""
  @Field var showsDayHint: String = ""
  @Field var showsWeekHint: String = ""
  var onDayPressed = EventDispatcher()
}

/// A week's eating against its targets, a column a day (`NutritionTargetChartView` at tag `swift-final`).
struct TargetGridView: ExpoSwiftUI.View {
  @ObservedObject var props: TargetGridProps

  var body: some View {
    Grid(alignment: .center, horizontalSpacing: 8, verticalSpacing: 12) {
      ForEach(Array(props.rows.enumerated()), id: \.offset) { _, row in
        GridRow {
          let most = max((row.eaten + row.targets).max() ?? 1, 1)
          ForEach(Array(zip(row.eaten, row.targets).enumerated()), id: \.offset) { day, values in
            TargetCell(value: values.0, target: values.1, maximum: most, tint: row.color)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(row.dayLabels.indices.contains(day) ? row.dayLabels[day] : "")
              .accessibilityValue(row.dayValues.indices.contains(day) ? row.dayValues[day] : "")
              .modifier(column(day))
          }
          summary(row)
        }
      }
      GridRow {
        ForEach(Array(props.days.enumerated()), id: \.offset) { day, name in
          Text(name)
            .font(.caption)
            .fontWeight(day == props.selectedDay ? .bold : .regular)
            .foregroundStyle(day == props.today ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            .modifier(column(day))
        }
        Text(props.weekLabel)
          .font(.caption)
          .foregroundStyle(.secondary)
          .opacity(props.selectedDay == nil ? 1 : 0)
          .gridColumnAlignment(.leading)
          .accessibilityHidden(true)
      }
    }
    .overlayPreferenceValue(SelectedDayColumn.self, outline)
  }

  private func column(_ day: Int) -> DayColumn {
    DayColumn(isSelected: props.selectedDay == day, hint: props.selectedDay == day ? props.showsWeekHint : props.showsDayHint) {
      props.onDayPressed(["day": day])
    }
  }

  private func summary(_ row: TargetRowRecord) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 2) {
        Image(systemName: row.symbol).foregroundStyle(row.color)
        Text(row.amount).monospacedDigit()
      }
      .font(.system(.subheadline, design: .rounded, weight: .semibold))
      Text(row.target)
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .contentTransition(.numericText())
    .fixedSize(horizontal: true, vertical: false)
    .gridColumnAlignment(.leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(row.summaryLabel)
    .accessibilityValue(row.summaryValue)
  }

  private func outline(_ anchors: [Anchor<CGRect>]) -> some View {
    GeometryReader { geometry in
      if let column = anchors.map({ geometry[$0] }).reduce(nil as CGRect?, { $0?.union($1) ?? $1 }) {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(.primary, lineWidth: 2)
          .frame(width: column.width + 8, height: column.height + 8)
          .position(x: column.midX, y: column.midY)
      }
    }
    .allowsHitTesting(false)
  }
}

private struct SelectedDayColumn: PreferenceKey {
  static let defaultValue: [Anchor<CGRect>] = []
  static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) { value += nextValue() }
}

private struct DayColumn: ViewModifier {
  let isSelected: Bool
  let hint: String
  let onPress: () -> Void

  func body(content: Content) -> some View {
    content
      .contentShape(.rect)
      .onTapGesture(perform: onPress)
      .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
      .accessibilityHint(hint)
      .anchorPreference(key: SelectedDayColumn.self, value: .bounds) { isSelected ? [$0] : [] }
  }
}

/// A day's bar, a tick at its target, and a caret when it went well over (`TargetCellView`).
private struct TargetCell: View {
  let value: Double
  let target: Double
  let maximum: Double
  let tint: Color

  /// How far over its target a day must go to be marked.
  private static let overBy = 1.1

  private static let width: CGFloat = 10
  private static let height: CGFloat = 48
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private func length(_ amount: Double) -> CGFloat { Self.height * min(max(amount / maximum, 0), 1) }

  var body: some View {
    VStack(spacing: 2) {
      // Always in the layout, so every day's bar starts at the same height.
      Image(systemName: "chevron.up")
        .font(.caption2.bold())
        .foregroundStyle(.secondary)
        .opacity(target > 0 && value > target * Self.overBy ? 1 : 0)
      ZStack(alignment: .bottom) {
        Capsule().fill(.fill.tertiary).frame(width: Self.width)
        if value > 0 {
          // No shorter than it is wide, or its round ends would be squashed.
          Capsule().fill(tint).frame(width: Self.width, height: max(Self.width, length(value)))
        }
        if target > 0 {
          Capsule().fill(.secondary).frame(width: Self.width + 6, height: 2).offset(y: 1 - length(target))
        }
      }
      .frame(height: Self.height)
      .animation(reduceMotion ? nil : .smooth, value: value)
    }
    .frame(maxWidth: .infinity)
  }
}

final class CardSliceProps: UIBaseViewProps {
  @Field var isFirst: Bool = false
  @Field var isLast: Bool = false
}

/// One row's part of a card that runs over several rows of a list, so each can still be swiped.
struct CardSliceView: ExpoSwiftUI.View {
  @ObservedObject var props: CardSliceProps

  private static let radius: CGFloat = 24

  var body: some View {
    let top = props.isFirst ? Self.radius : 0
    let bottom = props.isLast ? Self.radius : 0
    Children()
      .background(
        Color(uiColor: .secondarySystemGroupedBackground),
        in: UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
      )
  }
}
