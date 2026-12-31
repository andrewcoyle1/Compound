//
//  GoneView.swift
//  Compound
//
//  Something a notification was about, which its owner has since deleted or stopped sharing.
//

import SwiftUI

struct GoneDelegate {
    /// Whose it was. Nil when it was the reader's own.
    var owner: UserModel?
    /// Sent to the reader, and not a workout somebody did.
    var isPlan = false
    /// Goes to the rest of what they share.
    var onSeeOthers: (@MainActor () -> Void)?
}

struct GoneView: View {
    @Environment(\.bodyFigure) private var bodyFigure

    let delegate: GoneDelegate
    let onClose: () -> Void

    private var name: String? { delegate.owner?.firstNameCalculated ?? delegate.owner?.username }

    private var detail: String {
        guard delegate.owner != nil else { return String(localized: "You deleted this workout.") }
        guard let name, !delegate.isPlan else { return String(localized: "It was removed, or is no longer shared.") }
        return String(localized: "\(name) removed this workout, or stopped sharing it.")
    }

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text(delegate.owner == nil ? "No Longer Here" : "No Longer Shared")
                    .plateFont(.figure)
                    .accessibilityAddTraits(.isHeader)
                StageMessage(detail)
                if let imageName = Constants.exerciseImageName(for: "Barbell Bench Press") {
                    Image(bodyFigure.picture(imageName))
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .grayscale(1)
                        .opacity(0.25)
                        .accessibilityHidden(true)
                }
            }
        }
        .footCard {
            VStack(spacing: Spacing.s) {
                if let onSeeOthers = delegate.onSeeOthers {
                    Button(action: onSeeOthers) {
                        Text(verbatim: name.map { String(localized: "See \($0)'s Others") } ?? String(localized: "See Their Others"))
                    }
                    .buttonStyle(.platePrimaryWide)
                }
                Button("Close", action: onClose).buttonStyle(.plateQuietWide)
            }
        }
    }
}

extension CoreRouter {
    func showGoneView(delegate: GoneDelegate) {
        router.showScreen(.push) { pushed in
            GoneView(delegate: delegate, onClose: { pushed.dismissScreen() })
        }
    }
}

#Preview {
    NavigationStack { GoneView(delegate: GoneDelegate(owner: .mock, onSeeOthers: { }), onClose: { }) }
}
