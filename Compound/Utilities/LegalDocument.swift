//
//  LegalDocument.swift
//  Compound
//
//  The agreements the app links to, in one place. `LegalView` listed all four as buttons with
//  empty actions, `WelcomeView` linked two of them from `Constants`, and `AuthView` tried to and
//  failed — its markdown destination was the literal text `Constants.termsofServiceURL`, with no
//  interpolation, so neither link resolved to anything.
//

import Foundation

enum LegalDocument: String, CaseIterable, Identifiable {

    case termsOfService
    case privacyPolicy
    case healthDisclaimer
    case consumerHealthPrivacy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .termsOfService:        return String(localized: "Terms of Service")
        case .privacyPolicy:         return String(localized: "Privacy Policy")
        case .healthDisclaimer:      return String(localized: "Health Disclaimer")
        case .consumerHealthPrivacy: return String(localized: "Consumer Health Privacy")
        }
    }

    // Pending: The four addresses behind this are placeholders in `Constants`; replace them there with the documents published on the owner's website before release.
    /// ⚠️ These are placeholders pointing at apple.com, inherited from `Constants.termsofServiceURL`
    /// and `privacyPolicyURL`. They must be replaced with the real published documents before
    /// release: the App Store requires a working privacy policy link. Until then there is no link,
    /// because one that opens somebody else's homepage is worse than none.
    var url: URL? { Self.published(urlString) }

    static func published(_ address: String) -> URL? {
        guard let url = URL(string: address), let host = url.host(), host != "www.apple.com" else { return nil }
        return url
    }

    /// "By continuing, you agree to our Terms of Service and Privacy Policy", with both as links. Nil until both are
    /// published. The links are read after the words are translated: inside a `Text` with the addresses put in, the
    /// whole stays plain words that nobody can tap.
    static func agreement(terms: URL? = Self.termsOfService.url, privacy: URL? = Self.privacyPolicy.url) -> AttributedString? {
        guard let terms = terms?.absoluteString, let privacy = privacy?.absoluteString else { return nil }
        let words = String(localized: "By continuing, you agree to our [Terms of Service](\(terms)) and [Privacy Policy](\(privacy))")
        return try? AttributedString(markdown: words)
    }

    private var urlString: String {
        switch self {
        case .termsOfService:        return Constants.termsofServiceURL
        case .privacyPolicy:         return Constants.privacyPolicyURL
        case .healthDisclaimer:      return Constants.healthDisclaimerURL
        case .consumerHealthPrivacy: return Constants.consumerHealthPrivacyURL
        }
    }
}
