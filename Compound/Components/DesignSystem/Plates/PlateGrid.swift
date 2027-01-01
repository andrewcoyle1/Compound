//
//  PlateGrid.swift
//  Compound
//

import SwiftUI

/// Plates two across, and up to four as the window widens; one across at the accessibility text sizes.
/// Those in a row are as tall as one another. Not lazy, so that a plate scrolled away and back doesn't
/// settle again.
struct PlateGrid<Content: View>: View {
    var spacing: CGFloat = PlateMetrics.gap
    /// How many across on an iPhone, for the small plates that go three or four across.
    var columns = 2
    @ViewBuilder var content: Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlateLayout(spacing: spacing, columns: columns, isLargeText: dynamicTypeSize.isAccessibilitySize) { content }
    }
}

struct PlateLayout: Layout {
    let spacing: CGFloat
    let columns: Int
    let isLargeText: Bool

    /// How many go across a width: `columns` on an iPhone, more only when each still has room, and half
    /// as many (at least one) when the text is at an accessibility size.
    static func across(_ width: CGFloat, columns: Int, isLargeText: Bool) -> Int {
        if isLargeText { return max(1, columns / 2) }
        guard columns == 2, width.isFinite else { return columns }
        return min(4, max(columns, Int(width / PlateMetrics.narrowest)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 2 * PlateMetrics.narrowest, height: 0)).width
        return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// One fewer across when a wide row would leave a single plate on the last one: four are two and two.
    /// Those that fill a phone's one row fill a wide one too.
    static func evened(_ across: Int, columns: Int, count: Int) -> Int {
        guard across > columns else { return across }
        if count == columns { return columns }
        guard count > across, count % across == 1, count % (across - 1) != 1 else { return across }
        return across - 1
    }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let across = Self.evened(
            Self.across(width, columns: columns, isLargeText: isLargeText), columns: columns, count: subviews.count
        )
        let cell = max(0, (width - spacing * CGFloat(across - 1)) / CGFloat(across))
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }
        var top: CGFloat = 0
        var frames: [CGRect] = []
        for first in stride(from: 0, to: heights.count, by: across) {
            let row = heights[first..<min(first + across, heights.count)]
            let height = row.max() ?? 0
            for column in 0..<row.count {
                frames.append(CGRect(x: CGFloat(column) * (cell + spacing), y: top, width: cell, height: height))
            }
            top += height + spacing
        }
        return frames
    }
}
