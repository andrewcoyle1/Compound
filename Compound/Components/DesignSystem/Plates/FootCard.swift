//
//  FootCard.swift
//  Compound
//
//  The card at the foot of a screen: the figure that matters, and the button to act on it.
//
//  `footCard` is the only place that decides how the card meets Apple's tab bar. It is a bottom safe
//  area inset whose surface runs on behind the bar, so the bar stays the system's own, scrolling
//  content ends clear of the card, and the card and bar read as one. The system's slot above the bar,
//  `tabViewBottomAccessory`, is one low capsule that can't hold a 42 point figure, and the workout or
//  draft meal under way already uses it. To try another way, change it here.
//

import SwiftUI

extension View {
    /// Puts `content` on the card at the screen's foot. When a task takes over, change what is in it and
    /// the card springs to its new height; `phase` says when that is.
    func footCard<Phase: Equatable, Content: View>(phase: Phase, @ViewBuilder content: () -> Content) -> some View {
        modifier(FootCardModifier(phase: phase, card: content()))
    }

    func footCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        footCard(phase: 0, content: content)
    }

    /// One thing to finish, across the foot of a form or a sheet.
    func footAction(_ title: String, symbol: String? = nil, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        footActions {
            Button(action: action) {
                HStack(spacing: Spacing.s) {
                    if let symbol { Image(systemName: symbol) }
                    Text(verbatim: title)
                }
            }
            .buttonStyle(.platePrimaryWide)
            .disabled(!isEnabled)
        }
    }

    /// Buttons held at the foot of a form or a sheet, on the canvas's own color, so that what scrolls
    /// under them fades out instead of showing through.
    func footActions<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Spacing.m, content: content)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.s)
                .frame(maxWidth: .infinity)
                .background {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [Color.canvas.opacity(0), .canvas], startPoint: .top, endPoint: .bottom)
                            .frame(height: Spacing.l)
                        Color.canvas
                    }
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
                }
        }
    }
}

private struct FootCardModifier<Phase: Equatable, Card: View>: ViewModifier {
    let phase: Phase
    let card: Card

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            card
                .padding(.horizontal, PlateMetrics.footPadding)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.m)
                .frame(maxWidth: ContentWidth.readable)
                .frame(maxWidth: .infinity)
                .background { FootSurface() }
                .reducedMotionAnimation(.plate, value: phase)
        }
    }
}

/// What a tab's foot card holds: a figure, one line on what it is, up to two round quiet buttons and
/// the main one. At the accessibility sizes the buttons go under the figure.
struct FootFigure<Actions: View>: View {
    let figure: String
    var unit: String?
    let detail: String
    var method: MethodInfo?
    @ViewBuilder var actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
            : AnyLayout(HStackLayout(spacing: Spacing.m))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                Figure(figure, unit: unit, font: .footFigure)
                    // Any larger and the card would leave too little of the screen.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: detail)
                        .plateFont(.detailStrong)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if let method { MethodInfoButton(method, color: .inkSecondary) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spacing.s) { actions }
                // The buttons take their width first: the figure can shrink, and "Log" can't.
                .layoutPriority(1)
        }
    }
}
