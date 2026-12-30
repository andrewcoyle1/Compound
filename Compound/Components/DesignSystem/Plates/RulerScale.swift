//
//  RulerScale.swift
//  Compound
//

import Foundation

/// The arithmetic behind a `Ruler`: which value is at which mark. Values are worked out from the mark's
/// number, never by adding steps up, so 0.1 kg at a time stays exact.
struct RulerScale: Equatable {
    let range: ClosedRange<Double>
    let step: Double
    /// How many marks from one number to the next.
    let marksPerNumber: Int
    /// Only these values exist, ascending, as on a rack of dumbbells. `nil` for an even scale.
    let values: [Double]?

    /// A mark for each of `values`, however far apart they are.
    init(values: [Double], marksPerNumber: Int) {
        self.values = values
        range = (values.first ?? 0)...(values.last ?? 0)
        step = 1
        self.marksPerNumber = max(1, marksPerNumber)
    }

    init(range: ClosedRange<Double>, step: Double, marksPerNumber: Int) {
        self.range = range
        self.step = max(step, .leastNonzeroMagnitude)
        self.marksPerNumber = max(1, marksPerNumber)
        values = nil
    }

    /// Body weight, a tenth at a time.
    static let bodyWeight = RulerScale(range: 20...400, step: 0.1, marksPerNumber: 10)

    var lastMark: Int {
        if let values { return max(0, values.count - 1) }
        return Int(((range.upperBound - range.lowerBound) / step).rounded(.down))
    }

    /// The mark nearest to a value, held inside the range.
    func mark(for value: Double) -> Int {
        guard value.isFinite else { return 0 }
        if let values {
            return values.indices.min { abs(values[$0] - value) < abs(values[$1] - value) } ?? 0
        }
        let held = min(max(value, range.lowerBound), range.upperBound)
        return min(lastMark, Int(((held - range.lowerBound) / step).rounded()))
    }

    func value(at mark: Int) -> Double {
        let held = min(max(mark, 0), lastMark)
        if let values { return values.isEmpty ? 0 : values[held] }
        // Rounded to a millionth, which takes off what binary fractions add: 60.300000000000004.
        return ((range.lowerBound + Double(held) * step) * 1_000_000).rounded() / 1_000_000
    }

    /// A number shows where the value itself is a whole count of numbers from zero, so a ruler from
    /// 20.5 still reads 21, 22, 23.
    func isNumbered(_ mark: Int) -> Bool {
        if values != nil { return mark % marksPerNumber == 0 }
        let steps = ((range.lowerBound / step).rounded() + Double(mark)).truncatingRemainder(dividingBy: Double(marksPerNumber))
        return abs(steps) < 0.5
    }

    /// Where a value sits between the marks, for a dot or a band on the ruler.
    func position(of value: Double) -> Double {
        if values != nil { return Double(mark(for: value)) }
        return (min(max(value, range.lowerBound), range.upperBound) - range.lowerBound) / step
    }

    /// The marks that a width shows around a point, with one spare on each side.
    func visibleMarks(offset: CGFloat, width: CGFloat, gap: CGFloat) -> ClosedRange<Int> {
        let first = Int(((offset - width / 2) / gap).rounded(.down)) - 1
        let last = Int(((offset + width / 2) / gap).rounded(.up)) + 1
        let low = min(max(first, 0), lastMark)
        return low...max(low, min(last, lastMark))
    }
}
