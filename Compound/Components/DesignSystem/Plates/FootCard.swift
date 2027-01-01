//
//  FootCard.swift
//  Compound
//
//  The card at the foot of a screen: the figure that matters, and the button to act on it.
//
//  `footCard` is the only place that decides how the card meets Apple's tab bar. It is a bottom safe
//  area inset whose surface runs on behind the bar, so the bar stays the system's own, scrolling
//  content ends clear of the card, and the card and bar read as one. The system's slot above the bar,
//  `tabViewBottomAccessory`, is one low capsule that can't hold a 42 point figure, and the workout or
//  draft meal under way already uses it.
//
//  On every screen with the tab bar under it (`foldsBesideTab`), the card folds when the bar collapses: it becomes one
//  row in the room beside the tab that is left, with the figure and the main button. With a workout or
//  a draft meal under way that room is theirs, so the card stays whole and only settles lower. The card
//  moves clear before either one's strip arrives (`isTabAccessoryDue`). It is one card throughout, so
//  every change of its size and place springs, and what is in it moves with it. `TabBarWatcher` says
//  when the bar has collapsed, `FoldedFoot` decides, and what a folded card leaves out says so itself
//  with `leftOutWhenFolded()`. To try another way, change it here.
//

import SwiftUI

extension View {
    /// Puts `content` on the card at the screen's foot. When a task takes over, change what is in it and
    /// the card springs to its new height; `phase` says when that is. `foldsBesideTab` is for every screen
    /// the tab bar is under; `staysWhole` is for while the card holds something that needs its room.
    func footCard<Phase: Equatable, Content: View>(
        phase: Phase,
        foldsBesideTab: Bool = false,
        staysWhole: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        modifier(FootCardModifier(phase: phase, folds: foldsBesideTab, staysWhole: staysWhole, look: .card, card: content()))
    }

    func footCard<Content: View>(
        foldsBesideTab: Bool = false,
        staysWhole: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        footCard(phase: 0, foldsBesideTab: foldsBesideTab, staysWhole: staysWhole, content: content)
    }

    /// Something on the foot card that there is no room for beside the collapsed tab.
    func leftOutWhenFolded() -> some View {
        modifier(LeftOutWhenFolded())
    }

    /// A round button at the end of the row the foot card folds into, set in from its edge.
    func insetWhenFolded() -> some View {
        modifier(InsetWhenFolded())
    }

    /// One thing to finish, across the foot of a form or a sheet.
    func footAction(_ title: String, symbol: String? = nil, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        footActions(foldsBesideTab: true) {
            Button(action: action) {
                HStack(spacing: Spacing.s) {
                    if let symbol { Image(systemName: symbol) }
                    Text(verbatim: title)
                }
            }
            .buttonStyle(.platePrimaryWide)
            .disabled(!isEnabled)
        }
    }

    /// Buttons held at the foot of a form or a sheet, on the canvas's own color, so that what scrolls
    /// under them fades out instead of showing through. They fold beside the collapsed tab as the card does.
    func footActions<Content: View>(
        foldsBesideTab: Bool = false,
        staysWhole: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        modifier(FootCardModifier(
            phase: 0,
            folds: foldsBesideTab,
            staysWhole: staysWhole,
            look: .canvas,
            card: VStack(spacing: Spacing.m, content: content)
        ))
    }
}

/// What a foot is drawn on.
private enum FootLook {
    /// The white card.
    case card
    /// The page's own color, for a button or two with nothing to say beside them.
    case canvas

    var insets: EdgeInsets {
        switch self {
        case .card: EdgeInsets(top: Spacing.l, leading: PlateMetrics.footPadding, bottom: Spacing.m, trailing: PlateMetrics.footPadding)
        case .canvas: EdgeInsets(top: Spacing.l, leading: Spacing.l, bottom: Spacing.s, trailing: Spacing.l)
        }
    }
}

/// The page's color, fading in over what scrolls under it.
private struct CanvasFade: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Color.canvas.opacity(0), .canvas], startPoint: .top, endPoint: .bottom)
                .frame(height: Spacing.l)
            Color.canvas
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Folding

/// Where the card goes when it folds: the room the collapsed tab leaves in its row.
struct FoldedFoot: Equatable {
    /// From the screen's leading edge, and from its trailing one.
    let leading: CGFloat
    let trailing: CGFloat
    let height: CGFloat
    /// The row's bottom, from the window's top.
    let bottom: CGFloat

    /// Nil keeps the card whole. `tab` is the collapsed tab in its window, or nil while the bar is whole.
    /// `screenBottom` is where the screen above the bar ends.
    init?(tab: CGRect?, windowWidth: CGFloat, screenBottom: CGFloat, hasAccessory: Bool, isCompact: Bool, typeSize: DynamicTypeSize, isMirrored: Bool = false) {
        // The largest words need more than a row, and an accessory already has the room.
        guard let tab, !hasAccessory, isCompact, !typeSize.isAccessibilitySize else { return nil }
        // A keyboard covers the row, and what is typed has to show above it.
        guard tab.maxY - screenBottom < PlateMetrics.accessoryReach else { return nil }
        let margin = isMirrored ? windowWidth - tab.maxX : tab.minX
        leading = margin + tab.width + Spacing.s
        trailing = margin
        height = tab.height
        bottom = tab.maxY
        guard windowWidth - leading - trailing >= PlateMetrics.narrowest else { return nil }
    }
}

