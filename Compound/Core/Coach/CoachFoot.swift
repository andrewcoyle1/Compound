//
//  CoachFoot.swift
//  Compound
//
//  The foot of the coach's screen: the field, or, when the last question can't be answered now, what
//  to do about it.
//

import SwiftUI

struct CoachFoot: View {

    @Bindable var presenter: CoachPresenter
    /// Opens the phone's own sheet for a call.
    @Environment(\.openURL) private var openURL

    var body: some View {
        if presenter.isReadOnly {
            Text("This day has ended.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
            main("Ask in Today's Chat", symbol: Symbol.nextField) { presenter.onAskInTodaysChatPressed() }
        } else if let pause = presenter.pause {
            buttons(for: pause)
        } else if presenter.kept != nil {
            if presenter.isKeptWaiting {
                other("Take It Back", symbol: Symbol.undo) { presenter.onChangeKeptPressed() }
            } else {
                main("Ask It Now", symbol: Symbol.send) { presenter.onAskKeptPressed() }
            }
        } else {
            CoachComposer(presenter: presenter)
        }
    }

    @ViewBuilder
    private func buttons(for pause: CoachPresenter.Pause) -> some View {
        switch pause {
        case .outForToday:
            main("Keep It for Tomorrow", symbol: Symbol.keep) { presenter.onKeepPressed() }
        case .waiting:
            other("Don't Send It", symbol: Symbol.close) { presenter.onDontSendPressed() }
        case .dayEnded:
            main("Go On in Today's", symbol: Symbol.nextField) { presenter.onGoOnInTodaysChatPressed() }
        case .down, .noSignal:
            main("Try Again", symbol: Symbol.regenerate) { presenter.onTryAskingAgainPressed() }
            other("Keep It for Later", symbol: Symbol.keep) { presenter.onKeepPressed() }
        case .urgent:
            main("Call Emergency Services", symbol: Symbol.call) {
                guard let url = CoachPresenter.emergencyCall else { return }
                openURL(url) { isAccepted in
                    if !isAccepted { presenter.onCallUnavailable() }
                }
            }
            other("Close") { presenter.onDontSendPressed() }
        }
    }

    private func main(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action).buttonStyle(.platePrimaryWide)
    }

    @ViewBuilder
    private func other(_ title: LocalizedStringKey, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        if let symbol {
            Button(title, systemImage: symbol, action: action).buttonStyle(PlateCanvasStyle())
        } else {
            Button(title, action: action).buttonStyle(PlateCanvasStyle())
        }
    }
}

/// The field. While the coach answers, Send is Stop.
private struct CoachComposer: View {

    @Bindable var presenter: CoachPresenter

    var body: some View {
        VStack(spacing: Spacing.s) {
            // Under the field at the largest sizes, where beside it the prompt would be cut off.
            AdaptiveStack(horizontalAlignment: .trailing, spacing: Spacing.s) {
                TextField("Ask your coach", text: $presenter.draft, axis: .vertical)
                    .plateFont(.body)
                    .lineLimit(1...5)
                    .submitLabel(.send)
                    .onSubmit { presenter.onSendPressed() }
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.m)
                    .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionStage)
                    .background(.surface, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
                if presenter.answering == nil {
                    Button("Send", systemImage: Symbol.send) { presenter.onSendPressed() }
                        .buttonStyle(CoachSendStyle(isMain: true))
                        .disabled(!presenter.canSend)
                } else {
                    Button("Stop", systemImage: Symbol.stop) { presenter.onStopPressed() }
                        .buttonStyle(CoachSendStyle(isMain: false))
                }
            }
            Text(verbatim: presenter.footnote)
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
        }
    }
}

/// Round, with the symbol alone and its words kept for VoiceOver. Orange to send, white to stop.
private struct CoachSendStyle: ButtonStyle {
    let isMain: Bool

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .plateFont(.action)
            .foregroundStyle(!isEnabled ? Color.inkTertiary : isMain ? .onAction : .inkPrimary)
            .frame(width: PlateMetrics.actionStage, height: PlateMetrics.actionStage)
            .background(isMain && isEnabled ? Color.action : .surface, in: .circle)
            .contentShape(.circle)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityShowsLargeContentViewer { configuration.label }
    }
}
