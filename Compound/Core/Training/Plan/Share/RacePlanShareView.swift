//
//  RacePlanShareView.swift
//  Compound
//

import SwiftUI

struct RacePlanShareView: View {
    @State var presenter: RacePlanSharePresenter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let content = presenter.content {
                TabView(selection: $presenter.card) {
                    ForEach(content.cards) { card in
                        RacePlanShareCardPage(content: content, card: card).tag(card)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: content.cards.count > 1 ? .always : .never))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .sensoryFeedback(.selection, trigger: presenter.card)
            } else {
                StageMessage(String(localized: "This week isn’t in your plan any more."))
                    .padding(Spacing.l)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .background(Color.canvas)
        .navigationTitle("Share Your Week")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
        .footActions {
            if presenter.content != nil {
                Button("Share", systemImage: Symbol.share) { presenter.onSharePressed(in: colorScheme) }
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .onAppear { presenter.onViewAppear() }
    }
}

/// The card as it will be shared, made smaller where the screen is.
private struct RacePlanShareCardPage: View {
    let content: RacePlanShareContent
    let card: RacePlanShareCard

    /// Below the card, for the dots.
    private static let dots: CGFloat = 56

    var body: some View {
        GeometryReader { space in
            let size = RacePlanShareCardView.size
            let scale = max(0.1, min(1, (space.size.width - 2 * Spacing.l) / size.width, (space.size.height - Self.dots - Spacing.l) / size.height))
            RacePlanShareCardView(content: content, card: card)
                .clipShape(.rect(cornerRadius: Radius.l, style: .continuous))
                // The card's ground can be the screen's own.
                .overlay { RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(.quietFill) }
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, Self.dots)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: content.spoken(card)))
        .accessibilityAddTraits(.isImage)
    }
}

#Preview {
    RouterView { RacePlanMomentScreen(router: $0, moment: .shareBar) }
}
