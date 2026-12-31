//
//  CoachBlock+Mocks.swift
//  Compound
//

import Foundation

private struct MockDrawing {
    let component: String
    let fallback: String
    let props: [String: CoachJSON]
}

extension CoachBlock {

    /// One of every drawing, for previews and the Mock scheme.
    static func mocks(answerId: String, day: Date) -> [CoachBlock] {
        let points: [CoachJSON] = (0..<28).map { index in
            .object([
                "x": .string(day.addingDays(index - 27).dayKey),
                "y": .number(73.1 - 0.03 * Double(index) + (index.isMultiple(of: 3) ? 0.3 : -0.2))
            ])
        }
        let trend: [CoachJSON] = (0..<28).map { index in
            .object(["x": .string(day.addingDays(index - 27).dayKey), "y": .number(73.1 - 0.03 * Double(index))])
        }
        let rows = [("calories", 1640, 2200, "kcal"), ("protein", 98, 160, "g"), ("carbs", 180, 240, "g"), ("fat", 52, 70, "g")].map { row in
            CoachJSON.object(["nutrient": .string(row.0), "value": .integer(row.1), "target": .integer(row.2), "unit": .string(row.3)])
        }
        let drawings = [
            MockDrawing(
                component: "TrendChart", fallback: "Weight trend over four weeks: 73.1 to 72.3 kg.",
                props: ["metric": .string("weight"), "points": .array(points), "trend": .array(trend), "unit": .string("kg")]
            ),
            MockDrawing(
                component: "TargetBars", fallback: "Food so far: 1,640 of 2,200 kcal, 98 of 160 g protein, 180 of 240 g carbs, 52 of 70 g fat.",
                props: ["day": .string(day.dayKey), "rows": .array(rows)]
            ),
            MockDrawing(
                component: "StatRow", fallback: "Expenditure 2,480 kcal, weekly change -0.3 kg.",
                props: ["stats": .array([
                    .object(["key": .string("expenditure"), "value": .integer(2480), "unit": .string("kcal")]),
                    .object(["key": .string("weight_rate_per_week"), "value": .number(-0.3), "unit": .string("kg_per_week")])
                ])]
            ),
            MockDrawing(
                component: "Actions", fallback: "Log weight. View weight trend.",
                props: ["actions": .array([
                    .object(["kind": .string("log_weight")]),
                    .object(["kind": .string("open_metric"), "metric": .string("weight")])
                ])]
            ),
            MockDrawing(
                component: "FollowUps", fallback: "Is my protein high enough?",
                props: ["questions": .array([.string("How much should I eat to lose faster?"), .string("Is my protein high enough?")])]
            )
        ]
        return drawings.enumerated().map { index, drawing in
            mock(id: "\(answerId)-\(index)", component: drawing.component, props: drawing.props, fallback: drawing.fallback, day: day)
        }
    }

    static func mock(id: String = "surface", component: String, props: [String: CoachJSON], data: CoachJSON = .object([:]), fallback: String = "In words", day: Date = .now) -> CoachBlock {
        let version = CoachJSON.string("v0.9")
        let surface = CoachJSON.string(id)
        let root = CoachJSON.object(props.merging(["id": .string("root"), "component": .string(component)]) { _, new in new })
        return CoachBlock(surfaceId: id, kind: component, asOf: day.dayKey, fallback: fallback, messages: [
            .object(["version": version, "createSurface": .object(["surfaceId": surface, "catalogId": .string("compound.coach.v1")])]),
            .object(["version": version, "updateComponents": .object(["surfaceId": surface, "components": .array([root])])]),
            .object(["version": version, "updateDataModel": .object(["surfaceId": surface, "path": .string("/"), "value": data])])
        ])
    }
}
