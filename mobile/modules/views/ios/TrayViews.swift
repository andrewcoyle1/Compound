import ExpoModulesCore
import ExpoUI
import SwiftUI

final class TrayScreenProps: UIBaseViewProps {
  /// What the screen is on. It goes back to the top when this changes.
  @Field var page: String = ""
  /// What the card at the foot holds, which it grows or shrinks to when this changes.
  @Field var foot: String = ""
  /// On its way out: the page sinks again.
  @Field var isLeaving: Bool = false
  @Field var radius: Double = 32
}

/// A page that rises behind the card at its foot, so the card seems to have stayed from the screen before.
/// The first child is pinned at the top, the second is on the card, and the rest scroll between them.
struct TrayScreenView: ExpoSwiftUI.View {
  @ObservedObject var props: TrayScreenProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isUp = false
  @State private var position = ScrollPosition(edge: .top)

  var body: some View {
    let children = props.children ?? []
    let isShown = isUp || reduceMotion
    page(children)
      .visualEffect { content, geometry in
        // Clear of the screen: its size leaves out what is under the status bar.
        content.offset(y: isShown ? 0 : geometry.size.height + 200)
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        VStack(spacing: 0) { views(children.dropFirst().prefix(1)) }
          .padding(.horizontal, 20)
          .padding(.top, 16)
          .padding(.bottom, 12)
          .frame(maxWidth: .infinity)
          .background { FootCard(radius: props.radius) }
          .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: props.foot)
      }
      .onChange(of: props.page) { position.scrollTo(edge: .top) }
      .onChange(of: props.isLeaving) {
        withAnimation(.smooth(duration: 0.3)) { isUp = !props.isLeaving }
      }
      .onAppear {
        withAnimation(.smooth(duration: 0.5)) { isUp = true }
      }
  }

  private func page(_ children: [any ExpoSwiftUI.AnyChild]) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) { views(children.dropFirst(2)) }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }
    .scrollPosition($position)
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.immediately)
    .safeAreaInset(edge: .top, spacing: 0) {
      VStack(spacing: 0) { views(children.prefix(1)) }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
    }
    .background { Color(uiColor: .systemGroupedBackground).ignoresSafeArea() }
  }
}

final class TileProps: UIBaseViewProps {
  @Field var isOn: Bool = false
  /// How long its outline waits, in seconds, so one of several can follow another.
  @Field var delay: Double = 0
  @Field var radius: Double = 24
}

/// A card to pick, outlined while it is.
struct TileView: ExpoSwiftUI.View {
  @ObservedObject var props: TileProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isOutlined = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: props.radius, style: .continuous)
    Children()
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background { shape.fill(Color(uiColor: .secondarySystemGroupedBackground)) }
      .overlay { shape.strokeBorder(Color(uiColor: .label), lineWidth: 2).opacity(isOutlined ? 1 : 0).allowsHitTesting(false) }
      .contentShape(shape)
      .onAppear { isOutlined = props.isOn }
      .onChange(of: props.isOn) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3).delay(props.delay)) { isOutlined = props.isOn }
      }
  }
}

/// Where things that can be lifted from one place to another are, or last were, on the screen.
@MainActor
private enum Spots {
  static var frames: [String: CGRect] = [:]

  static func frame(of name: String) -> CGRect? {
    guard name == "screen" else { return frames[name] }
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.bounds
  }
}

final class LiftProps: UIBaseViewProps {
  /// What others can come from it by.
  @Field var name: String = ""
  /// Where it comes from: another's name, or "screen" for all of it.
  @Field var from: String = ""
  /// It comes from there each time this changes. At 0, when it is put up too.
  @Field var move: Int = 0
}

/// Something that moves into its place from where another was, in that one's size. With Reduce Motion it is just there.
struct LiftView: ExpoSwiftUI.View {
  @ObservedObject var props: LiftProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var start: CGRect?
  @State private var progress = 1.0

  var body: some View {
    let start = self.start
    let left = CGFloat(1 - progress)
    let name = props.name
    Children()
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
        if !name.isEmpty { Spots.frames[name] = frame }
      }
      .visualEffect { content, geometry in
        let place = geometry.frame(in: .global)
        let from = start ?? place
        let grown = place.height > 0 ? from.height / place.height : 1
        return content
          .scaleEffect(1 + (grown - 1) * left)
          .offset(x: (from.midX - place.midX) * left, y: (from.midY - place.midY) * left)
      }
      .onAppear { if props.move == 0 { lift() } }
      .onChange(of: props.move) { lift() }
  }

  private func lift() {
    guard !reduceMotion, !props.from.isEmpty, let from = Spots.frame(of: props.from) else { return }
    start = from
    progress = 0
    // Drawn there first: set twice in one update, it would only be in its place.
    Task { @MainActor in
      withAnimation(.smooth(duration: 0.45)) { progress = 1 }
    }
  }
}
