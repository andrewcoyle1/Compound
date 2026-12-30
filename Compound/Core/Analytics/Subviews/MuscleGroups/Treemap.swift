//
//  Treemap.swift
//  Compound
//

import SwiftUI

/// Fills a rectangle with one tile for each value, as near to square as they go, the largest first.
/// (The "squarified" layout: Bruls, Huizing and van Wijk, 2000.)
enum Treemap {
    /// `values` are positive and go from the largest down. The tiles come back in the same order.
    static func tiles(_ values: [Double], in bounds: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, bounds.width > 0, bounds.height > 0 else { return values.map { _ in .zero } }
        let scale = Double(bounds.width * bounds.height) / total
        var areas = ArraySlice(values.map { $0 * scale })
        var room = bounds
        var tiles: [CGRect] = []
        while !areas.isEmpty {
            let side = Double(min(room.width, room.height))
            var count = 1
            while count < areas.count, worst(areas.prefix(count + 1), side) <= worst(areas.prefix(count), side) {
                count += 1
            }
            tiles += lay(areas.prefix(count), in: &room)
            areas = areas.dropFirst(count)
        }
        return tiles
    }

    /// How far from square the worst tile of a row along `side` is. 1 is square.
    private static func worst(_ row: ArraySlice<Double>, _ side: Double) -> Double {
        let sum = row.reduce(0, +)
        guard sum > 0, side > 0, let largest = row.max(), let smallest = row.min(), smallest > 0 else { return .infinity }
        return max(side * side * largest / (sum * sum), sum * sum / (side * side * smallest))
    }

    /// Puts a row along the shorter side of what room is left, and takes that room away.
    private static func lay(_ row: ArraySlice<Double>, in room: inout CGRect) -> [CGRect] {
        let sum = row.reduce(0, +)
        let isWide = room.width >= room.height
        let depth = CGFloat(sum) / (isWide ? room.height : room.width)
        var offset: CGFloat = 0
        let tiles = row.map { area -> CGRect in
            let length = depth > 0 ? CGFloat(area) / depth : 0
            defer { offset += length }
            return isWide
                ? CGRect(x: room.minX, y: room.minY + offset, width: depth, height: length)
                : CGRect(x: room.minX + offset, y: room.minY, width: length, height: depth)
        }
        room = isWide
            ? CGRect(x: room.minX + depth, y: room.minY, width: max(0, room.width - depth), height: room.height)
            : CGRect(x: room.minX, y: room.minY + depth, width: room.width, height: max(0, room.height - depth))
        return tiles
    }
}

/// Lays its views out as a treemap of `values`, one for each view.
struct TreemapLayout: Layout {
    let values: [Double]
    var gap: CGFloat = Spacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // Each tile gives up half a gap on every side, so the outer edge gets that half back.
        let tiles = Treemap.tiles(values, in: bounds.insetBy(dx: -gap / 2, dy: -gap / 2))
        for (subview, tile) in zip(subviews, tiles) {
            let frame = tile.insetBy(dx: gap / 2, dy: gap / 2)
            subview.place(at: frame.origin, proposal: ProposedViewSize(width: max(0, frame.width), height: max(0, frame.height)))
        }
    }
}
