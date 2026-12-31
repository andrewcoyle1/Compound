//
//  FoodPicture.swift
//  Compound
//

import SwiftUI

/// The food drawings the app comes with: Claude's own, in `Assets.xcassets/FoodArt`. A food gets one by the
/// words in its name, in English or Spanish, and none when no drawing fits.
enum FoodPicture: String, CaseIterable {
    case eggs, chicken, steak, salmon, rice, oats, pasta, bread, potato, banana, apple, berries, broccoli
    case avocado, yogurt, milk, cheese, nuts, shake, coffee, pizza, oil

    var assetName: String { "FoodArt/\(rawValue)" }

    /// What VoiceOver calls it, and what the picker says is chosen.
    var title: String {
        switch self {
        case .eggs: String(localized: "foodPicture.eggs", defaultValue: "Eggs")
        case .chicken: String(localized: "foodPicture.chicken", defaultValue: "Chicken")
        case .steak: String(localized: "foodPicture.steak", defaultValue: "Steak")
        case .salmon: String(localized: "foodPicture.salmon", defaultValue: "Salmon")
        case .rice: String(localized: "foodPicture.rice", defaultValue: "Rice")
        case .oats: String(localized: "foodPicture.oats", defaultValue: "Oats")
        case .pasta: String(localized: "foodPicture.pasta", defaultValue: "Pasta")
        case .bread: String(localized: "foodPicture.bread", defaultValue: "Bread")
        case .potato: String(localized: "foodPicture.potato", defaultValue: "Potato")
        case .banana: String(localized: "foodPicture.banana", defaultValue: "Banana")
        case .apple: String(localized: "foodPicture.apple", defaultValue: "Apple")
        case .berries: String(localized: "foodPicture.berries", defaultValue: "Berries")
        case .broccoli: String(localized: "foodPicture.broccoli", defaultValue: "Broccoli")
        case .avocado: String(localized: "foodPicture.avocado", defaultValue: "Avocado")
        case .yogurt: String(localized: "foodPicture.yogurt", defaultValue: "Yogurt")
        case .milk: String(localized: "foodPicture.milk", defaultValue: "Milk")
        case .cheese: String(localized: "foodPicture.cheese", defaultValue: "Cheese")
        case .nuts: String(localized: "foodPicture.nuts", defaultValue: "Nuts")
        case .shake: String(localized: "foodPicture.shake", defaultValue: "Shake")
        case .coffee: String(localized: "foodPicture.coffee", defaultValue: "Coffee")
        case .pizza: String(localized: "foodPicture.pizza", defaultValue: "Pizza")
        case .oil: String(localized: "foodPicture.oil", defaultValue: "Oil")
        }
    }

    init?(named name: String) {
        let words = Self.words(in: name)
        guard !words.isEmpty, Self.others.isDisjoint(with: words) else { return nil }
        // "Chicken and rice" is the chicken: the first word that has a drawing. But "peanut butter" and
        // "protein yogurt" are said in full first.
        let pairs = zip(words, words.dropFirst()).map { "\($0) \($1)" }
        if let picture = pairs.lazy.compactMap({ Self.pairs[$0] }).first {
            self = picture
        } else if let picture = words.lazy.compactMap({ Self.names[$0] }).first {
            self = picture
        } else {
            return nil
        }
    }

    private static func words(in name: String) -> [String] {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .split { !$0.isLetter }
            .map(String.init)
    }

    /// With one of these, a food is something else: apple juice is no apple.
    private static let others: Set<String> = [
        "juice", "soup", "pie", "cake", "sauce", "crisps", "chips", "chocolate", "ice", "jam", "candy", "vinegar", "salad", "stock", "broth",
        "cookie", "cookies", "muffin", "flavor", "flavour", "flavored", "flavoured", "beer", "wine", "liqueur", "tea",
        "jugo", "zumo", "sopa", "tarta", "pastel", "salsa", "mermelada", "vinagre", "ensalada", "caldo", "galleta", "galletas", "helado", "sabor", "te"
    ]

