//
//  ScreenshotOffer.swift
//  Compound
//
//  In a test build, a screenshot of any screen is offered as feedback. It has a window of its own, because
//  nothing drawn by the app's root shows over a sheet or a cover, and those are screens too.
//

import SwiftUI
import SwiftfulUI

@MainActor
final class ScreenshotOffer {
    /// What an offer is about, and where.
    private struct Offered {
        let picture: UIImage
        let scene: UIWindowScene
        let screen: UIWindow
    }

    /// How long the offer stays once the app is in front again. Compound's own choice.
    static let duration: Duration = .seconds(12)

    private let builder: CoreBuilder
    private var window: UIWindow?
    private var offered: Offered?
    private var isWriting = false
    private var timer: Task<Void, Never>?

    init(builder: CoreBuilder) { self.builder = builder }

    /// Draws the screen again, as the app can't read the screenshot itself without access to Photos.
    func onScreenshotTaken() {
        guard !isWriting, let scene = Self.activeScene, let screen = scene.keyWindow else { return }
        close()
        offer(Offered(picture: screen.drawnPicture(), scene: scene, screen: screen))
    }

    /// iOS can open the screenshot over the app, and the offer shouldn't run out behind it.
    func onBecameActive() {
        guard offered != nil else { return }
        startTimer()
    }

    private static var activeScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first { $0.activationState == .foregroundInactive }
    }

    // MARK: - The offer

    /// The window is only as large as the offer, so the screen under it still takes every other touch.
    private func offer(_ offered: Offered) {
        let screen = offered.screen
        let host = UIHostingController(rootView: ScreenshotOfferView(
            picture: offered.picture,
            onSend: { [weak self] in self?.onOfferPressed() },
            onClose: { [weak self] in self?.close() }
        ))
        host.safeAreaRegions = []
        let width = min(screen.bounds.width, ContentWidth.readable)
        let height = host.sizeThatFits(in: CGSize(width: width, height: screen.bounds.height)).height
        let window = makeWindow(host, in: offered.scene)
        window.frame = CGRect(x: (screen.bounds.width - width) / 2, y: screen.safeAreaInsets.top, width: width, height: height)
        window.isHidden = false
        self.window = window
        self.offered = offered
        builder.interactor.trackEvent(eventName: "ScreenshotOffer_Appear", parameters: nil, type: .analytic)
        startTimer()
    }

    private func startTimer() {
        timer?.cancel()
        // VoiceOver needs longer to reach it, so there it waits to be closed.
        guard !UIAccessibility.isVoiceOverRunning else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: Self.duration)
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }

    // MARK: - Writing

    func onOfferPressed() {
        guard let offered else { return }
        close()
        let builder = builder
        let host = UIHostingController(rootView: RouterView(addNavigationStack: false) { [weak self] router in
            Color.clear.task {
                router.showScreen(.sheet, onDidDismiss: {
                    self?.close()
                    offered.screen.makeKey()
                }, destination: { router in
                    builder.feedbackView(router: router, delegate: FeedbackDelegate(picture: offered.picture))
                })
            }
        })
        let window = makeWindow(host, in: offered.scene)
        window.makeKeyAndVisible()
        self.window = window
        isWriting = true
    }

    private func makeWindow(_ host: UIViewController, in scene: UIWindowScene) -> UIWindow {
        host.view.backgroundColor = .clear
        let window = UIWindow(windowScene: scene)
        window.backgroundColor = .clear
        window.windowLevel = .normal + 1
        window.rootViewController = host
        return window
    }

    private func close() {
        timer?.cancel()
        window?.isHidden = true
        window = nil
        offered = nil
        isWriting = false
    }
}

private extension UIWindow {
    func drawnPicture() -> UIImage {
        UIGraphicsImageRenderer(bounds: bounds).image { _ in
            drawHierarchy(in: bounds, afterScreenUpdates: false)
        }.fittedForFeedback()
    }
}

/// The offer itself: the picture, what it is for, and a way to put it away.
struct ScreenshotOfferView: View {
    let picture: UIImage
    let onSend: () -> Void
    let onClose: () -> Void

    @State private var isShown = false

    var body: some View {
        HStack(spacing: Spacing.m) {
            Button(action: onSend) {
                HStack(spacing: Spacing.m) {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFit()
                        .frame(height: PlateMetrics.actionWide)
                        .clipShape(.rect(cornerRadius: Radius.s, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Something wrong?").plateFont(.plateTitle).foregroundStyle(.inkPrimary)
                        Text("Send this screenshot as feedback").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityElement(children: .combine)
            Button(role: .close, action: onClose)
                .buttonStyle(.plain)
                .labelStyle(.iconOnly)
                .foregroundStyle(.inkSecondary)
                .frame(minWidth: PlateMetrics.target, minHeight: PlateMetrics.target)
                .contentShape(.rect)
                .accessibilityLabel("Dismiss")
        }
        .padding(.leading, Spacing.m)
        .padding(.trailing, Spacing.xs)
        .padding(.vertical, Spacing.m)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.xl, style: .continuous))
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .opacity(isShown ? 1 : 0)
        .reducedMotionAnimation(.standard, value: isShown)
        .onAppear { isShown = true }
        .task { AccessibilityNotification.Announcement(String(localized: "Something wrong? Send this screenshot as feedback.")).post() }
    }
}

#Preview {
    ScreenshotOfferView(picture: UIImage(named: "SplashScreen") ?? UIImage(), onSend: { }, onClose: { })
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.canvas)
}

private struct OffersScreenshots: ViewModifier {
    @State var offer: ScreenshotOffer

    func body(content: Content) -> some View {
        content
            .onNotificationReceived(name: UIApplication.userDidTakeScreenshotNotification) { _ in offer.onScreenshotTaken() }
            .onNotificationReceived(name: UIApplication.didBecomeActiveNotification) { _ in offer.onBecameActive() }
    }
}

extension Utilities {
    /// From TestFlight or Xcode. `isTestFlight` alone is false in the simulator, whose receipt has another name.
    static var isTestBuild: Bool {
        #if DEV || MOCK
        true
        #else
        isTestFlight
        #endif
    }
}

extension View {
    /// Only where the app came from TestFlight or Xcode: in the store, a screenshot is mostly for a friend.
    @ViewBuilder
    func offersScreenshotsAsFeedback(builder: CoreBuilder, isTestBuild: Bool = Utilities.isTestBuild) -> some View {
        if isTestBuild {
            modifier(OffersScreenshots(offer: ScreenshotOffer(builder: builder)))
        } else {
            self
        }
    }
}
