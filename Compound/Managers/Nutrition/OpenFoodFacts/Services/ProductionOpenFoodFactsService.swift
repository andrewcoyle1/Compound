//
//  ProductionOpenFoodFactsService.swift
//  Compound
//
//  Created by Andrew Coyle on 12/03/2026.
//

import Foundation
import FirebaseFunctions

final class ProductionOpenFoodFactsService: OpenFoodFactsService {
    private let session = URLSession.shared
    private let functions = Functions.functions(region: "us-central1")

    func lookupBarcode(_ code: String) async throws -> FoodModel {
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json") else {
            throw OFFError.invalidResponse
        }
        // OFF asks every app to name itself; anonymous traffic is the first to be rate-limited.
        var request = URLRequest(url: url)
        request.setValue("Compound/1.0 (iOS; contact@dialedinapp.com)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: request)
        let response = try JSONDecoder().decode(OFFBarcodeResponse.self, from: data)
        guard response.status == 1, let product = response.product, let food = product.toFoodModel(barcode: code) else {
            throw OFFError.productNotFound
        }
        return food
    }

    func searchFoods(query: String) async throws -> [FoodModel] {
        // The user's country and language, so their own shops' products come first: searching the
        // world put French apple turnovers at the top of "apple" in Ireland.
        let country = Locale.current.region.flatMap { Self.countryTag(regionCode: $0.identifier) }
        let rawProducts = try await Self.orTheWorld(country) { try await self.products(query: query, country: $0) }

        let now = Date()
        return rawProducts
            .compactMap { $0 as? [String: Any] }
            .compactMap { foodModel(from: $0, now: now) }
    }

    /// What `foodSearch` answers, in the user's language.
    private func products(query: String, country: String?) async throws -> [Any] {
        var payload: [String: Any] = ["query": query]
        if let country { payload["country"] = country }
        if let language = Locale.current.language.languageCode?.identifier {
            payload["lang"] = language
        }
        let result = try await functions.httpsCallable("foodSearch").call(payload)
        return (result.data as? [String: Any])?["products"] as? [Any] ?? []
    }

    /// Searches the country, and the whole world when Open Food Facts refuses that. Filtering by country
    /// depends on the name of a field in its index: when it was renamed every search was refused, though
    /// the same words without a country were answered.
    static func orTheWorld<Found>(_ country: String?, search: (String?) async throws -> Found) async throws -> Found {
        do {
            return try await search(country)
        } catch let error as NSError where country != nil && !Task.isCancelled
            && error.domain == FunctionsErrorDomain && error.code == FunctionsErrorCode.unavailable.rawValue {
            return try await search(nil)
        }
    }

    /// Brands as people read them. The search index names each as a tag with its language first
    /// ("xx:Tayto"), and lists several with commas.
    static func brandName(_ brands: String?) -> String? {
        let names = (brands ?? "").split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespaces).replacing(/^[a-z]{2}:/, with: "")
        }
        let shown = names.filter { !$0.isEmpty }.joined(separator: ", ")
        return shown.isEmpty ? nil : shown
    }

    /// A region as Open Food Facts tags countries: its English name, lowercased and hyphenated
    /// ("IE" is "en:ireland", "US" "en:united-states"). A name OFF spells differently simply finds
    /// nothing local, and the search falls back to the world.
    static func countryTag(regionCode: String) -> String? {
        guard let name = Locale(identifier: "en").localizedString(forRegionCode: regionCode) else { return nil }
        return "en:" + name.lowercased().replacingOccurrences(of: " ", with: "-")
    }

    /// One row of the `foodSearch` callable's payload.
    private func foodModel(from product: [String: Any], now: Date) -> FoodModel? {
        guard let name = product["name"] as? String else { return nil }
        let servingSize = product["servingSize"] as? String
        let parsed = servingSize.map { parseServingSize($0) }

        let code = product["code"] as? String
        return FoodModel(
            ingredientId: code.map { FoodModel.openFoodFactsId(barcode: $0) } ?? UUID().uuidString,
            authorId: nil,
            name: name,
            brandName: Self.brandName(product["brandName"] as? String),
            measurementMethod: .weight,
            nutrients: nutrientMap(from: product),
            barcode: code,
            servingWeight: product["servingWeight"] as? Double,
            portionSize: parsed?.portionSize,
            portionName: parsed?.portionName,
            imageURL: product["imageURL"] as? String,
            dateCreated: now,
            dateModified: now
        )
    }

    /// Pulls the per-100g nutrient fields out of a `foodSearch` payload. Extracted from
    /// `searchFoods` so that function stays inside the body-length limit.
    private func nutrientMap(from product: [String: Any]) -> NutrientMap {
        var nutrients = NutrientMap()
        func set(_ key: NutrientKey, _ field: String) {
            if let value = product[field] as? Double { nutrients[key] = value }
        }
        set(.calories, "calories")
        set(.protein, "protein")
        set(.carbs, "carbs")
        set(.fatTotal, "fatTotal")
        set(.fatSaturated, "fatSaturated")
        set(.fiber, "fiber")
        set(.sugar, "sugar")
        set(.sodiumMg, "sodiumMg")
        set(.potassiumMg, "potassiumMg")
        set(.calciumMg, "calciumMg")
        set(.ironMg, "ironMg")
        set(.vitaminAMcg, "vitaminAMcg")
        set(.vitaminB6Mg, "vitaminB6Mg")
        set(.vitaminB12Mcg, "vitaminB12Mcg")
        set(.vitaminCMg, "vitaminCMg")
        set(.vitaminDMcg, "vitaminDMcg")
        set(.vitaminEMg, "vitaminEMg")
        set(.vitaminKMcg, "vitaminKMcg")
        set(.magnesiumMg, "magnesiumMg")
        set(.zincMg, "zincMg")
        set(.biotinMcg, "biotinMcg")
        set(.copperMg, "copperMg")
        set(.folateMcg, "folateMcg")
        set(.iodineMcg, "iodineMcg")
        set(.niacinMg, "niacinMg")
        set(.thiaminMg, "thiaminMg")
        set(.caffeineMg, "caffeineMg")
        set(.chlorideMg, "chlorideMg")
        set(.seleniumMcg, "seleniumMcg")
        set(.manganeseMg, "manganeseMg")
        set(.phosphorusMg, "phosphorusMg")
        set(.riboflavinMg, "riboflavinMg")
        set(.cholesterolMg, "cholesterolMg")
        set(.pantothenicAcidMg, "pantothenicAcidMg")
        return nutrients
    }
}