    private static let pairs: [String: FoodPicture] = [
        "peanut butter": .nuts, "almond butter": .nuts, "almond milk": .milk, "oat milk": .milk, "rice milk": .milk, "coconut milk": .milk,
        "soy milk": .milk, "milk shake": .shake, "protein powder": .shake, "protein shake": .shake, "whey protein": .shake,
        "avocado oil": .oil, "rice noodles": .pasta, "rice cakes": .bread, "cream cheese": .cheese, "cottage cheese": .cheese,
        "sweet potato": .potato, "potato bread": .bread, "banana bread": .bread, "egg noodles": .pasta, "chicken pizza": .pizza, "cheese pizza": .pizza
    ]

    private static let names: [String: FoodPicture] = {
        let words: [FoodPicture: String] = [
            .eggs: "egg eggs omelet omelette huevo huevos",
            .chicken: "chicken turkey pollo pavo",
            .steak: "steak beef sirloin ribeye mince lamb pork bistec filete ternera res cerdo cordero",
            .salmon: "salmon trout tuna cod fish trucha atun bacalao pescado",
            .rice: "rice risotto arroz quinoa couscous cuscus",
            .oats: "oats oatmeal porridge granola muesli cereal avena gachas cereales",
            .pasta: "pasta spaghetti noodles macaroni penne lasagna lasagne espaguetis fideos macarrones lasana",
            .bread: "bread toast bagel baguette sandwich pan tostada bocadillo",
            .potato: "potato potatoes fries patata patatas papa papas boniato",
            .banana: "banana bananas platano platanos",
            .apple: "apple apples manzana manzanas",
            .berries: "berries blueberries blueberry strawberries strawberry raspberries raspberry blackberries arandanos fresas frambuesas moras",
            .broccoli: "broccoli cauliflower brocoli coliflor",
            .avocado: "avocado avocados guacamole aguacate aguacates",
            .yogurt: "yogurt yoghurt skyr quark yogur",
            .milk: "milk kefir leche",
            .cheese: "cheese cheddar mozzarella parmesan feta queso",
            .nuts: "nuts almond almonds walnuts cashews peanut peanuts pistachios nueces almendras cacahuetes pistachos anacardos",
            .shake: "shake whey casein smoothie batido caseina proteina",
            .coffee: "coffee latte cappuccino espresso americano cafe",
            .pizza: "pizza calzone",
            .oil: "oil aceite"
        ]
        return words.reduce(into: [:]) { all, entry in
            for word in entry.value.split(separator: " ") { all[String(word)] = entry.key }
        }
    }()
}

extension FoodModel {
    /// The drawing its owner picked for it. A photo of its own is never beside one.
    var chosenPicture: FoodPicture? { picture.flatMap(FoodPicture.init(rawValue:)) }
}

extension RecentPick {
    /// The drawing picked for it. A recipe has none to pick.
    var picture: FoodPicture? {
        guard case .food(let food) = self else { return nil }
        return food.chosenPicture
    }
}

/// The drawing picked for a food, else its own photo, else the drawing that fits its name, else nothing.
struct FoodArt: View {
    let name: String
    var picked: FoodPicture?
    var imageUrl: String?
    var size: CGFloat = ControlSize.thumbnail

    var body: some View {
        if picked == nil, let imageUrl, !imageUrl.isEmpty {
            ImageLoaderView(urlString: imageUrl, clipShape: AnyShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous)))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else if let picture = picked ?? FoodPicture(named: name) {
            Image(picture.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    PlateGrid(columns: 4) {
        ForEach(FoodPicture.allCases, id: \.self) { picture in
            Image(picture.assetName).resizable().scaledToFit().frame(width: 64, height: 64)
        }
    }
    .padding()
    .background(Color.canvas)
}
