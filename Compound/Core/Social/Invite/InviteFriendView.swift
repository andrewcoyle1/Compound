//
//  InviteFriendView.swift
//  Compound
//

import CoreImage.CIFilterBuiltins
import SwiftUI

@Observable
@MainActor
final class InviteFriendPresenter {
    private let interactor: InviteLinkInteractor
    private let router: ShareSheetRouter

    private(set) var invite: InviteModel?
    private(set) var isLoading = false
    private(set) var failures = 0
    private(set) var isCopied = false

    init(interactor: InviteLinkInteractor, router: ShareSheetRouter) {
        self.interactor = interactor
        self.router = router
    }

    /// Two groups of four, which are easier to read out than eight letters.
    var codeLines: [String] {
        guard let code = invite?.code else { return [] }
        return [String(code.prefix(4)), String(code.dropFirst(4))].filter { !$0.isEmpty }
    }

    func onAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "InviteFriendView_Appear"))
    }

    func load() async {
        guard invite == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            invite = try await interactor.myInvite()
        } catch {
            interactor.trackEvent(eventName: "InviteFriendView_Load_Fail", parameters: error.eventParameters, type: .warning)
            failures += 1
        }
    }

    func onSendPressed() {
        guard let invite else { return }
        interactor.trackEvent(eventName: "InviteFriendView_Send_Press", parameters: nil, type: .analytic)
        router.showShareSheet(items: [invite.shareMessage])
    }

    func onCopyPressed() {
        guard let invite else { return }
        interactor.trackEvent(eventName: "InviteFriendView_Copy_Press", parameters: nil, type: .analytic)
        interactor.playHaptic(option: .success)
        UIPasteboard.general.string = invite.code
        isCopied = true
    }
}

/// Your own code, large enough to read across a gym, and the same thing to scan or send.
struct InviteFriendView: View {
    @State var presenter: InviteFriendPresenter

    private static let code: CGFloat = 176

    var body: some View {
        PlanPage(title: String(localized: "Invite a Friend"), subtitle: "") {
            if let invite = presenter.invite {
                VStack(spacing: Spacing.l) {
                    VStack(spacing: 0) {
                        Text("They type this in").plateFont(.plateTitle).foregroundStyle(.inkSecondary)
                        ForEach(presenter.codeLines, id: \.self) { line in
                            Text(verbatim: line).plateFont(.figureHuge).lineLimit(1).minimumScaleFactor(0.5)
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel("Your code")
                    // Letter by letter: a code isn't a word.
                    .accessibilityValue(invite.code.map(String.init).joined(separator: " "))
                    if let image = QRCode.image(for: invite.link.absoluteString) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: Self.code, height: Self.code)
                            .padding(Spacing.l)
                            // A camera reads black on white, so this one stays white in dark.
                            .background(.white, in: .rect(cornerRadius: Radius.xl, style: .continuous))
                            .accessibilityLabel("A code to scan with their camera")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.l)
                ProgressNote(
                    symbol: Symbol.friends,
                    title: String(localized: "You ask to follow each other"),
                    detail: String(localized: "Works for \(invite.maxUses) people. A private profile has to accept first.")
                )
                ProgressNote(
                    symbol: Symbol.inviteCode,
                    title: String(localized: "They need the app first"),
                    detail: String(localized: "The link and the code to scan only open on a phone with Compound on it.")
                )
            } else if presenter.failures > 0 {
                ErrorPlate(
                    title: String(localized: "Your code isn’t here yet"),
                    detail: String(localized: "It needs a connection the first time."),
                    isRetrying: presenter.isLoading,
                    failures: presenter.failures,
                    onRetry: { Task { await presenter.load() } }
                )
            } else {
                LoadingPlates(count: 1, height: PlateMetrics.chartHeight)
            }
        }
        .footActions(foldsBesideTab: true) {
            HStack(spacing: Spacing.s) {
                Button("Send the Link", systemImage: Symbol.share) { presenter.onSendPressed() }
                    .buttonStyle(.platePrimaryWide)
                Button(
                    presenter.isCopied ? String(localized: "Copied") : String(localized: "Copy the Code"),
                    systemImage: presenter.isCopied ? Symbol.selected : Symbol.copy
                ) { presenter.onCopyPressed() }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
                    .leftOutWhenFolded()
            }
            .disabled(presenter.invite == nil)
        }
        .onAppear { presenter.onAppear() }
        .task { await presenter.load() }
    }
}

enum QRCode {
    /// Black on clear, one point to a square; draw it without smoothing.
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage, let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}

extension CoreBuilder {
    func inviteFriendView(router: AnyRouter) -> some View {
        InviteFriendView(presenter: InviteFriendPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showInviteFriendView() {
        router.showScreen(.push) { router in builder.inviteFriendView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { builder.inviteFriendView(router: $0) }
}
