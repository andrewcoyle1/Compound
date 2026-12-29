import ExpoModulesCore
import ExpoUI
import SwiftUI

final class EntranceProps: UIBaseViewProps {
  /// How far to the right of its place it starts, or to the left when less than 0.
  @Field var from: Double = 0
  /// How far below its place it starts.
  @Field var rise: Double = 0
  /// How long it waits, in seconds, so one of several can follow another.
  @Field var delay: Double = 0
}

/// Its children fading in as they settle into place, once, when they are first put up. With Reduce Motion they only fade.
struct EntranceView: ExpoSwiftUI.View {
  @ObservedObject var props: EntranceProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isIn = false

  var body: some View {
    Children()
      // Not quite clear at first: a clear view isn't drawn until it starts to show, which would hold up its first frames.
      .opacity(isIn ? 1 : 0.01)
      .offset(x: isIn || reduceMotion ? 0 : props.from, y: isIn || reduceMotion ? 0 : props.rise)
      .onAppear {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.4).delay(props.delay)) { isIn = true }
      }
  }
}

final class FillBarProps: UIBaseViewProps {
  /// How full it is, 0 to 1.
  @Field var value: Double = 0
  /// How much of that is there already. The rest, drawn fainter, is what would be added.
  @Field var base: Double?
  @Field var color: Color = .accentColor
}

/// The system's progress bar, which fills from empty when it is put up and moves when its value changes.
/// It is drawn here because `ProgressView` jumps to its value: only its thickness animates.
struct FillBarView: ExpoSwiftUI.View {
  @ObservedObject var props: FillBarProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown = 0.0

  var body: some View {
    Capsule()
      .fill(Color(uiColor: .systemFill))
      .overlay { Filled(fraction: shown).fill(props.color.opacity(props.base == nil ? 1 : 0.45)) }
      .overlay { if let base = props.base { Filled(fraction: min(base, shown)).fill(props.color) } }
      .clipShape(.capsule)
      .frame(height: 4)
      .onChange(of: props.value, initial: true) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.7)) { shown = props.value }
      }
  }
}

final class MacroBarProps: UIBaseViewProps {
  /// How much of the bar each part is, in any unit, and its color.
  @Field var parts: [Double] = []
  @Field var colors: [Color] = []
  @Field var delay: Double = 0
}

/// What a meal is made of: a part for each macro. It draws from its leading end when it is put up.
struct MacroBarView: ExpoSwiftUI.View {
  @ObservedObject var props: MacroBarProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown = 0.0

  private static let height: CGFloat = 8
  private static let gap: CGFloat = 2

  var body: some View {
    let parts = Array(zip(props.parts, props.colors)).filter { $0.0 > 0 }
    let total = parts.reduce(0) { $0 + $1.0 }
    GeometryReader { geometry in
      let room = max(0, geometry.size.width - Self.gap * CGFloat(max(parts.count - 1, 0)))
      HStack(spacing: Self.gap) {
        ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
          Rectangle().fill(part.1).frame(width: room * CGFloat(part.0 / total))
        }
      }
      .clipShape(Filled(fraction: reduceMotion ? 1 : shown))
    }
    .frame(height: Self.height)
    .background { if parts.isEmpty { Capsule().fill(Color(uiColor: .systemFill)) } }
    .animation(reduceMotion ? nil : .smooth, value: props.parts)
    .onAppear {
      withAnimation(reduceMotion ? nil : .smooth(duration: 0.5).delay(props.delay)) { shown = 1 }
    }
  }
}

final class PopInProps: UIBaseViewProps {
  /// How long it waits, in seconds.
  @Field var delay: Double = 0.5
}

/// Something small that pops into place when it is put up, once what it is about has moved.
struct PopInView: ExpoSwiftUI.View {
  @ObservedObject var props: PopInProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isIn = false

  var body: some View {
    Children()
      .scaleEffect(isIn || reduceMotion ? 1 : 0.01)
      .onAppear {
        withAnimation(reduceMotion ? nil : .bouncy(duration: 0.4).delay(props.delay)) { isIn = true }
      }
  }
}

/// The leading part of a bar, with round ends.
private struct Filled: Shape {
  var fraction: Double

  var animatableData: Double {
    get { fraction }
    set { fraction = newValue }
  }

  func path(in rect: CGRect) -> Path {
    guard fraction > 0 else { return Path() }
    let width = max(rect.height, rect.width * min(fraction, 1))
    return Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height), cornerRadius: rect.height / 2)
  }
}
