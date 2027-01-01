//
//  MeasureView.swift
//  Compound
//

import SwiftUI

/// Several places in one go, each on the same ruler with last time's figure marked on it.
struct MeasureView: View {
    @State var presenter: MeasurePresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                strip
                reading
                ProgressNote(
                    title: String(localized: "The same place each time"),
                    detail: String(localized: "That matters more than the exact spot. Keep the tape level and snug, and measure at the same time of day.")
                )
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle("Measure")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { presenter.onClosePressed() }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { presenter.onAnotherDayPressed() } label: { Text("Another Day") }
        }
    }

    // MARK: - The places

    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s) {
                    ForEach(presenter.places) { place($0) }
                    if !presenter.others.isEmpty { add }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.hidden)
            .onChange(of: presenter.current) { _, new in
                withReducedMotionAnimation(.plate) { proxy.scrollTo(new, anchor: .center) }
            }
        }
        .padding(.horizontal, -Spacing.l)
    }

    private func place(_ kind: BodyMeasurementKind) -> some View {
        let isCurrent = kind == presenter.current
        let figure = presenter.doneFigure(kind)
        return Button { presenter.onPlacePicked(kind) } label: {
            VStack(spacing: 0) {
                Text(verbatim: kind.localizedName).plateFont(.noteStrong)
                if let figure { Text(verbatim: figure).plateFont(.figureMini) }
            }
            .lineLimit(1)
            .padding(.horizontal, Spacing.m)
            .frame(minWidth: 66, minHeight: 66)
            .plateSurface(isCurrent ? .picked : figure == nil ? .surface : .done, radius: PlateMetrics.keyRadius)
        }
        .buttonStyle(.platePress)
        .id(kind)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var add: some View {
        Menu {
            ForEach(presenter.others) { kind in
                Button(kind.localizedName) { presenter.onPlaceAdded(kind) }
            }
        } label: {
            Label("Another Place", systemImage: Symbol.add)
                .labelStyle(.iconOnly)
                .plateFont(.action)
                .foregroundStyle(.inkPrimary)
                .frame(width: 66, height: 66)
                .contentShape(.rect)
        }
    }

    // MARK: - The figure

    private var reading: some View {
        let last = presenter.lastTime(presenter.current)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            ProgressHeadline(
                figure: presenter.isSet ? presenter.figure(presenter.value) : "?",
                unit: presenter.unit,
                side: last.map(presenter.figure),
                sideDetail: last == nil ? nil : String(localized: "last time")
            )
            HStack(spacing: Spacing.s) {
                step(Symbol.decrease, String(localized: "Less"), -1)
                Ruler(
                    presenter.current.localizedName,
                    value: $presenter.value,
                    scale: presenter.scale,
                    lastTime: last
                ) { value in
                    "\(presenter.figure(value)) \(presenter.unit)"
                }
                // Another place is another figure to start from.
                .id(presenter.current)
                step(Symbol.add, String(localized: "More"), 1)
            }
            if !presenter.isSet {
                Text("Slide the ruler").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
    }

    private func step(_ symbol: String, _ name: String, _ marks: Int) -> some View {
        Button(name, systemImage: symbol) {
            let scale = presenter.scale
            presenter.value = scale.value(at: scale.mark(for: presenter.value) + marks)
        }
        .buttonStyle(.plateRoundOnCanvas)
        .buttonRepeatBehavior(.enabled)
    }

    // MARK: - The foot

    private var foot: some View {
        VStack(spacing: Spacing.s) {
            if let next = presenter.next {
                Button("Skip \(presenter.current.localizedName)", systemImage: Symbol.skip) { presenter.onSkipPressed() }
                    .buttonStyle(PlateCanvasStyle())
                Button("Save, Then \(next.localizedName)", systemImage: Symbol.selected) { Task { await presenter.onSavePressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.isSet)
            } else {
                Button("Save and Finish", systemImage: Symbol.selected) { Task { await presenter.onSavePressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.isSet)
            }
        }
        .disabled(presenter.isSaving)
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
    }
}

extension BodyMeasurementKind {
    /// "Left Bicep", in the person's language.
    var localizedName: String { String(localized: String.LocalizationValue(displayName)) }
}

extension CoreBuilder {
    func measureView(router: AnyRouter, delegate: MeasureDelegate) -> some View {
        MeasureView(
            presenter: MeasurePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showMeasureView(delegate: MeasureDelegate) {
        router.showScreen(.sheet) { router in
            builder.measureView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.measureView(router: router, delegate: MeasureDelegate())
    }
}
