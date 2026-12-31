//
//  TabBarWatcher.swift
//  Compound
//
//  Whether Apple's tab bar has collapsed to one tab, and where that tab is, for `footCard`.
//
//  SwiftUI says so only inside the bar's accessory (`tabViewBottomAccessoryPlacement`), and neither
//  the safe area nor the bar's own frame changes. So this asks the bar what a finger would: does it
//  still take a touch where its other tabs were? It uses UIKit's public hit testing and names none of
//  the bar's inner views. If a later iOS answers differently, the card stays whole, as it was.
//

import SwiftUI
import UIKit

/// What the tab bar answers when it is touched, without touching it.
struct TabBarReading: Equatable {
    /// The round tab at the leading end, in the window. A tab beside others is wider than it is tall.
    var tab: CGRect?
    /// Nothing of the bar is under the middle or the far end.
    var isRestFree = false

    /// How long the bar goes on taking touches across its old width after it has collapsed: 0.8 seconds
    /// on iOS 27.3.
    static let settling: TimeInterval = 1

    static func isRound(_ size: CGSize) -> Bool {
        size.width <= size.height + 0.5
    }

    /// The collapsed tab, or nil while the bar is whole. The tab turns round the moment the bar starts
    /// to collapse, so that is believed at once, but only until the rest should have come free.
    func collapsedTab(roundFor time: TimeInterval) -> CGRect? {
        isRestFree || time < Self.settling ? tab : nil
    }
}

/// Reports each collapse and each return. It looks while the page scrolls, and while the bar is
/// collapsed, because a tap on the tab brings the bar back without a scroll.
struct TabBarWatcher: UIViewRepresentable {
    let isScrolling: Bool
    let onChange: (CGRect?) -> Void

    func makeUIView(context: Context) -> TabBarWatcherView { TabBarWatcherView() }

    func updateUIView(_ view: TabBarWatcherView, context: Context) {
        view.onChange = onChange
        view.isScrolling = isScrolling
    }

    static func dismantleUIView(_ view: TabBarWatcherView, coordinator: ()) { view.stop() }
}

final class TabBarWatcherView: UIView {
    var onChange: ((CGRect?) -> Void)?
    var isScrolling = false {
        didSet { if isScrolling, !oldValue { start() } }
    }

    private var link: CADisplayLink?
    private var tab: CGRect?
    private var roundSince: TimeInterval?
    private var scrolledAt: TimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Back on screen, the bar may be other than it was left.
        if window == nil { stop() } else { start() }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    private func start() {
        guard window != nil, link == nil else { return }
        scrolledAt = CACurrentMediaTime()
        // The link holds its target, so `stop` has to end it: off the window, and when SwiftUI is done.
        link = CADisplayLink(target: self, selector: #selector(look))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func look() {
        let now = CACurrentMediaTime()
        if isScrolling { scrolledAt = now }
        let reading = read()
        roundSince = reading.tab == nil ? nil : roundSince ?? now
        let found = reading.collapsedTab(roundFor: now - (roundSince ?? now))
        if found != tab {
            tab = found
            onChange?(found)
        }
        let isMoving = now - scrolledAt < TabBarReading.settling
        if !isMoving, found == nil { return stop() }
        // Waiting for a tap needs no more than this.
        link?.preferredFrameRateRange = isMoving ? .default : CAFrameRateRange(minimum: 10, maximum: 30, preferred: 20)
    }

    private func read() -> TabBarReading {
        guard let window, let bar = tabBarController?.tabBar, bar.window === window, !bar.isHidden else { return TabBarReading() }
        let width = bar.bounds.width
        let middle = (bar.bounds.height - bar.safeAreaInsets.bottom) / 2
        let isMirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        func touched(_ across: CGFloat) -> UIView? {
            bar.hitTest(CGPoint(x: isMirrored ? width - across : across, y: middle), with: nil)
        }
        // While it settles, the old tabs still show through at the round one's edges.
        let leading = stride(from: 0, to: width / 4, by: 8).compactMap(touched)
        let tab = leading.first { TabBarReading.isRound($0.bounds.size) }
        return TabBarReading(
            tab: tab.map { $0.convert($0.bounds, to: window) },
            isRestFree: touched(width / 2) == nil && touched(width * 0.8) == nil
        )
    }

    /// The tab bar this screen is in: none in a sheet or a cover, which has no parent.
    private var tabBarController: UITabBarController? {
        var next: UIResponder? = self
        while let responder = next, !(responder is UIViewController) { next = responder.next }
        var controller = next as? UIViewController
        while let here = controller {
            if let tabs = here as? UITabBarController { return tabs }
            controller = here.parent
        }
        return nil
    }
}
