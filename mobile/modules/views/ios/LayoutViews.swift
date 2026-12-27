import ExpoModulesCore
import ExpoUI
import SwiftUI

final class TopBarProps: UIBaseViewProps {}

/// The first child pinned above the rest, which scroll under it.
struct TopBarView: ExpoSwiftUI.View {
  @ObservedObject var props: TopBarProps

  var body: some View {
    let children = props.children ?? []
    if #available(iOS 26.0, *) {
      views(children.dropFirst())
        .safeAreaBar(edge: .top) { views(children.prefix(1)) }
    } else {
      views(children.dropFirst())
        .safeAreaInset(edge: .top) { views(children.prefix(1)).background(.bar) }
    }
  }
}

final class FootButtonProps: UIBaseViewProps {
  @Field var isBar: Bool = false
}

/// The first child, a button, floating over the foot of the rest, which can scroll clear of it.
/// As a bar the rest blurs under it, for a foot with more than one button or with text.
struct FootButtonView: ExpoSwiftUI.View {
  @ObservedObject var props: FootButtonProps

  var body: some View {
    let children = props.children ?? []
    let foot = views(children.prefix(1))
      .padding(.horizontal, 16)
      .padding(.bottom, 8)
    if !props.isBar {
      views(children.dropFirst()).safeAreaInset(edge: .bottom) { foot }
    } else if #available(iOS 26.0, *) {
      views(children.dropFirst()).safeAreaBar(edge: .bottom) { foot }
    } else {
      views(children.dropFirst()).safeAreaInset(edge: .bottom) { foot.padding(.top, 8).background(.bar) }
    }
  }
}

final class SheetLockProps: UIBaseViewProps {
  @Field var isLocked: Bool = false
}

/// A sheet's content, which a swipe down can't close while it is locked.
struct SheetLockView: ExpoSwiftUI.View {
  @ObservedObject var props: SheetLockProps

  var body: some View {
    Children().interactiveDismissDisabled(props.isLocked)
  }
}

final class SearchFocusProps: UIBaseViewProps {
  /// Puts the cursor in the search field each time it goes up.
  @Field var requests: Int = 0
}

/// A searchable view whose search field a button elsewhere can open.
struct SearchFocusView: ExpoSwiftUI.View {
  @ObservedObject var props: SearchFocusProps
  @FocusState private var isFocused: Bool

  var body: some View {
    Children()
      .searchFocused($isFocused)
      .onChange(of: props.requests) { isFocused = true }
  }
}

private func views(_ children: ArraySlice<any ExpoSwiftUI.AnyChild>) -> some View {
  ForEach(Array(children), id: \.childIdentity) { child in
    let view: any View = child.childView
    AnyView(view)
  }
}

final class FlowProps: UIBaseViewProps {
  @Field var spacing: Double = 8
}

/// Its children in rows, wrapping like words.
struct FlowView: ExpoSwiftUI.View {
  @ObservedObject var props: FlowProps

  var body: some View {
    FlowLayout(spacing: props.spacing) { Children() }
  }
}

struct FlowLayout: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let frames = frames(in: proposal.width ?? .infinity, subviews)
    return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
      subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
    }
  }

  private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
    var origin = CGPoint.zero
    var rowHeight: CGFloat = 0
    return subviews.map { subview in
      let size = subview.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
      if origin.x > 0, origin.x + size.width > width {
        origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
        rowHeight = 0
      }
      defer {
        origin.x += size.width + spacing
        rowHeight = max(rowHeight, size.height)
      }
      return CGRect(origin: origin, size: size)
    }
  }
}
