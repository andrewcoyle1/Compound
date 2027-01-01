//
//  ProgressPhotoCompareView.swift
//  Compound
//

import SwiftUI

struct ProgressPhotoCompareDelegate {
    let pair: PhotoPair
    let onShare: @MainActor () async -> Void
}

/// Two photos as large as the screen allows, with a finger to wipe between them.
///
/// ponytail: a plain view with no presenter: it reads nothing, and sharing belongs to the photos' own.
struct ProgressPhotoCompareView: View {

    private enum Stop: CaseIterable {
        case before, half, after

        var title: String {
            switch self {
            case .before: return String(localized: "Before")
            case .half: return String(localized: "Half")
            case .after: return String(localized: "After")
            }
        }

        var split: Double {
            switch self {
            case .before: return 1
            case .half: return 0.5
            case .after: return 0
            }
        }
    }

    let delegate: ProgressPhotoCompareDelegate

    @State private var split = 0.5
    @State private var isSharing = false
    @Environment(\.dismiss) private var dismiss

    private var stop: Binding<Stop?> {
        Binding(
            get: { Stop.allCases.first { $0.split == split } },
            set: { picked in
                guard let picked else { return }
                withReducedMotionAnimation(.plate) { split = picked.split }
            }
        )
    }

    var body: some View {
        let pair = delegate.pair
        ScrollView {
            VStack(spacing: Spacing.m) {
                PhotoWipe(pair: pair, split: $split, ratio: 3 / 4, showsWeight: false)
                    .settles(0)
                SegmentPills(options: Stop.allCases.map(Optional.some), selection: stop) { $0?.title ?? "" }
                    .settles(1)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .navigationTitle("Compare")
        .navigationSubtitle(Text(verbatim: pair.after.pose.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Share", systemImage: Symbol.share) {
                    isSharing = true
                    Task {
                        await delegate.onShare()
                        isSharing = false
                    }
                }
                .disabled(isSharing)
            }
        }
        .footCard(foldsBesideTab: true) {
            FootFigure(
                figure: pair.weightChange ?? pair.span,
                unit: pair.weightChange == nil ? nil : pair.weightUnit,
                detail: pair.weightChange == nil
                    ? String(localized: "between these two photos")
                    : String(localized: "between \(PhotoPair.day(of: pair.before)) and \(PhotoPair.day(of: pair.after))"),
                standsAlone: true
            ) {
                Button("Change Photos") { dismiss() }
                    .buttonStyle(.plateQuiet)
            }
        }
    }
}

/// The two side by side with their dates, for the share sheet. Fixed size: it is a picture, not a screen.
struct PhotoPairCard: View {
    let before: UIImage
    let after: UIImage
    let beforeText: String
    let afterText: String

    static let size = CGSize(width: 360, height: 270)

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            half(before, text: beforeText)
            half(after, text: afterText)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.white)
    }

    private func half(_ image: UIImage, text: String) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: (Self.size.width - Spacing.xxs) / 2, height: Self.size.height)
            .clipped()
            .overlay(alignment: .bottomLeading) { PhotoTag(day: text).padding(Spacing.s) }
    }

    @MainActor
    static func render(_ pair: PhotoPair) async -> UIImage? {
        let (beforeUrl, afterUrl) = (pair.before.imageUrl, pair.after.imageUrl)
        async let before = ShareCardRenderer.loadAvatar(beforeUrl)
        async let after = ShareCardRenderer.loadAvatar(afterUrl)
        guard let before = await before, let after = await after else { return nil }
        let renderer = ImageRenderer(content: PhotoPairCard(
            before: before,
            after: after,
            beforeText: PhotoPair.day(of: pair.before),
            afterText: PhotoPair.day(of: pair.after)
        ))
        renderer.scale = ShareCardRenderer.scale
        renderer.proposedSize = ProposedViewSize(size)
        return renderer.uiImage
    }
}

extension CoreRouter {

    func showProgressPhotoCompareView(delegate: ProgressPhotoCompareDelegate) {
        router.showScreen(.push) { _ in
            ProgressPhotoCompareView(delegate: delegate)
        }
    }
}

#Preview {
    NavigationStack {
        ProgressPhotoCompareView(
            delegate: ProgressPhotoCompareDelegate(
                pair: PhotoPair(
                    before: ProgressPhotoModel.mocks[0],
                    after: ProgressPhotoModel.mocks[1],
                    figures: ProgressFigures(weightUnit: .kilograms, lengthUnit: .centimeters, loadUnit: { _ in .kilograms })
                ),
                onShare: { }
            )
        )
    }
}
