//
//  OpenFoodFactsDecodingTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A barcode lookup's product, decoded the way `ProductionOpenFoodFactsService` does it.
@MainActor
struct OpenFoodFactsDecodingTests {

    /// Trimmed from `api/v2/product/5010029000061.json` (Weetabix Original).
    private let weetabix = Data("""
    {"code":"5010029000061","status":1,"product":{
      "product_name":"Weetabix Original","brands":"Weetabix Limited","serving_size":"2 biscuits (37.5 g)","serving_quantity":37.5,
      "nutriments":{"energy-kcal_100g":362,"proteins_100g":12,"carbohydrates_100g":69,"fat_100g":2,"sodium_100g":0.112,
        "iron_100g":0.012,"vitamin-b1_100g":0.0012,"vitamin-pp_100g":0.014,"vitamin-d_100g":0.0000025,"energy_unit":"kJ",
        "fiber_100g":""}
    }}
    """.utf8)

    @Test("Test Micronutrients Arrive In The App's Units")
    func testMicronutrientsArriveInTheAppsUnits() throws {
        let response = try JSONDecoder().decode(OFFBarcodeResponse.self, from: weetabix)
        let food = try #require(response.product?.toFoodModel(barcode: "5010029000061"))

        #expect(food.name == "Weetabix Original")
        #expect(food.brandName == "Weetabix Limited")
        #expect(food[.calories] == 362)
        #expect(food[.protein] == 12)
        // OFF stores grams: 0.012 g of iron is 12 mg, 0.0000025 g of vitamin D is 2.5 mcg.
        #expect(abs((food[.ironMg] ?? 0) - 12) < 1e-9)
        #expect(abs((food[.sodiumMg] ?? 0) - 112) < 1e-9)
        #expect(abs((food[.thiaminMg] ?? 0) - 1.2) < 1e-9)
        #expect(abs((food[.niacinMg] ?? 0) - 14) < 1e-9)
        #expect(abs((food[.vitaminDMcg] ?? 0) - 2.5) < 1e-9)
        // A non-numeric field is skipped rather than failing the whole product.
        #expect(food[.fiber] == nil)
    }

    /// A number can arrive as text. One in the serving used to fail the whole lookup, and one
    /// among the nutrients was dropped.
    @Test("Test Numbers Written As Text Are Read")
    func testNumbersWrittenAsTextAreRead() throws {
        let data = Data("""
        {"status":1,"product":{"product_name":"Oat Bar","serving_quantity":"30",
          "nutriments":{"energy-kcal_100g":"410","proteins_100g":" 8.5 ","fat_100g":"nan","carbohydrates_100g":"trace"}}}
        """.utf8)
        let food = try #require(try JSONDecoder().decode(OFFBarcodeResponse.self, from: data).product?.toFoodModel(barcode: "1"))

        #expect(food.servingWeight == 30)
        #expect(food[.calories] == 410)
        #expect(food[.protein] == 8.5)
        #expect(food[.fatTotal] == nil)
        #expect(food[.carbs] == nil)

        let odd = Data(#"{"status":1,"product":{"product_name":"Oat Bar","serving_quantity":"a few"}}"#.utf8)
        #expect(try JSONDecoder().decode(OFFBarcodeResponse.self, from: odd).product?.servingQuantity == nil)
    }

    @Test("Test An Unknown Barcode Has No Product")
    func testAnUnknownBarcodeHasNoProduct() throws {
        let data = Data(#"{"code":"00000001","status":0,"status_verbose":"no code or invalid code"}"#.utf8)
        let response = try JSONDecoder().decode(OFFBarcodeResponse.self, from: data)
        #expect(response.status == 0)
        #expect(response.product == nil)
    }

    /// The search is sent the user's country as OFF tags countries, so local products come first.
    @Test("Test A Region Becomes An Open Food Facts Country Tag")
    func testARegionBecomesAnOpenFoodFactsCountryTag() {
        #expect(ProductionOpenFoodFactsService.countryTag(regionCode: "IE") == "en:ireland")
        #expect(ProductionOpenFoodFactsService.countryTag(regionCode: "US") == "en:united-states")
        #expect(ProductionOpenFoodFactsService.countryTag(regionCode: "GB") == "en:united-kingdom")
    }

    private let refused = NSError(domain: "com.firebase.functions", code: 14)

    /// A country Open Food Facts won't filter by doesn't stop the search.
    @Test("Test A Refused Country Searches The World")
    func testARefusedCountrySearchesTheWorld() async throws {
        var asked: [String?] = []
        let found = try await ProductionOpenFoodFactsService.orTheWorld("en:ireland") { country in
            asked.append(country)
            if country != nil { throw refused }
            return "Crisps"
        }

        #expect(found == "Crisps")
        #expect(asked == ["en:ireland", nil])
    }

    @Test("Test A Search That Works Or Fails For Another Reason Is Asked Once")
    func testASearchIsOtherwiseAskedOnce() async throws {
        var asked: [String?] = []
        _ = try await ProductionOpenFoodFactsService.orTheWorld("en:ireland") { asked.append($0) }
        #expect(asked == ["en:ireland"])

        // With no country there is nothing wider to ask for.
        asked = []
        await #expect(throws: NSError.self) {
            try await ProductionOpenFoodFactsService.orTheWorld(nil) { country in
                asked.append(country)
                throw refused
            }
        }
        #expect(asked == [nil])

        // Signed out, the world would be refused too.
        asked = []
        await #expect(throws: NSError.self) {
            try await ProductionOpenFoodFactsService.orTheWorld("en:ireland") { country in
                asked.append(country)
                throw NSError(domain: "com.firebase.functions", code: 16)
            }
        }
        #expect(asked == ["en:ireland"])
    }

    @Test("Test A Brand Loses Its Language Tag")
    func testABrandLosesItsLanguageTag() {
        #expect(ProductionOpenFoodFactsService.brandName("xx:Tayto") == "Tayto")
        #expect(ProductionOpenFoodFactsService.brandName("xx:heinz, en:Member's Mark") == "heinz, Member's Mark")
        #expect(ProductionOpenFoodFactsService.brandName("Weetabix Limited") == "Weetabix Limited")
        #expect(ProductionOpenFoodFactsService.brandName("") == nil)
        #expect(ProductionOpenFoodFactsService.brandName(nil) == nil)
    }
}
