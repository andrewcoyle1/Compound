//
//  FeedbackView.swift
//  Compound
//
//  Tell us what went wrong, with a picture. Everything that will be sent is on the page, and the picture
//  can be taken out, because a screen of this app can show a weight, a meal or a photo.
//

import PhotosUI
import SwiftUI

struct FeedbackDelegate {
    /// The screen it is about. Nil from Settings, where there is none yet.
    var picture: UIImage?

    var eventParameters: [String: Any]? { ["from_screenshot": picture != nil] }
}

struct FeedbackView: View {

    @State var presenter: FeedbackPresenter
    let delegate: FeedbackDelegate

    @State private var pickedPhoto: PhotosPickerItem?

    /// The picture's height on the page.
    private static let pictureHeight: CGFloat = 280

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "Send Feedback"), detail: String(localized: "It goes by email to \(Constants.supportEmail)"))
            TextPlate(title: "What happened?", text: $presenter.text, prompt: "What you did, and what you expected", lines: 4...12)
            if let picture = presenter.picture {
                card(picture).transition(.opacity)
            } else {
                photoPicker("Add a Picture").buttonStyle(.plateQuietWide)
                if Utilities.isTestFlight {
                    Text("Or take a screenshot on any screen, and send it from there.")
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                }
            }
            facts
            if !presenter.hasMail {
                InlineMessage(.info, String(localized: "Mail isn't set up on this device, so you choose the app to send it from. Send it to \(Constants.supportEmail)."))
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .reducedMotionAnimation(.plate, value: presenter.picture == nil)
        .footAction(String(localized: "Send"), isEnabled: presenter.canSend) { presenter.onSendPressed() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }
            }
        }
        .interactiveDismissDisabled(presenter.hasUnsavedWords)
        .sheet(item: $presenter.mail) { report in
            FeedbackMailView(report: report) { presenter.onMailFinished($0) }
                .ignoresSafeArea()
        }
        .onChange(of: pickedPhoto) { _, picked in
            guard let picked else { return }
            pickedPhoto = nil
            Task { await presenter.onPhotoPicked(picked) }
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    private func photoPicker(_ title: LocalizedStringResource) -> some View {
        PhotosPicker(selection: $pickedPhoto, matching: .images) { Label(title, systemImage: Symbol.photo) }
    }

    private func card(_ picture: UIImage) -> some View {
        VStack(spacing: Spacing.m) {
            Image(uiImage: picture)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: Radius.m, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Radius.m, style: .continuous).strokeBorder(.quietFill) }
                .frame(maxHeight: Self.pictureHeight)
                .accessibilityLabel("The picture that will be sent")
            Text("This picture is sent too. Take it out if it shows something you'd rather keep to yourself.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            AdaptiveStack(spacing: Spacing.s) {
                Button("Take It Out", systemImage: Symbol.delete) { presenter.onRemovePicturePressed() }
                photoPicker("Change")
            }
            .buttonStyle(.plateQuiet)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity)
        .plateSurface()
    }

    private var facts: some View {
        PlateRows(title: String(localized: "Sent With It"), note: String(localized: "Nothing you logged is sent, apart from what the picture shows.")) {
            ValueRow(name: String(localized: "Version"), value: presenter.facts.version)
            ValueRow(name: String(localized: "Device"), value: presenter.facts.device)
            ValueRow(name: String(localized: "System"), value: presenter.facts.system)
            ValueRow(name: String(localized: "Language"), value: presenter.facts.language)
            ValueRow(name: String(localized: "Date and Time"), value: presenter.facts.date.formatted(date: .abbreviated, time: .shortened))
        }
    }
}

extension CoreBuilder {
    func feedbackView(router: AnyRouter, delegate: FeedbackDelegate) -> some View {
        FeedbackView(
            presenter: FeedbackPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showFeedbackView(delegate: FeedbackDelegate) {
        router.showScreen(.sheet) { router in
            builder.feedbackView(router: router, delegate: delegate)
        }
    }
}

#Preview("From Settings") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.feedbackView(router: router, delegate: FeedbackDelegate())
    }
}

#Preview("With a screenshot") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.feedbackView(router: router, delegate: FeedbackDelegate(picture: UIImage(named: "SplashScreen")))
    }
}
