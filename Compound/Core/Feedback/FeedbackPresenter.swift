//
//  FeedbackPresenter.swift
//  Compound
//

import MessageUI
import PhotosUI
import SwiftUI

@Observable
@MainActor
class FeedbackPresenter {
    private let interactor: FeedbackInteractor
    private let router: FeedbackRouter
    let facts: FeedbackFacts
    /// Whether this phone can send from Mail. Without it the words and picture go to another app.
    let hasMail: Bool

    var text = ""
    private(set) var picture: UIImage?
    /// The mail being written, while Apple's sheet is up.
    var mail: FeedbackReport?

    init(
        interactor: FeedbackInteractor, router: FeedbackRouter, delegate: FeedbackDelegate,
        facts: FeedbackFacts = .current(), hasMail: Bool = MFMailComposeViewController.canSendMail()
    ) {
        self.interactor = interactor
        self.router = router
        self.facts = facts
        self.hasMail = hasMail
        picture = delegate.picture
    }

    private var hasWords: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// A picture alone can say it.
    var canSend: Bool { hasWords || picture != nil }

    /// Words are work. The picture is still in Photos.
    var hasUnsavedWords: Bool { hasWords }

    func onViewAppear(delegate: FeedbackDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }

    func onViewDisappear(delegate: FeedbackDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    // MARK: - The picture

    func onRemovePicturePressed() { picture = nil }

    func onPhotoPicked(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            router.showSimpleAlert(title: String(localized: "Unable to Open the Photo"), subtitle: String(localized: "Please try another one."))
            return
        }
        onPictureChosen(image)
    }

    func onPictureChosen(_ image: UIImage) { picture = image.fittedForFeedback() }

    // MARK: - Sending

    func onSendPressed() {
        guard canSend else { return }
        let report = FeedbackReport(text: text, picture: picture, facts: facts)
        interactor.trackEvent(event: Event.sendPressed(hasPicture: picture != nil, hasMail: hasMail))
        guard !hasMail else {
            mail = report
            return
        }
        // Whether it was sent from there isn't told, so the words stay until the person closes this.
        router.showShareSheet(items: [report.sharedText, report.picture as Any?].compactMap { $0 })
    }

    func onMailFinished(_ outcome: FeedbackMailView.Outcome) {
        mail = nil
        interactor.trackEvent(event: Event.mailFinished(outcome))
        switch outcome {
        case .sent:
            interactor.playHaptic(option: .success)
            interactor.showAppToast(AppToast(style: .success, message: String(localized: "Thank you. Mail is sending it.")))
            router.dismissEnvironment()
        case .saved:
            router.dismissEnvironment()
        case .cancelled:
            break
        case .failed:
            router.showSimpleAlert(title: String(localized: "Unable to Send Feedback"), subtitle: String(localized: "Please try again."))
        }
    }

    func onClosePressed() {
        guard hasUnsavedWords else {
            router.dismissEnvironment()
            return
        }
        router.showDiscardChangesDialog { [weak self] in
            Task { @MainActor in self?.router.dismissEnvironment() }
        }
    }

    enum Event: LoggableEvent {
        case onAppear(delegate: FeedbackDelegate)
        case onDisappear(delegate: FeedbackDelegate)
        case sendPressed(hasPicture: Bool, hasMail: Bool)
        case mailFinished(FeedbackMailView.Outcome)

        var eventName: String {
            switch self {
            case .onAppear: "FeedbackView_Appear"
            case .onDisappear: "FeedbackView_Disappear"
            case .sendPressed: "FeedbackView_Send_Press"
            case .mailFinished: "FeedbackView_Mail_Finish"
            }
        }

        /// Never the words or the picture.
        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let delegate), .onDisappear(let delegate): delegate.eventParameters
            case .sendPressed(let hasPicture, let hasMail): ["has_picture": hasPicture, "has_mail": hasMail]
            case .mailFinished(let outcome): ["outcome": "\(outcome)"]
            }
        }

        var type: LogType {
            if case .mailFinished(.failed) = self { return .severe }
            return .analytic
        }
    }
}
