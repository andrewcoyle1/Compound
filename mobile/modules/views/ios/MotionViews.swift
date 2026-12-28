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
      .opacity(isIn ? 1 : 0)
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

/// The system's bar, which fills from empty when it is put up and moves when its value changes.
struct FillBarView: ExpoSwiftUI.View {
  @ObservedObject var props: FillBarProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown = 0.0

  var body: some View {
    SwiftUI.ProgressView(value: min(max(shown, 0), 1))
      .tint(props.color)
      .onChange(of: props.value, initial: true) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.7)) { shown = props.value }
      }
  }
}
