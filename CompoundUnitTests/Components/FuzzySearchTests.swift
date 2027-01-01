//
//  FuzzySearchTests.swift
//  CompoundUnitTests
//

import Testing
@testable import Compound

/// The rule every search field shares. The cases of `mobile/src/search.test.ts` are here too.
struct FuzzySearchTests {

    private func find(_ query: String, in names: [String]) -> [String] {
        FuzzySearch.search(names, for: query) { [[$0]] }
    }

    @Test("The closest match comes first")
    func closestFirst() {
        #expect(find("bench", in: ["Incline Bench Press", "Bench", "Bench Press", "Workbench"])
            == ["Bench", "Bench Press", "Incline Bench Press", "Workbench"])
    }

    @Test("Typos are forgiven: dropped, added, changed and swapped letters", arguments: [
        ("bnch prss", "Bench Press"), ("deadlfit", "Deadlift"), ("bannana", "Banana"), ("chikcen", "Chicken"),
        ("steka", "Steak"), ("sqaut", "Squat"), ("yoghurt", "Yogurt"), ("brocolli", "Broccoli"),
        ("benhc prs", "Bench Press"), ("jamom", "Jamón"), ("пицца", "Пицца"), ("пицац", "Пицца")
    ])
    func typos(query: String, name: String) {
        #expect(find(query, in: ["Seated Row", "Salad", name]) == [name])
    }

    @Test("A short query matches only as typed, and a long one only with few typos", arguments: ["sqat", "deedlofd", "bxnhc prz"])
    func tooFarOff(query: String) {
        #expect(find(query, in: ["Seated Row", "Deadlift", "Bench Press"]).isEmpty)
    }

    @Test("What matches as typed comes before what has a typo, then fewer typos first")
    func typedBeforeTypos() {
        #expect(find("chilli", in: ["Chili", "Green Chilli"]) == ["Green Chilli", "Chili"])
        #expect(find("deadlift", in: ["Dedlft", "Deadlif", "Romanian Deadlift"]) == ["Romanian Deadlift", "Deadlif", "Dedlft"])
    }

    @Test("Case, accents and punctuation don't matter", arguments: ["CAFE-AU", "café au", "  cafe   au "])
    func caseAccentsPunctuation(query: String) {
        #expect(find(query, in: ["Café au Lait", "Tea"]) == ["Café au Lait"])
    }

    @Test("Text comes down to lowercase letters, numbers and single spaces")
    func normalized() {
        #expect(FuzzySearch.normalized("  Jalapeño & Nan's 1.5% ") == "jalapeno nan s 1 5")
        #expect(FuzzySearch.normalized(" - ").isEmpty)
    }

    @Test("An earlier field counts for more, and equals keep the order they came in")
    func fields() {
        let items = [("Row", "curl"), ("Curl", ""), ("Hammer Curl", ""), ("Preacher Curl", "")]
        let found = FuzzySearch.search(items, for: "curl") { [[$0.0], [$0.1]] }
        #expect(found.map(\.0) == ["Curl", "Hammer Curl", "Preacher Curl", "Row"])
    }

    @Test("A blank search finds nothing, and narrows nothing")
    func blank() {
        #expect(find("  ", in: ["Curl"]).isEmpty)
        #expect(find(" - ", in: ["Curl"]).isEmpty)
        #expect(FuzzySearch.narrow(["Curl", "Row"], to: "  ") { [[$0]] } == ["Curl", "Row"])
        #expect(FuzzySearch.narrow(["Curl", "Row"], to: "-") { [[$0]] }.isEmpty)
    }

    @Test("A list in its own order keeps it, with typos only when nothing matches as typed")
    func asListed() {
        func narrow(_ query: String) -> [String] {
            FuzzySearch.narrow(["Green Chilli", "Chili", "Chilli"], to: query, order: .asListed) { [[$0]] }
        }
        #expect(narrow("chilli") == ["Green Chilli", "Chilli"])
        #expect(narrow("chlili") == ["Green Chilli", "Chili", "Chilli"])
    }

    @Test("A query past 64 letters matches only as typed")
    func longQuery() {
        let long = String(repeating: "overnight oats ", count: 6)
        #expect(find(long, in: [long, "Oats"]) == [long])
        #expect(find(long + "x", in: [long]).isEmpty)
    }
}
