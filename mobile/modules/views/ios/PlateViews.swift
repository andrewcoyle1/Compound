import ExpoModulesCore
import ExpoUI
import SwiftUI

/// Where the meals' cards are, so a meal's page can open out of its own.
@MainActor
private enum PlateSpace {
  static var namespace: Namespace.ID?
}

private extension EnvironmentValues {
  @Entry var plateSpace: Namespace.ID?
}

final class PlatesScreenProps: UIBaseViewProps {
  /// What the screen is on. It goes back to the top when this changes.
  @Field var page: String = ""
  @Field var radius: Double = 32
}

/// The first child on a card at the foot, which runs on under the tab bar to the screen's edges. The rest scroll clear of it.
struct PlatesScreenView: ExpoSwiftUI.View {
  @ObservedObject var props: PlatesScreenProps
  @Namespace private var plates
  @State private var position = ScrollPosition(edge: .top)

  var body: some View {
    let children = props.children ?? []
    ScrollView {
      VStack(spacing: 24) { views(children.dropFirst()) }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }
    .scrollPosition($position)
    .scrollIndicators(.hidden)
    .background(Color(uiColor: .systemGroupedBackground))
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 0) { views(children.prefix(1)) }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background { FootCard(radius: props.radius) }
    }
    .environment(\.plateSpace, plates)
    .onChange(of: props.page) { position.scrollTo(edge: .top) }
    .onAppear { PlateSpace.namespace = plates }
  }
}

/// The card at a screen's foot, which runs on to its edges and under the keyboard.
struct FootCard: View {
  let radius: Double

  var body: some View {
    UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
      .fill(Color(uiColor: .secondarySystemGroupedBackground))
      .shadow(color: .black.opacity(0.08), radius: 14, y: -4)
      .ignoresSafeArea(edges: [.horizontal, .bottom])
  }
}

final class PlateGridProps: UIBaseViewProps {
  @Field var spacing: Double = 8
}

/// Cards two across, and more as the screen widens; one across at the accessibility text sizes. Those in a row are as tall
/// as one another. Not lazy, so a card scrolled away and back doesn't come in again.
struct PlateGridView: ExpoSwiftUI.View {
  @ObservedObject var props: PlateGridProps
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    PlateLayout(spacing: props.spacing, isOneAcross: dynamicTypeSize.isAccessibilitySize) { Children() }
  }
}

private struct PlateLayout: Layout {
  let spacing: CGFloat
  let isOneAcross: Bool

  private static let narrowest: CGFloat = 220

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 2 * Self.narrowest, height: 0)).width
    return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
      subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
    }
  }

  private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
    let columns = isOneAcross ? 1 : min(4, max(2, Int(min(width, 4 * Self.narrowest) / Self.narrowest)))
    let cell = max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }
    var y: CGFloat = 0
    var frames: [CGRect] = []
    for first in stride(from: 0, to: heights.count, by: columns) {
      let row = heights[first..<min(first + columns, heights.count)]
      let height = row.max() ?? 0
      for column in row.indices.map({ $0 - first }) {
        frames.append(CGRect(x: CGFloat(column) * (cell + spacing), y: y, width: cell, height: height))
      }
      y += height + spacing
    }
    return frames
  }
}

final class PlateProps: UIBaseViewProps {
  /// The meal whose page opens out of it.
  @Field var plateId: String = ""
  /// Outlined, for a meal that isn't logged.
  @Field var isGhost: Bool = false
  /// Fills from the corner where a ghost has its +, once, when it is first put up.
  @Field var pours: Bool = false
  /// How long it waits to, in seconds.
  @Field var delay: Double = 0
  @Field var radius: Double = 24
}

/// A meal's card.
struct PlateView: ExpoSwiftUI.View {
  @ObservedObject var props: PlateProps
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.plateSpace) private var plates
  @State private var isIn = false

  private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: props.radius, style: .continuous) }
  private var isPouring: Bool { props.pours && !isIn }

  var body: some View {
    card
      .contentShape(.rect(cornerRadius: props.radius))
      .contentShape(.contextMenuPreview, .rect(cornerRadius: props.radius))
      .onAppear {
        let animation: Animation = reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.6)
        withAnimation(animation.delay(props.delay)) { isIn = true }
      }
  }

  @ViewBuilder
  private var card: some View {
    if props.isGhost {
      content.background { outline }
    } else if let plates {
      poured.matchedTransitionSource(id: props.plateId, in: plates) { $0.clipShape(.rect(cornerRadius: props.radius, style: .continuous)) }
    } else {
      poured
    }
  }

  private var content: some View {
    Children()
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var poured: some View {
    content
      .background { shape.fill(Color(uiColor: .secondarySystemGroupedBackground)) }
      .clipShape(Pour(progress: isPouring && !reduceMotion ? 0 : 1))
      // Not quite clear: a clear view isn't drawn until it starts to show.
      .opacity(isPouring && reduceMotion ? 0.01 : 1)
      .background { if props.pours { outline.opacity(isIn ? 0 : 1) } }
  }

  private var outline: some View {
    shape
      .inset(by: 1)
      .stroke(Color(uiColor: .tertiaryLabel), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
  }
}

/// A circle that grows from the middle of the + until it covers the card.
private struct Pour: Shape {
  var progress: Double

  /// The + is 44 points across, 14 from each edge.
  private static let start: CGFloat = 22
  private static let inset: CGFloat = 36

  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }

  func path(in rect: CGRect) -> Path {
    guard progress < 1 else { return Path(rect) }
    let center = CGPoint(x: rect.maxX - Self.inset, y: rect.maxY - Self.inset)
    let end = hypot(center.x - rect.minX, center.y - rect.minY)
    let radius = Self.start + (end - Self.start) * max(progress, 0)
    return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
  }
}

final class PlatePageProps: UIBaseViewProps {
  @Field var plateId: String = ""
}

/// A page that opens out of its meal's card, and closes back into it.
struct PlatePageView: ExpoSwiftUI.View {
  @ObservedObject var props: PlatePageProps

  var body: some View {
    if let plates = PlateSpace.namespace {
      Children().navigationTransition(.zoom(sourceID: props.plateId, in: plates))
    } else {
      Children()
    }
  }
}