extension EnvironmentValues {
    /// The height of the row the foot card has folded into, or nil while it is whole.
    @Entry var foldedFootHeight: CGFloat?
    /// Folded, the main button takes the whole row, unless there is a figure beside it.
    @Entry var footButtonFills = true
    /// A workout or a draft meal is in the tab bar's accessory.
    @Entry var hasTabAccessory = false
    /// It isn't on screen yet: the foot card is moving out of its way first.
    @Entry var isTabAccessoryDue = false
}

private struct LeftOutWhenFolded: ViewModifier {
    var isOn = true

    @Environment(\.foldedFootHeight) private var foldedHeight

    func body(content: Content) -> some View {
        if foldedHeight == nil || !isOn {
            // Only over the card: gone before it has moved off, and back once it is there.
            content.transition(.asymmetric(insertion: .opacity.animation(.press.delay(0.15)), removal: .opacity.animation(.press)))
        }
    }
}

private struct InsetWhenFolded: ViewModifier {
    @Environment(\.foldedFootHeight) private var foldedHeight

    func body(content: Content) -> some View {
        content
            .environment(\.foldedFootHeight, foldedHeight.map { $0 - 2 * PlateMetrics.foldedInset })
            .padding(.trailing, foldedHeight == nil ? 0 : PlateMetrics.foldedInset)
    }
}

/// The screen above the tab bar and its accessory, and how much of the window they take. Outside the
/// modifier, because in it this would be generic too, and reading it off the main actor would capture
/// the modifier's types, which aren't `Sendable`.
private struct FootScreen: Equatable {
    var width: CGFloat = 0
    var bottom: CGFloat = 0
    var bar: CGFloat = 0
}

private struct FootCardModifier<Phase: Equatable, Card: View>: ViewModifier {
    let phase: Phase
    let folds: Bool
    let staysWhole: Bool
    let look: FootLook
    let card: Card

    @Environment(\.hasTabAccessory) private var hasAccessory
    @Environment(\.isTabAccessoryDue) private var isAccessoryDue
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var collapsedTab: CGRect?
    @State private var isScrolling = false
    @State private var screen = FootScreen()
    /// How far down the screen the content reaches, scrolled to the top.
    @State private var contentBottom: CGFloat = 0
    /// The whole card's height, above the tab bar.
    @State private var wholeHeight: CGFloat = 0
    /// How far below its place the card is drawn, on its way there.
    @State private var lag: CGFloat = 0
    /// How far above its place it is drawn, to leave room for an accessory that is due.
    @State private var lead: CGFloat = 0

    func body(content: Content) -> some View {
        if folds {
            content
                .onScrollPhaseChange { _, phase in isScrolling = phase != .idle }
                // Only what the card has no part in. The container takes the card's new height one layout
                // before the bottom inset does, so a height worked out from those two never settles, and
                // the app hangs.
                .onScrollGeometryChange(for: CGFloat.self) { scroll in
                    scroll.contentInsets.top + scroll.contentSize.height
                } action: { _, bottom in
                    contentBottom = bottom
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { foldingCard }
                .onGeometryChange(for: FootScreen.self) { geometry in
                    let frame = geometry.frame(in: .global)
                    return FootScreen(width: frame.width, bottom: frame.maxY, bar: geometry.safeAreaInsets.bottom)
                } action: { old, new in
                    screen = new
                    // An accessory that comes or goes moves the safe area in one step, and the card with
                    // it. So the card is put back where it was, and springs from there.
                    // A keyboard moves it further, or with the finger that pulls it down, and brings its
                    // own animation.
                    let step = old.bottom - new.bottom
                    if old.bar > 0, max(old.bar, new.bar) < PlateMetrics.leastKeyboard, new.width == old.width, abs(step) < PlateMetrics.accessoryReach {
                        lag = step - lead
                        lead = 0
                    }
                }
                .task(id: isAccessoryDue) { await makeRoom() }
                .onChange(of: lag) {
                    if lag != 0 { withReducedMotionAnimation(.plate) { lag = 0 } }
                }
                .background { TabBarWatcher(isScrolling: isScrolling) { collapsedTab = $0 } }
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                padded(nil)
                    .background {
                        switch look {
                        case .card: FootSurface()
                        case .canvas: CanvasFade().ignoresSafeArea(edges: .bottom)
                        }
                    }
                    .reducedMotionAnimation(.plate, value: phase)
            }
        }
    }

    /// Lifts the card before the accessory comes. Beside a collapsed bar the accessory takes the room the
    /// card folds into, and unfolding is enough.
    private func makeRoom() async {
        if isAccessoryDue {
            guard collapsedTab == nil, horizontalSizeClass == .compact else { return }
            withReducedMotionAnimation(.plate) { lead = PlateMetrics.accessoryLift }
        } else if lead != 0 {
            // The safe area should have moved by now. If it hasn't, nothing came.
            try? await Task.sleep(for: PlateTiming.waitForAccessory)
            if !Task.isCancelled, lead != 0 { withReducedMotionAnimation(.plate) { lead = 0 } }
        }
    }

