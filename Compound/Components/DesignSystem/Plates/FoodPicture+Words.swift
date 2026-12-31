//
//  FoodPicture+Words.swift
//  Compound
//

import Foundation

/// Which drawing a food's name gets, in English or Spanish.
extension FoodPicture {
    /// The drawing a name says, and nothing when none fits.
    init?(named name: String) {
        // The first part that says a food: "Chicken breast, grilled with lemon" is the chicken.
        guard let picture = Self.parts(of: name).lazy.compactMap(Self.picture(in:)).first else { return nil }
        self = picture
    }

    /// What a food with a name is shown with: an empty plate when no drawing fits, and nothing until a name is typed.
    static func shown(for name: String) -> FoodPicture? {
        FoodPicture(named: name) ?? (name.contains(where: \.isLetter) ? .plate : nil)
    }

    private struct Match {
        let picture: FoodPicture
        let isFlavor: Bool
    }

    /// The foods in one part of a name, a list for each side of an "and".
    private struct Part {
        var sides: [[Match]] = [[]]
        var isSpanish = false
    }

    /// "Chicken and rice" is the chicken, but "ham and cheese sandwich" is the sandwich.
    private static func picture(in part: Part) -> FoodPicture? {
        let sides = part.sides.filter { !$0.isEmpty }
        guard let first = sides.first, let last = sides.last else { return nil }
        return picture(in: !part.isSpanish && last.count > 1 ? last : first, isSpanish: part.isSpanish)
    }

    /// English names the food last ("strawberry yogurt"), and Spanish first ("yogur de fresa"). A word that is
    /// often only a flavor counts when nothing else does.
    private static func picture(in found: [Match], isSpanish: Bool) -> FoodPicture? {
        let foods = found.filter { !$0.isFlavor }
        let said = foods.isEmpty ? found : foods
        return (isSpanish ? said.first : said.last)?.picture
    }

