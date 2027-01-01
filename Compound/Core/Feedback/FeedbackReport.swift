//
//  FeedbackReport.swift
//  Compound
//
//  What a person sends about the app: their words, a picture if they leave one in, and the few facts that
//  help to find the fault. It is an email from their own account, so nothing goes through our servers.
//

import UIKit

/// The facts sent with it. All of them are on the screen before it is sent.
struct FeedbackFacts: Equatable {
    var version: String
    var device: String
    var system: String
    var language: String
    var date: Date

    @MainActor
    static func current(now: Date = .now) -> FeedbackFacts {
        FeedbackFacts(
            version: "\(Utilities.appVersion ?? "") (\(Utilities.buildNumber ?? ""))",
            device: Utilities.modelIdentifier,
            system: "\(Utilities.systemName) \(Utilities.systemVersion)",
            language: Locale.preferredLanguages.first ?? Locale.current.identifier,
            date: now
        )
    }
}

struct FeedbackReport: Identifiable {
    /// The long side of the picture that is sent, in pixels. Compound's own choice: enough to read small words.
    static let longestSide: CGFloat = 2_400

    let id = UUID()
    let text: String
    let picture: UIImage?
    let facts: FeedbackFacts

    /// In English whoever sends it, so that they sort together in the inbox.
    var subject: String { "Compound feedback \(facts.version)" }

    var body: String {
        """
        \(text.trimmingCharacters(in: .whitespacesAndNewlines))

        ---
        Version: \(facts.version)
        Device: \(facts.device)
        System: \(facts.system)
        Language: \(facts.language)
        Time: \(facts.date.formatted(.iso8601))
        """
    }

    /// For an app that isn't Mail, which isn't told where it goes.
    var sharedText: String { "To: \(Constants.supportEmail)\n\(subject)\n\n\(body)" }

    /// Made again from its pixels, which leaves out where a photo was taken.
    var pictureData: Data? { picture?.jpegData(compressionQuality: 0.8) }
}

extension UIImage {
    /// No larger than a feedback picture needs to be.
    func fittedForFeedback() -> UIImage {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        let ratio = FeedbackReport.longestSide / max(pixels.width, pixels.height, 1)
        guard ratio < 1 else { return self }
        return preparingThumbnail(of: CGSize(width: pixels.width * ratio, height: pixels.height * ratio)) ?? self
    }
}
