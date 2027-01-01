//
//  FeedbackMailView.swift
//  Compound
//

import MessageUI
import SwiftUI

/// Apple's own mail sheet, filled in. The person can still change or cancel it there.
struct FeedbackMailView: UIViewControllerRepresentable {
    enum Outcome { case sent, saved, cancelled, failed }

    let report: FeedbackReport
    let onFinish: @MainActor (Outcome) -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([Constants.supportEmail])
        controller.setSubject(report.subject)
        controller.setMessageBody(report.body, isHTML: false)
        if let data = report.pictureData {
            controller.addAttachmentData(data, mimeType: "image/jpeg", fileName: "screenshot.jpg")
        }
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    @MainActor
    final class Coordinator: NSObject, @MainActor MFMailComposeViewControllerDelegate {
        private let onFinish: @MainActor (Outcome) -> Void

        init(onFinish: @escaping @MainActor (Outcome) -> Void) { self.onFinish = onFinish }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            switch result {
            case .sent: onFinish(.sent)
            case .saved: onFinish(.saved)
            case .cancelled: onFinish(.cancelled)
            default: onFinish(.failed)
            }
        }
    }
}