    /// A name, split at its commas and where it turns to what comes with the food.
    private static func parts(of name: String) -> [Part] {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: " - ", with: ",")
            .split { ",;:()[]+/|".contains($0) }
            .flatMap { piece in parts(in: piece.split { !$0.isLetter }.map(String.init)) }
    }

    /// The longest phrase wins: "sweet potato" is no potato, and "fish and chips" is one dish.
    private static func parts(in words: [String]) -> [Part] {
        var parts: [Part] = []
        var part = Part()
        var index = 0
        while index < words.count {
            let word = words[index]
            if let (picture, length) = longestFood(in: words[index...]) {
                // "Chicken rice bowl" is the chicken: only a plain "rice bowl" gets the bowl.
                let isFlavor = (length == 1 && flavors.contains(picture)) || picture == .riceBowl
                part.sides[part.sides.count - 1].append(Match(picture: picture, isFlavor: isFlavor))
                index += length
                continue
            }
            if withWords.contains(word) {
                parts.append(part)
                part = Part()
            } else if andWords.contains(word) {
                part.sides.append([])
            } else if spanishLinks.contains(word) {
                part.isSpanish = true
            }
            index += 1
        }
        return parts + [part]
    }

    private static func longestFood(in words: ArraySlice<String>) -> (picture: FoodPicture, length: Int)? {
        for length in [4, 3, 2, 1] where words.count >= length {
            if let picture = lookUp(words.prefix(length).joined(separator: " ")) { return (picture, length) }
        }
        return nil
    }

    /// As it is said, else without its plural.
    private static func lookUp(_ said: String) -> FoodPicture? {
        if let picture = names[said] { return picture }
        for ending in ["s", "es"] where said.hasSuffix(ending) {
            if let picture = names[String(said.dropLast(ending.count))] { return picture }
        }
        return nil
    }

    private static let andWords: Set<String> = ["and", "n", "y", "e"]
    private static let withWords: Set<String> = ["with", "in", "on", "without", "con", "en", "sin"]
    private static let spanishLinks: Set<String> = ["de", "del", "al", "a", "la"]

    /// Said for the taste as often as for the food.
    private static let flavors: Set<FoodPicture> = [
        .candy, .apple, .banana, .berries, .strawberry, .raspberry, .cherries, .orange, .lemon, .lime, .grapefruit, .grapes,
        .peach, .pear, .mango, .pineapple, .coconut, .watermelon, .melon, .kiwi, .pomegranate, .dates, .raisins, .honey,
        .chocolate, .peanutButter, .nuts, .garlic, .onion, .tomato, .bellPepper, .chili, .ginger, .herbs, .spices, .butter,
        .cream, .coffee, .syrup, .sugar, .can, .bottle, .jar, .box, .pouch, .proteinPowder, .steak
    ]

    private static let names: [String: FoodPicture] = words.reduce(into: [:]) { all, entry in
        for said in entry.value.split(separator: ",") {
            all[said.trimmingCharacters(in: .whitespacesAndNewlines)] = entry.key
        }
    }

    /// Lowercase, with no accents, and no plurals that only add s or es.
    private static let words: [FoodPicture: String] = [
        .garlic: "garlic, ajo",
        .onion: "onion, shallot, spring onion, scallion, cebolla, chalota, cebolleta",
        .tomato: "tomato, tomate, jitomate",
        .cherryTomatoes: "cherry tomato, plum tomato, grape tomato, baby tomato, tomate cherry, tomates cherry, tomatito",
        .carrot: "carrot, parsnip, zanahoria, chirivia",
        .broccoli: "broccoli, tenderstem, brocoli",
        .cauliflower: "cauliflower, coliflor",
        .spinach: "spinach, kale, chard, espinaca, col rizada, acelga",
        .lettuce: "lettuce, rocket, arugula, watercress, bok choy, pak choi, salad leaves, mixed leaves, lechuga, rucula, berro",
        .cabbage: "cabbage, sauerkraut, kimchi, col, repollo, chucrut, lombarda",
        .brusselsSprouts: "brussels sprout, brussel sprout, sprout, coles de bruselas, col de bruselas",
        .bellPepper: "bell pepper, red pepper, green pepper, yellow pepper, sweet pepper, capsicum, pepper, pimiento",
        .chili: "jalapeno, chili pepper, chilli pepper, guindilla, chile, red chili, green chili, red chilli, green chilli",
        .cucumber: "cucumber, pickle, gherkin, pepino, pepinillo",
        .zucchini: "zucchini, courgette, calabacin",
        .eggplant: "eggplant, aubergine, berenjena",
        .mushroom: "mushroom, portobello, shiitake, champinon, seta, hongo",
        .corn: "corn, sweetcorn, sweet corn, maiz, elote, mazorca",
        .peas: "pea, sugar snap, mangetout, snow pea, edamame, guisante, chicharo",
        .greenBeans: "green bean, runner bean, fine bean, string bean, judia verde, judias verdes, ejote",
        .asparagus: "asparagus, esparrago",
        .celery: "celery, fennel, apio, hinojo",
        .leek: "leek, puerro",
        .potato: "potato, new potato, baked potato, jacket potato, patata, papa",
        .sweetPotato: "sweet potato, yam, boniato, batata, camote",
        .beetroot: "beet, beetroot, remolacha, betabel",
        .radish: "radish, turnip, rabano, nabo",
        .pumpkin: "pumpkin, squash, butternut squash, calabaza",
        .ginger: "ginger, turmeric, jengibre, curcuma",
        .olives: "olive, aceituna",
        .herbs: "herb, basil, parsley, cilantro, coriander, mint, thyme, rosemary, dill, oregano, hierba, albahaca, perejil, menta, tomillo, romero",
        .apple: "apple, manzana",
        .banana: "banana, plantain, platano",
        .orange: "orange, clementine, tangerine, mandarin, satsuma, naranja, mandarina",
        .lemon: "lemon, limon",
        .lime: "lime, lima",
        .grapefruit: "grapefruit, pomelo, toronja",
        .berries: """
            berries, berry, blueberry, blueberries, blackberry, blackberries, cranberry, cranberries, blackcurrant, arandano, mora,
            frutos rojos
            """,
        .strawberry: "strawberry, strawberries, fresa, frutilla",
        .raspberry: "raspberry, raspberries, frambuesa",
        .cherries: "cherry, cherries, cereza",
        .grapes: "grape, uva",
        .pear: "pear, pera",
        .peach: "peach, nectarine, apricot, melocoton, durazno, nectarina, albaricoque",
        .plum: "plum, ciruela",
        .mango: "mango, papaya",
        .pineapple: "pineapple, pina",
        .kiwi: "kiwi, kiwi fruit, kiwifruit",
        .watermelon: "watermelon, sandia",
        .melon: "melon, cantaloupe, honeydew",
        .coconut: "coconut, coco",
        .pomegranate: "pomegranate, granada",
        .fig: "fig, higo",
        .dates: "date, datil",
        .raisins: "raisin, sultana, currant, prune, dried fruit, pasas, uvas pasas, ciruelas pasas, fruta seca",
        .avocado: "avocado, guacamole, aguacate",
        .chicken: "chicken, duck, chicken thigh, chicken leg, chicken wing, drumstick, pollo, pato, muslo de pollo, alitas de pollo",
        .chickenBreast: "chicken breast, chicken fillet, turkey breast, pechuga, pechuga de pollo, pechuga de pavo, filete de pollo",
        .turkey: "turkey, roast chicken, whole chicken, pavo, pollo asado",
        .steak: "steak, beef, sirloin, ribeye, rib eye, veal, venison, brisket, bistec, filete, ternera, res, carne",
        .groundBeef: """
            mince, minced beef, beef mince, ground beef, ground turkey, ground pork, ground chicken, turkey mince, pork mince,
            lamb mince, carne picada, carne molida
            """,
        .porkChop: "pork chop, pork, lamb, lamb chop, pork loin, chuleta, cerdo, cordero, lomo",
        .ham: "ham, prosciutto, gammon, turkey slices, deli meat, jamon, fiambre",
        .bacon: "bacon, pancetta, beicon, tocino, panceta",
        .sausage: "sausage, chorizo, salami, pepperoni, bratwurst, frankfurter, salchicha, salchichon, longaniza",
        .meatballs: "meatball, albondiga",
        .nuggets: "nugget, chicken nugget, popcorn chicken, chicken strip, chicken tender, fried chicken, pollo frito, nuggets de pollo",
        .jerky: "jerky, beef jerky, biltong, cecina",
        .salmon: "salmon, trout, trucha, filete de salmon",
        .fish: """
            fish, cod, tuna, haddock, sea bass, seabass, tilapia, mackerel, sardine, anchovy, anchovies, halibut, hake, pescado, atun,
            bacalao, merluza, lubina, dorada, caballa, sardina, anchoa, filete de merluza, filete de pescado
            """,
        .shrimp: "shrimp, prawn, scampi, seafood, crab, lobster, gamba, camaron, langostino, marisco",
        .sushi: "sushi, sashimi, nigiri, maki, california roll",
        .eggs: "egg, egg white, huevo, clara de huevo",
        .boiledEgg: "boiled egg, hard boiled egg, soft boiled egg, huevo cocido, huevo duro, huevos cocidos, huevos duros",
        .tofu: "tofu, tempeh, seitan",
        .beans: "bean, kidney bean, black bean, baked bean, butter bean, alubia, frijol, judia, judias blancas",
        .chickpeas: "chickpea, chick pea, garbanzo",
        .lentils: "lentil, lenteja",
        .milk: "milk, kefir, leche",
        .plantMilk: """
            almond milk, oat milk, soy milk, soya milk, rice milk, coconut milk, plant milk, oat drink, almond drink,
            leche de almendras, leche de avena, leche de soja, leche de coco, leche de arroz, bebida vegetal, bebida de avena
            """,
        .yogurt: "yogurt, yoghurt, skyr, quark, fromage frais, yogur",
        .cheese: "cheese, cheddar, parmesan, halloumi, brie, gouda, goat cheese, queso",
        .mozzarella: "mozzarella, burrata, ricotta, feta",
        .butter: "butter, margarine, ghee, mantequilla, margarina",
        .cream: "cream, whipped cream, double cream, heavy cream, single cream, creamer, half and half, nata, crema",
        .bread: "bread, toast, sourdough, focaccia, brioche, garlic bread, pan, tostada",
        .breadRoll: "bread roll, roll, bun, ciabatta, crumpet, english muffin, panecillo, bollo",
        .baguette: "baguette, barra de pan",
        .bagel: "bagel",
        .croissant: "croissant, pain au chocolat, pastry, danish pastry, cruasan",
        .tortilla: "tortilla, flatbread, flat bread, pita, pitta, naan, chapati, roti, tortilla de trigo, tortilla de maiz",
        .crackers: "cracker, crispbread, oatcake, breadstick, galleta salada, galletas saladas",
        .riceCakes: "rice cake, corn cake, tortita de arroz, tortitas de arroz, tortitas de maiz",
        .rice: "rice, arroz con leche, paella, arroz",
        .couscous: "couscous, quinoa, bulgur, cuscus",
        .pasta: "pasta, spaghetti, macaroni, penne, fusilli, linguine, tagliatelle, ravioli, gnocchi, carbonara, mac, espagueti, macarron, noquis",
        .noodles: "noodle, ramen, udon, pad thai, pho, chow mein, lo mein, egg noodle, rice noodle, fideo",
        .oats: "oat, oatmeal, porridge, avena, gachas",
        .cereal: "cereal, cornflake, corn flake, bran flake, cheerio, weetabix",
        .granola: "granola, muesli",
        .pancakes: "pancake, crepe, tortita, panqueque",
        .waffle: "waffle, gofre",
        .flour: "flour, baking powder, cornstarch, harina, levadura, maicena",
        .mixedPlate: "mixed plate, dinner plate, meal prep, plato combinado",
        .salad: "salad, coleslaw, slaw, buddha bowl, ensalada",
        .soup: "soup, stock, broth, bouillon, gazpacho, noodle soup, sopa, caldo, crema de verduras",
        .stew: "stew, goulash, guiso, estofado",
        .curry: "curry, tikka masala, korma, chicken tikka, butter chicken, dal, dahl, biryani, madras, jalfrezi",
        .stirFry: "stir fry, salteado, fajita",
        .sandwich: "sandwich, blt, panini, toastie, bocadillo, sandwich de pollo",
        .burger: "burger, hamburger, cheeseburger, beefburger, hamburguesa",
        .hotDog: "hot dog, hotdog, perrito caliente",
        .burrito: "burrito, doner, shawarma, gyro",
        .taco: "taco",
        .pizza: "pizza, calzone",
        .lasagna: "lasagna, lasagne, moussaka, lasana, musaca",
        .fries: "french fries, fries, wedges, oven chips, patatas fritas, papas fritas",
        .skewers: "skewer, kebab, satay, souvlaki, brocheta, pincho",
        .dumplings: "dumpling, gyoza, dim sum, wonton, pierogi, spring roll, empanadilla",
        .falafel: "falafel",
        .hummus: "hummus, houmous, tzatziki, humus, hummus de garbanzo",
        .pie: "pie, tart, empanada, quiche",
        .readyMeal: "ready meal, frozen meal, microwave meal, tv dinner, plato preparado",
        .bolognese: "bolognese, ragu, bolonesa, espaguetis a la bolonesa, pasta a la bolonesa",
        .omelet: "omelet, omelette, frittata, tortilla de patata, tortilla de patatas, tortilla espanola, tortilla francesa, tortilla de huevo",
        .roastPotatoes: "roast potato, roasted potato, crispy potato, patatas asadas, patatas al horno, papas asadas, papas al horno",
        .overnightOats: "overnight oat, chia pudding, avena nocturna, pudin de chia",
        .riceBowl: "rice bowl, bol de arroz, tazon de arroz",
        .chiliBowl: "chili, chilli, chili con carne, chilli con carne",
        .risotto: "risotto",
        .friedRice: "fried rice, nasi goreng, arroz frito, arroz tres delicias",
        .macAndCheese: "mac n cheese, mac and cheese, mac cheese, macaroni and cheese, macaroni cheese, macarrones con queso",
        .roastDinner: "roast dinner, sunday roast, pot roast, sunday dinner, asado",
        .fishAndChips: "fish and chips, fish n chips, battered fish, pescado frito, pescado con patatas",
        .breakfastPlate: """
            breakfast plate, full english, full irish, english breakfast, irish breakfast, cooked breakfast, full breakfast, fry up,
            desayuno ingles, desayuno completo
            """,
        .mashedPotatoes: "mashed potato, mash, pure de patata, pure de patatas, pure de papa, pure de papas",
        .casserole: "casserole, bake, gratin, gratinado, pasta al horno",
        .wrap: "wrap",
        .scrambledEggs: "scrambled egg, egg scramble, scramble, huevos revueltos, revuelto",
        .avocadoToast: "avocado toast, avocado on toast, tostada de aguacate, tostadas de aguacate, tostada con aguacate",
        .enchiladas: "enchilada",
        .quesadilla: "quesadilla",
        .roastVegetables: """
            vegetable, veggie, veg, roast vegetable, roasted vegetable, ratatouille, verdura, verduras asadas, verduras al horno, pisto
            """,
        .smoothieBowl: "smoothie bowl, acai bowl, acai, bol de batido, bol de acai",
        .yogurtBowl: "yogurt bowl, yoghurt bowl, parfait, yogurt and granola, yogurt with granola, bol de yogur, yogur con granola",
        .frenchToast: "french toast, eggy bread, torrija, tostada francesa, tostadas francesas",
        .cottagePie: "cottage pie, shepherds pie, shepherd s pie, fish pie, pastel de carne, pastel de papa",
        .stuffedPeppers: "stuffed pepper, stuffed bell pepper, pimiento relleno, pimientos rellenos",
        .pokeBowl: "poke bowl, poke, sushi bowl",
        .chocolate: """
            chocolate, chocolate chip, chocolate bar, milk chocolate, dark chocolate, white chocolate, nutella, tableta de chocolate,
            chocolate con leche
            """,
        .proteinBar: """
            protein bar, energy bar, granola bar, cereal bar, snack bar, flapjack, nut bar, bar, barrita, barrita de proteina,
            barra de proteina, barra energetica
            """,
        .cookie: "cookie, biscuit, digestive, shortbread, galleta",
        .brownie: "brownie, fudge",
        .cake: "cake, cheesecake, gateau, tiramisu, tarta, pastel, bizcocho",
        .bananaBread: "banana bread, banana loaf, loaf cake, zucchini bread, pan de platano, bizcocho de platano",
        .energyBalls: "energy ball, protein ball, energy bite, protein bite, bliss ball, bolitas energeticas, bolitas de energia",
        .muffin: "muffin, cupcake, scone, magdalena",
        .donut: "donut, doughnut, churro",
        .iceCream: "ice cream, gelato, sorbet, frozen yogurt, frozen yoghurt, ice lolly, popsicle, helado, sorbete",
        .pudding: "pudding, custard, flan, jello, jelly, natillas, gelatina",
        .candy: "candy, candies, sweets, gummy, gummies, haribo, marshmallow, toffee, caramel, caramelo, gominola, golosina",
        .packet: "crisp, chip, potato chip, potato crisp, tortilla chip, nacho, doritos, patatas de bolsa",
        .popcorn: "popcorn, palomitas",
        .pretzel: "pretzel",
        .nuts: """
            nut, almond, walnut, cashew, peanut, pistachio, pecan, hazelnut, macadamia, trail mix, nuez, nueces, almendra, cacahuete,
            cacahuate, pistacho, anacardo, avellana, frutos secos
            """,
        .seeds: "seed, chia, flaxseed, linseed, semilla, pipas",
        .honey: "honey, miel",
        .jam: "jam, marmalade, mermelada",
        .syrup: "syrup, maple syrup, agave, golden syrup, molasses, sirope, jarabe",
        .sugar: "sugar, sweetener, stevia, azucar, edulcorante",
        .water: "water, sparkling water, coconut water, agua",
        .coffee: "coffee, latte, cappuccino, espresso, americano, flat white, mocha, cafe",
        .tea: "tea, matcha, chai, kombucha, te, infusion",
        .hotChocolate: "hot chocolate, cocoa, cacao, chocolate caliente",
        .juice: "juice, squash drink, jugo, zumo",
        .smoothie: "smoothie, batido de frutas, licuado",
        .shake: "shake, milkshake, milk shake, protein shake, batido, batido de proteina, batido de proteinas",
        .sportsDrink: "sports drink, gatorade, lucozade, electrolyte, bebida isotonica",
        .soda: """
            soda, cola, coke, pepsi, lemonade, energy drink, tonic, tonic water, ginger beer, ginger ale, soft drink, sprite, fanta,
            red bull, refresco, gaseosa, limonada, bebida energetica
            """,
        .beer: "beer, lager, ale, cider, cerveza, sidra",
        .wine: "wine, prosecco, champagne, vino, cava",
        .cocktail: "cocktail, gin, vodka, rum, whiskey, whisky, tequila, liqueur, margarita, mojito, coctel, ginebra, licor, ron",
        .proteinPowder: """
            protein powder, whey, casein, whey protein, protein isolate, creatine, protein, caseina, proteina, proteina en polvo,
            proteina de suero, creatina
            """,
        .pills: "vitamin, multivitamin, supplement, omega, fish oil, collagen, magnesium, vitamina, suplemento, colageno",
        .peanutButter: """
            peanut butter, almond butter, cashew butter, nut butter, mantequilla de cacahuete, crema de cacahuete, crema de almendras,
            mantequilla de mani, crema de cacahuate
            """,
        .oil: "oil, olive oil, coconut oil, aceite",
        .vinegar: "vinegar, vinaigrette, salad dressing, dressing, vinagre, vinagreta",
        .ketchup: "ketchup, bbq sauce, barbecue sauce, hot sauce, sriracha, salsa barbacoa, salsa picante",
        .mustard: "mustard, mostaza",
        .mayo: "mayo, mayonnaise, aioli, mayonesa, alioli",
        .soySauce: "soy sauce, teriyaki, worcestershire sauce, fish sauce, tamari, salsa de soja",
        .pastaSauce: "sauce, pasta sauce, tomato sauce, tomato paste, passata, marinara, salsa, gravy, pesto, salsa de tomate, tomate frito",
        .spices: """
            salt, spice, seasoning, black pepper, cinnamon, paprika, cumin, garlic powder, onion powder, sal, especia, pimienta, canela,
            pimenton, comino, chili powder, chilli powder, chili flake, chilli flake
            """,
        .tub: "dip, spread, pate, sour cream, creme fraiche, cream cheese, cottage cheese, nata agria, queso crema, queso cottage, requeson",
        .can: "tinned, canned, tin, can, spam, lata",
        .jar: "jar, chutney, relish, capers, tarro",
        .bottle: "bottle, botella",
        .box: "box, caja",
        .pouch: "pouch, packet, sachet, bag, energy gel, gel, bolsa, sobre"
    ]
}
