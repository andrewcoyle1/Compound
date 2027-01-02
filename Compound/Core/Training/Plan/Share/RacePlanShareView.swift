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
                .tabViewStyle(.page(indexDisplayMode: .never))
                .overlay(alignment: .bottom) { CardDots(cards: content.cards, card: $presenter.card) }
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

/// The system's page dots, in colors that show on a light screen, where the page style's own are white on pale gray.
private struct CardDots: UIViewRepresentable {
    let cards: [RacePlanShareCard]
    @Binding var card: RacePlanShareCard

    func makeUIView(context: Context) -> UIPageControl {
        let control = UIPageControl()
        control.hidesForSinglePage = true
        control.currentPageIndicatorTintColor = .tintColor
        control.pageIndicatorTintColor = .systemGray2
        control.addTarget(context.coordinator, action: #selector(Coordinator.onChange), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UIPageControl, context: Context) {
        context.coordinator.dots = self
        control.numberOfPages = cards.count
        control.currentPage = cards.firstIndex(of: card) ?? 0
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIPageControl, context: Context) -> CGSize? { uiView.intrinsicContentSize }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject {
        var dots: CardDots

        init(_ dots: CardDots) { self.dots = dots }

        @objc func onChange(_ control: UIPageControl) {
            guard dots.cards.indices.contains(control.currentPage) else { return }
            withReducedMotionAnimation(.standard) { dots.card = dots.cards[control.currentPage] }
        }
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
