import ExpoModulesCore
import ExpoUI
import SwiftUI

struct RibbonMomentRecord: Record {
  @Field var id: String = ""
  @Field var symbol: String = ""
  @Field var label: String = ""
  /// What VoiceOver says it is, and how it stands.
  @Field var spoken: String = ""
  @Field var value: String = ""
  @Field var isDone: Bool = false
  /// How far along it is, 0 to 1.
  @Field var fraction: Double = 0
}

final class RibbonProps: UIBaseViewProps {
  @Field var moments: [RibbonMomentRecord] = []
  @Field var selected: String = ""
  /// How many moments are behind now.
  @Field var behind: Int = 0
  var onMomentPressed = EventDispatcher()
}

/// A day's moments as circles on a line: filled for what is done, with a dot at now. One is picked at a time.
struct RibbonView: ExpoSwiftUI.View {
  @ObservedObject var props: RibbonProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var circles

  private static let circle: CGFloat = 40
  /// The ring around the picked one, and the gap inside it.
  private static let ring: CGFloat = 2.5
  private static let gap: CGFloat = 3
  private static let line: CGFloat = 3
  private static let now: CGFloat = 10

  private let surface = Color(uiColor: .secondarySystemGroupedBackground)

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      ForEach(Array(props.moments.enumerated()), id: \.element.id) { index, moment in
        cell(moment)
          .frame(maxWidth: .infinity)
          .background(alignment: .top) { line(index) }
          .overlay(alignment: .topLeading) {
            if index == props.behind, index > 0 { nowDot }
          }
      }
    }
    // One ring that slides to whichever is picked.
    .overlay {
      Circle()
        .strokeBorder(Color.primary, lineWidth: Self.ring)
        .padding(-Self.gap - Self.ring)
        .matchedGeometryEffect(id: props.selected, in: circles, isSource: false)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: props.selected)
    // A moment that is logged takes its place in the day, and the rest make room.
    .animation(reduceMotion ? nil : .smooth, value: props.moments.map(\.id))
    .animation(reduceMotion ? nil : .smooth, value: props.behind)
    .padding(.top, Self.ring + Self.gap)
    // The circles can't grow, so their names stop where they would run into one another. Holding one shows it large.
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .sensoryFeedback(.selection, trigger: props.selected)
  }

  private func cell(_ moment: RibbonMomentRecord) -> some View {
    let isSelected = moment.id == props.selected
    return SwiftUI.Button {
      props.onMomentPressed(["id": moment.id])
    } label: {
      VStack(spacing: 10) {
        mark(moment)
          .matchedGeometryEffect(id: moment.id, in: circles)
        Text(moment.label)
          .font(.system(.caption, design: .rounded, weight: .semibold))
          .monospacedDigit()
          .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .padding(.horizontal, 3)
      }
      .frame(maxWidth: .infinity)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(moment.spoken)
    .accessibilityValue(moment.value)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityShowsLargeContentViewer {
      Label(moment.label, systemImage: moment.symbol)
    }
  }

  private func mark(_ moment: RibbonMomentRecord) -> some View {
    ZStack {
      // Clears the line around the circle.
      Circle().fill(surface).padding(-Self.gap - 1)
      Circle().strokeBorder(Color(uiColor: .tertiaryLabel), lineWidth: 2)
      if moment.fraction > 0 {
        Circle()
          .inset(by: 1)
          .trim(from: 0, to: moment.fraction)
          .stroke(Color.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
          .rotationEffect(.degrees(-90))
      }
      // Fills from the middle once it is done.
      Circle().fill(Color.primary).scaleEffect(moment.isDone ? 1 : 0)
      Image(systemName: moment.symbol)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(moment.isDone ? Color(uiColor: .systemBackground) : Color.primary)
    }
    .frame(width: Self.circle, height: Self.circle)
    .animation(reduceMotion ? nil : .smooth, value: moment.isDone)
    .animation(reduceMotion ? nil : .smooth, value: moment.fraction)
  }

  /// The line through a moment: solid up to now, dotted after it, and none past either end.
  private func line(_ index: Int) -> some View {
    let isBehind = index < props.behind
    let style = StrokeStyle(lineWidth: Self.line, lineCap: .round, dash: isBehind ? [] : [0.1, 8])
    let ink = isBehind ? Color.primary : Color(uiColor: .tertiaryLabel)
    return HStack(spacing: 0) {
      HorizontalLine().stroke(index == 0 ? .clear : ink, style: style)
      HorizontalLine().stroke(index == props.moments.count - 1 ? .clear : ink, style: style)
    }
    .frame(height: Self.circle)
    .accessibilityHidden(true)
  }

  private var nowDot: some View {
    Circle()
      .fill(.orange)
      .frame(width: Self.now, height: Self.now)
      .offset(x: -Self.now / 2, y: (Self.circle - Self.now) / 2)
      .accessibilityHidden(true)
  }
}

private struct HorizontalLine: Shape {
  func path(in rect: CGRect) -> Path {
    Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.midY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
    }
  }
}