    private func padded(_ row: FoldedFoot?) -> some View {
        card
            .padding(row == nil ? look.insets : EdgeInsets())
            .frame(height: row?.height)
            .frame(maxWidth: look == .card ? ContentWidth.readable : .infinity)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func surface(isFolded: Bool, reach: CGFloat) -> some View {
        switch look {
        case .card:
            FoldingFootSurface(isFolded: isFolded, reach: reach)
        case .canvas:
            ZStack {
                CanvasFade().padding(.bottom, -reach).opacity(isFolded ? 0 : 1)
                FoldingFootSurface(isFolded: true, reach: 0).opacity(isFolded ? 1 : 0)
            }
        }
    }

    private var foldingCard: some View {
        let row = FoldedFoot(
            tab: staysWhole ? nil : collapsedTab,
            windowWidth: screen.width,
            screenBottom: screen.bottom,
            hasAccessory: hasAccessory,
            isCompact: horizontalSizeClass == .compact,
            typeSize: dynamicTypeSize,
            isMirrored: layoutDirection == .rightToLeft
        )
        // Down into the tab's row, which is under the safe area.
        let drop = row.map { $0.bottom - screen.bottom } ?? 0
        // Apple's bar only comes back on a scroll, and a page that would now fit has none. So a short
        // page keeps the room it had under the whole card, and the bar comes back as it always did.
        let slack = min(wholeHeight, max(0, screen.bottom + PlateMetrics.unfoldingScroll - contentBottom))
        return padded(row)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if row == nil { wholeHeight = $0 } }
            .environment(\.foldedFootHeight, row?.height)
            // What is in the card is placed in the card as it is now, not as it will be: without this the
            // figure takes its full size and place at once, and stands out above a card still unfolding.
            .geometryGroup()
            .background { surface(isFolded: row != nil, reach: screen.bar + max(0, lead - lag)) }
            .padding(.leading, row?.leading ?? 0)
            .padding(.trailing, row?.trailing ?? 0)
            // An inset can't be less than nothing, so a row all of the way down takes up its drop.
            .padding(.top, row.map { max(0, drop - $0.height) + slack } ?? 0)
            .padding(.bottom, -drop)
            .reducedMotionAnimation(.plate, value: phase)
            .reducedMotionAnimation(.plate, value: row)
            .offset(y: lag - lead)
    }
}

/// What a tab's foot card holds: a figure, one line on what it is, up to two round quiet buttons and
/// the main one. At the accessibility sizes the buttons go under the figure. Folded, the figure and its
/// words share a line.
struct FootFigure<Actions: View>: View {
    let figure: String
    var unit: String?
    let detail: String
    /// The figure says enough without `detail`, which is too long for the row beside the tab.
    var standsAlone = false
    /// The figure says nothing without `detail`, which is too long for the row, so only the button folds.
    var foldsToButton = false
    var method: MethodInfo?
    @ViewBuilder var actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.foldedFootHeight) private var foldedHeight

    var body: some View {
        let isFolded = foldedHeight != nil
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
            : AnyLayout(HStackLayout(spacing: isFolded ? Spacing.s : Spacing.m))
        let lines = isFolded
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        layout {
            lines {
                Figure(figure, unit: unit, font: isFolded ? .figure : .footFigure)
                    // Any larger and the card would leave too little of the screen.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    // Folded, the words give way before the figure does.
                    .layoutPriority(isFolded ? 1 : 0)
                HStack(spacing: Spacing.xs) {
                    if standsAlone { words(isFolded).leftOutWhenFolded() } else { words(isFolded) }
                    if let method { MethodInfoButton(method, color: .inkSecondary).leftOutWhenFolded() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(LeftOutWhenFolded(isOn: foldsToButton))
            HStack(spacing: Spacing.s) { actions }
                // The buttons take their width first: the figure can shrink, and "Log" can't.
                .layoutPriority(1)
                // Set in from the row's edge, and beside the figure rather than across the row.
                .environment(\.foldedFootHeight, foldedHeight.map { $0 - 2 * PlateMetrics.foldedInset })
                .environment(\.footButtonFills, foldsToButton)
        }
        .padding(.leading, isFolded ? foldsToButton ? PlateMetrics.foldedInset : PlateMetrics.footPadding : 0)
        .padding(.trailing, isFolded ? PlateMetrics.foldedInset : 0)
        // The row is as high as the tab beside it whatever the text size, so its words don't grow either.
        .dynamicTypeSize(...(isFolded ? DynamicTypeSize.large : .accessibility5))
    }

    private func words(_ isFolded: Bool) -> some View {
        Text(verbatim: detail)
            .plateFont(.detailStrong)
            .lineLimit(isFolded ? 1 : 2)
            .minimumScaleFactor(isFolded ? 0.6 : 0.8)
    }
}
