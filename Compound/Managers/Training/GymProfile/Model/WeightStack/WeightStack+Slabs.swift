//
//  WeightStack+Slabs.swift
//  Compound
//
//  Changing a stack as it is read off the machine: the top plate, the step, how many there are, and
//  one plate that steps differently from the rest.
//

import Foundation

extension WeightStack {

    /// The most plates a stack is given by hand. A catalogue stack may have more.
    static let maxSlabs = 60

    /// The numbers printed on stacks, for a minus and a plus to move through.
    static let usualSteps: [Double] = [1, 1.25, 2, 2.5, 3, 3.5, 4, 4.5, 5, 6, 7, 7.5, 8, 9, 10, 11, 12, 12.5, 14, 15, 17.5, 20, 22.5, 25]

    static func usualStep(from value: Double, up isUp: Bool) -> Double {
        if isUp { return usualSteps.first { $0 > value + WeightStep.epsilon } ?? value }
        return usualSteps.last { $0 < value - WeightStep.epsilon } ?? value
    }

    /// The first plate, the rest moving with it.
    mutating func setTopPlate(_ weight: Double) {
        guard weight > 0 else { return }
        let slabs = pinPositions
        guard let first = slabs.first else { return }
        if weights != nil {
            weights = slabs.map { $0 - first + weight }
        } else {
            minWeight = weight
            maxWeight = weight + Double(slabs.count - 1) * increment
        }
    }

    /// Every step the same, keeping how many plates there are. An uneven stack becomes even.
    mutating func setStep(_ step: Double) {
        guard step > 0 else { return }
        let slabs = pinPositions
        let first = slabs.first ?? step
        weights = nil
        minWeight = first
        increment = step
        maxWeight = first + Double(max(slabs.count, 1) - 1) * step
    }

    mutating func setSlabCount(_ count: Int) {
        let slabs = pinPositions
        let count = min(max(count, 1), max(Self.maxSlabs, slabs.count))
        guard let first = slabs.first, let last = slabs.last else { return }
        if weights != nil {
            let step = slabs.count > 1 ? last - slabs[slabs.count - 2] : increment
            weights = count <= slabs.count
                ? Array(slabs.prefix(count))
                : slabs + (1...(count - slabs.count)).map { last + Double($0) * step }
        } else {
            minWeight = first
            maxWeight = first + Double(count - 1) * increment
        }
    }

    /// What a plate adds to the one above it; the first plate's own weight.
    func step(at index: Int) -> Double? {
        let slabs = pinPositions
        guard slabs.indices.contains(index) else { return nil }
        return index == 0 ? slabs[0] : slabs[index] - slabs[index - 1]
    }

    /// Gives the plate at `index` this step, and the same to every one under it, which is how a stack
    /// changes over: 5, 10, 15, 20, then 27, 34, 41.
    mutating func setStep(_ step: Double, from index: Int) {
        var slabs = pinPositions
        guard step > 0, slabs.indices.contains(index) else { return }
        guard index > 0 else { return setTopPlate(step) }
        for place in index..<slabs.count { slabs[place] = slabs[index - 1] + Double(place - index + 1) * step }
        weights = slabs
    }
}
