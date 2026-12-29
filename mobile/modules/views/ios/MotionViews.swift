import ExpoModulesCore
import ExpoUI
import SwiftUI

final class EntranceProps: UIBaseViewProps {
  /// How far to the right of its place it starts, or to the left when less than 0.
  @Field var from: Double = 0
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
      .offset(x: isIn || reduceMotion ? 0 : props.from)
      .onAppear {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.4)) { isIn = true }
      }
  }
}

final class FillBarProps: UIBaseViewProps {
  /// How full it is, 0 to 1.
  @Field var value: Double = 0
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
      .overlay { Filled(fraction: shown).fill(props.color) }
      .clipShape(.capsule)
      .frame(height: 4)
      .onChange(of: props.value, initial: true) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.7)) { shown = props.value }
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
