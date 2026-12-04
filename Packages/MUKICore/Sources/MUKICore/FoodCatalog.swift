import Foundation

/// Eingebaute Basisliste häufiger Lebensmittel und Getränke – damit „Mandarine“ sofort Werte hat,
/// auch offline und ohne KI.
///
/// Werte pro 100 g (Getränke pro 100 ml, Dichte ≈ 1 angenommen). Richtwerte, gerundet, angelehnt an
/// USDA FoodData Central (gemeinfrei) bzw. typische deutsche Nährwertangaben; Kohlenhydrate **ohne**
/// Ballaststoffe wie auf EU-Etiketten. Gerichte (Pizza, Döner …) schwanken stark und sind grobe Schätzungen.
/// Alkoholische Getränke: Energie inkl. Alkohol (7 kcal/g), neutral erfasst, ohne Wertung.
public struct CatalogFood: Sendable, Equatable, Identifiable {
    public enum Category: String, Sendable, CaseIterable {
        case fruit, vegetable, legume, grain, dairy, egg, meat, fish, nuts, fat, sweets, snacks, seasonal, dish, drink
    }

    public struct Portion: Sendable, Equatable {
        public let de: String
        public let en: String
        public let grams: Double
    }

    public let id: String
    public let de: String
    public let en: String
    public let category: Category
    public let per100g: Nutrients
    public let portion: Portion?
    public let synonyms: [String]

    public var isAlcoholic: Bool { (per100g.alcoholGrams ?? 0) >= 0.5 }

    /// Name in der gewünschten Sprache (Deutsch, sonst Englisch).
    public func name(languageCode: String?) -> String {
        languageCode == "de" ? de : en
    }
}

public enum FoodCatalog {
    public static let foods: [CatalogFood] = [
        .init(id: "Mandarine", de: "Mandarine", en: "Mandarin", category: .fruit, per100g: Nutrients(kcal: 53.0, proteinGrams: 0.8, carbsGrams: 11.5, fatGrams: 0.3, fiberGrams: 1.8), portion: .init(de: "1 Stück", en: "1 piece", grams: 75.0), synonyms: ["Clementine"]),
        .init(id: "Clementine", de: "Clementine", en: "Clementine", category: .fruit, per100g: Nutrients(kcal: 47.0, proteinGrams: 0.9, carbsGrams: 10.3, fatGrams: 0.2, fiberGrams: 1.7), portion: .init(de: "1 Stück", en: "1 piece", grams: 75.0), synonyms: []),
        .init(id: "Apfel", de: "Apfel", en: "Apple", category: .fruit, per100g: Nutrients(kcal: 52.0, proteinGrams: 0.3, carbsGrams: 11.4, fatGrams: 0.2, fiberGrams: 2.4), portion: .init(de: "1 Stück", en: "1 piece", grams: 180.0), synonyms: []),
        .init(id: "Banane", de: "Banane", en: "Banana", category: .fruit, per100g: Nutrients(kcal: 89.0, proteinGrams: 1.1, carbsGrams: 20.2, fatGrams: 0.3, fiberGrams: 2.6), portion: .init(de: "1 Stück (geschält)", en: "1 piece (peeled)", grams: 120.0), synonyms: []),
        .init(id: "Orange", de: "Orange", en: "Orange", category: .fruit, per100g: Nutrients(kcal: 47.0, proteinGrams: 0.9, carbsGrams: 9.4, fatGrams: 0.1, fiberGrams: 2.4), portion: .init(de: "1 Stück", en: "1 piece", grams: 150.0), synonyms: ["Apfelsine"]),
        .init(id: "Birne", de: "Birne", en: "Pear", category: .fruit, per100g: Nutrients(kcal: 57.0, proteinGrams: 0.4, carbsGrams: 12.1, fatGrams: 0.1, fiberGrams: 3.1), portion: .init(de: "1 Stück", en: "1 piece", grams: 170.0), synonyms: []),
        .init(id: "Erdbeeren", de: "Erdbeeren", en: "Strawberries", category: .fruit, per100g: Nutrients(kcal: 32.0, proteinGrams: 0.7, carbsGrams: 5.7, fatGrams: 0.3, fiberGrams: 2.0), portion: .init(de: "1 Schälchen", en: "1 bowl", grams: 150.0), synonyms: []),
        .init(id: "Heidelbeeren", de: "Heidelbeeren", en: "Blueberries", category: .fruit, per100g: Nutrients(kcal: 57.0, proteinGrams: 0.7, carbsGrams: 12.1, fatGrams: 0.3, fiberGrams: 2.4), portion: .init(de: "1 Schälchen", en: "1 bowl", grams: 125.0), synonyms: ["Blaubeeren"]),
        .init(id: "Himbeeren", de: "Himbeeren", en: "Raspberries", category: .fruit, per100g: Nutrients(kcal: 52.0, proteinGrams: 1.2, carbsGrams: 5.4, fatGrams: 0.7, fiberGrams: 6.5), portion: .init(de: "1 Schälchen", en: "1 bowl", grams: 125.0), synonyms: []),
        .init(id: "Weintrauben", de: "Weintrauben", en: "Grapes", category: .fruit, per100g: Nutrients(kcal: 69.0, proteinGrams: 0.7, carbsGrams: 17.2, fatGrams: 0.2, fiberGrams: 0.9), portion: .init(de: "1 Handvoll", en: "1 handful", grams: 125.0), synonyms: ["Trauben"]),
        .init(id: "Kiwi", de: "Kiwi", en: "Kiwi", category: .fruit, per100g: Nutrients(kcal: 61.0, proteinGrams: 1.1, carbsGrams: 11.7, fatGrams: 0.5, fiberGrams: 3.0), portion: .init(de: "1 Stück", en: "1 piece", grams: 75.0), synonyms: []),
        .init(id: "Ananas", de: "Ananas", en: "Pineapple", category: .fruit, per100g: Nutrients(kcal: 50.0, proteinGrams: 0.5, carbsGrams: 11.7, fatGrams: 0.1, fiberGrams: 1.4), portion: nil, synonyms: []),
        .init(id: "Mango", de: "Mango", en: "Mango", category: .fruit, per100g: Nutrients(kcal: 60.0, proteinGrams: 0.8, carbsGrams: 13.4, fatGrams: 0.4, fiberGrams: 1.6), portion: nil, synonyms: []),
        .init(id: "Wassermelone", de: "Wassermelone", en: "Watermelon", category: .fruit, per100g: Nutrients(kcal: 30.0, proteinGrams: 0.6, carbsGrams: 7.2, fatGrams: 0.2, fiberGrams: 0.4), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 300.0), synonyms: ["Melone"]),
        .init(id: "Avocado", de: "Avocado", en: "Avocado", category: .fruit, per100g: Nutrients(kcal: 160.0, proteinGrams: 2.0, carbsGrams: 1.8, fatGrams: 14.7, fiberGrams: 6.7), portion: .init(de: "½ Stück", en: "½ piece", grams: 70.0), synonyms: []),
        .init(id: "Datteln (getrocknet)", de: "Datteln (getrocknet)", en: "Dates (dried)", category: .fruit, per100g: Nutrients(kcal: 282.0, proteinGrams: 2.5, carbsGrams: 67.0, fatGrams: 0.4, fiberGrams: 8.0), portion: .init(de: "1 Stück", en: "1 piece", grams: 8.0), synonyms: []),
        .init(id: "Rosinen", de: "Rosinen", en: "Raisins", category: .fruit, per100g: Nutrients(kcal: 299.0, proteinGrams: 3.1, carbsGrams: 75.5, fatGrams: 0.5, fiberGrams: 3.7), portion: nil, synonyms: []),
        .init(id: "Tomate", de: "Tomate", en: "Tomato", category: .vegetable, per100g: Nutrients(kcal: 18.0, proteinGrams: 0.9, carbsGrams: 2.7, fatGrams: 0.2, fiberGrams: 1.2), portion: .init(de: "1 Stück", en: "1 piece", grams: 120.0), synonyms: ["Tomaten"]),
        .init(id: "Gurke", de: "Gurke", en: "Cucumber", category: .vegetable, per100g: Nutrients(kcal: 15.0, proteinGrams: 0.7, carbsGrams: 3.1, fatGrams: 0.1, fiberGrams: 0.5), portion: nil, synonyms: ["Salatgurke"]),
        .init(id: "Paprika", de: "Paprika", en: "Bell pepper", category: .vegetable, per100g: Nutrients(kcal: 31.0, proteinGrams: 1.0, carbsGrams: 4.0, fatGrams: 0.3, fiberGrams: 2.1), portion: .init(de: "1 Stück", en: "1 piece", grams: 160.0), synonyms: []),
        .init(id: "Karotte", de: "Karotte", en: "Carrot", category: .vegetable, per100g: Nutrients(kcal: 41.0, proteinGrams: 0.9, carbsGrams: 6.8, fatGrams: 0.2, fiberGrams: 2.8), portion: .init(de: "1 Stück", en: "1 piece", grams: 80.0), synonyms: ["Möhre", "Mohrrübe"]),
        .init(id: "Brokkoli", de: "Brokkoli", en: "Broccoli", category: .vegetable, per100g: Nutrients(kcal: 34.0, proteinGrams: 2.8, carbsGrams: 4.0, fatGrams: 0.4, fiberGrams: 2.6), portion: nil, synonyms: ["Broccoli"]),
        .init(id: "Blumenkohl", de: "Blumenkohl", en: "Cauliflower", category: .vegetable, per100g: Nutrients(kcal: 25.0, proteinGrams: 1.9, carbsGrams: 3.0, fatGrams: 0.3, fiberGrams: 2.0), portion: nil, synonyms: []),
        .init(id: "Zucchini", de: "Zucchini", en: "Zucchini", category: .vegetable, per100g: Nutrients(kcal: 17.0, proteinGrams: 1.2, carbsGrams: 2.1, fatGrams: 0.3, fiberGrams: 1.0), portion: nil, synonyms: []),
        .init(id: "Spinat", de: "Spinat", en: "Spinach", category: .vegetable, per100g: Nutrients(kcal: 23.0, proteinGrams: 2.9, carbsGrams: 1.4, fatGrams: 0.4, fiberGrams: 2.2), portion: nil, synonyms: []),
        .init(id: "Kopfsalat", de: "Kopfsalat", en: "Lettuce", category: .vegetable, per100g: Nutrients(kcal: 15.0, proteinGrams: 1.4, carbsGrams: 1.6, fatGrams: 0.2, fiberGrams: 1.3), portion: nil, synonyms: ["Salat", "Blattsalat"]),
        .init(id: "Zwiebel", de: "Zwiebel", en: "Onion", category: .vegetable, per100g: Nutrients(kcal: 40.0, proteinGrams: 1.1, carbsGrams: 7.6, fatGrams: 0.1, fiberGrams: 1.7), portion: .init(de: "1 Stück", en: "1 piece", grams: 80.0), synonyms: []),
        .init(id: "Champignons", de: "Champignons", en: "Mushrooms", category: .vegetable, per100g: Nutrients(kcal: 22.0, proteinGrams: 3.1, carbsGrams: 2.3, fatGrams: 0.3, fiberGrams: 1.0), portion: nil, synonyms: ["Pilze"]),
        .init(id: "Kartoffeln (gekocht)", de: "Kartoffeln (gekocht)", en: "Potatoes (boiled)", category: .vegetable, per100g: Nutrients(kcal: 86.0, proteinGrams: 1.7, carbsGrams: 18.3, fatGrams: 0.1, fiberGrams: 1.8), portion: nil, synonyms: ["Kartoffel", "Salzkartoffeln"]),
        .init(id: "Süßkartoffel (gekocht)", de: "Süßkartoffel (gekocht)", en: "Sweet potato (boiled)", category: .vegetable, per100g: Nutrients(kcal: 76.0, proteinGrams: 1.4, carbsGrams: 15.2, fatGrams: 0.1, fiberGrams: 2.5), portion: nil, synonyms: []),
        .init(id: "Erbsen (gekocht)", de: "Erbsen (gekocht)", en: "Peas (cooked)", category: .vegetable, per100g: Nutrients(kcal: 84.0, proteinGrams: 5.4, carbsGrams: 10.1, fatGrams: 0.2, fiberGrams: 5.5), portion: nil, synonyms: []),
        .init(id: "Kidneybohnen (gekocht)", de: "Kidneybohnen (gekocht)", en: "Kidney beans (cooked)", category: .legume, per100g: Nutrients(kcal: 127.0, proteinGrams: 8.7, carbsGrams: 16.4, fatGrams: 0.5, fiberGrams: 6.4), portion: nil, synonyms: ["Bohnen"]),
        .init(id: "Kichererbsen (gekocht)", de: "Kichererbsen (gekocht)", en: "Chickpeas (cooked)", category: .legume, per100g: Nutrients(kcal: 164.0, proteinGrams: 8.9, carbsGrams: 19.6, fatGrams: 2.6, fiberGrams: 7.6), portion: nil, synonyms: []),
        .init(id: "Linsen (gekocht)", de: "Linsen (gekocht)", en: "Lentils (cooked)", category: .legume, per100g: Nutrients(kcal: 116.0, proteinGrams: 9.0, carbsGrams: 12.2, fatGrams: 0.4, fiberGrams: 7.9), portion: nil, synonyms: []),
        .init(id: "Tofu natur", de: "Tofu natur", en: "Tofu", category: .legume, per100g: Nutrients(kcal: 117.0, proteinGrams: 12.0, carbsGrams: 1.5, fatGrams: 7.0, fiberGrams: 1.0), portion: nil, synonyms: []),
        .init(id: "Haferflocken", de: "Haferflocken", en: "Rolled oats", category: .grain, per100g: Nutrients(kcal: 372.0, proteinGrams: 13.5, carbsGrams: 58.7, fatGrams: 7.0, fiberGrams: 10.0), portion: .init(de: "1 Portion", en: "1 serving", grams: 50.0), synonyms: ["Hafer"]),
        .init(id: "Reis (gekocht)", de: "Reis (gekocht)", en: "Rice (cooked)", category: .grain, per100g: Nutrients(kcal: 130.0, proteinGrams: 2.7, carbsGrams: 28.0, fatGrams: 0.3, fiberGrams: 0.4), portion: .init(de: "1 Portion", en: "1 serving", grams: 180.0), synonyms: ["Reis"]),
        .init(id: "Nudeln (gekocht)", de: "Nudeln (gekocht)", en: "Pasta (cooked)", category: .grain, per100g: Nutrients(kcal: 158.0, proteinGrams: 5.8, carbsGrams: 29.1, fatGrams: 0.9, fiberGrams: 1.8), portion: .init(de: "1 Portion", en: "1 serving", grams: 250.0), synonyms: ["Pasta", "Spaghetti"]),
        .init(id: "Vollkornnudeln (gekocht)", de: "Vollkornnudeln (gekocht)", en: "Whole wheat pasta (cooked)", category: .grain, per100g: Nutrients(kcal: 149.0, proteinGrams: 6.0, carbsGrams: 26.1, fatGrams: 1.7, fiberGrams: 3.9), portion: .init(de: "1 Portion", en: "1 serving", grams: 250.0), synonyms: []),
        .init(id: "Quinoa (gekocht)", de: "Quinoa (gekocht)", en: "Quinoa (cooked)", category: .grain, per100g: Nutrients(kcal: 120.0, proteinGrams: 4.4, carbsGrams: 18.5, fatGrams: 1.9, fiberGrams: 2.8), portion: nil, synonyms: []),
        .init(id: "Vollkornbrot", de: "Vollkornbrot", en: "Wholegrain bread", category: .grain, per100g: Nutrients(kcal: 215.0, proteinGrams: 7.3, carbsGrams: 38.7, fatGrams: 1.2, fiberGrams: 8.0), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 50.0), synonyms: ["Brot"]),
        .init(id: "Brötchen", de: "Brötchen", en: "Bread roll", category: .grain, per100g: Nutrients(kcal: 268.0, proteinGrams: 9.0, carbsGrams: 52.0, fatGrams: 2.0, fiberGrams: 3.0), portion: .init(de: "1 Stück", en: "1 piece", grams: 55.0), synonyms: ["Semmel", "Schrippe"]),
        .init(id: "Toastbrot", de: "Toastbrot", en: "Toast", category: .grain, per100g: Nutrients(kcal: 258.0, proteinGrams: 8.0, carbsGrams: 47.0, fatGrams: 3.5, fiberGrams: 3.5), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 25.0), synonyms: ["Toast"]),
        .init(id: "Müsli (ungesüßt)", de: "Müsli (ungesüßt)", en: "Muesli (unsweetened)", category: .grain, per100g: Nutrients(kcal: 355.0, proteinGrams: 10.0, carbsGrams: 58.0, fatGrams: 7.0, fiberGrams: 9.0), portion: .init(de: "1 Portion", en: "1 serving", grams: 50.0), synonyms: ["Müsli"]),
        .init(id: "Cornflakes", de: "Cornflakes", en: "Cornflakes", category: .grain, per100g: Nutrients(kcal: 375.0, proteinGrams: 7.0, carbsGrams: 83.0, fatGrams: 0.9, fiberGrams: 3.0), portion: .init(de: "1 Portion", en: "1 serving", grams: 30.0), synonyms: []),
        .init(id: "Croissant", de: "Croissant", en: "Croissant", category: .grain, per100g: Nutrients(kcal: 400.0, proteinGrams: 8.2, carbsGrams: 43.0, fatGrams: 21.0, fiberGrams: 2.6), portion: .init(de: "1 Stück", en: "1 piece", grams: 60.0), synonyms: []),
        .init(id: "Milch 1,5 %", de: "Milch 1,5 %", en: "Milk 1.5 %", category: .dairy, per100g: Nutrients(kcal: 47.0, proteinGrams: 3.4, carbsGrams: 4.8, fatGrams: 1.5, fiberGrams: nil), portion: .init(de: "1 Glas", en: "1 glass", grams: 200.0), synonyms: ["Milch"]),
        .init(id: "Milch 3,5 %", de: "Milch 3,5 %", en: "Milk 3.5 %", category: .dairy, per100g: Nutrients(kcal: 64.0, proteinGrams: 3.3, carbsGrams: 4.8, fatGrams: 3.5, fiberGrams: nil), portion: .init(de: "1 Glas", en: "1 glass", grams: 200.0), synonyms: ["Vollmilch"]),
        .init(id: "Magerquark", de: "Magerquark", en: "Low-fat quark", category: .dairy, per100g: Nutrients(kcal: 67.0, proteinGrams: 12.0, carbsGrams: 4.0, fatGrams: 0.3, fiberGrams: nil), portion: .init(de: "1 Becher", en: "1 tub", grams: 250.0), synonyms: ["Quark"]),
        .init(id: "Skyr natur", de: "Skyr natur", en: "Skyr", category: .dairy, per100g: Nutrients(kcal: 63.0, proteinGrams: 11.0, carbsGrams: 4.0, fatGrams: 0.2, fiberGrams: nil), portion: .init(de: "1 Becher", en: "1 tub", grams: 150.0), synonyms: ["Skyr"]),
        .init(id: "Naturjoghurt 3,5 %", de: "Naturjoghurt 3,5 %", en: "Plain yogurt 3.5 %", category: .dairy, per100g: Nutrients(kcal: 63.0, proteinGrams: 3.8, carbsGrams: 4.0, fatGrams: 3.5, fiberGrams: nil), portion: .init(de: "1 Becher", en: "1 tub", grams: 150.0), synonyms: ["Joghurt"]),
        .init(id: "Griechischer Joghurt 10 %", de: "Griechischer Joghurt 10 %", en: "Greek yogurt 10 %", category: .dairy, per100g: Nutrients(kcal: 124.0, proteinGrams: 4.5, carbsGrams: 4.0, fatGrams: 10.0, fiberGrams: nil), portion: .init(de: "1 Becher", en: "1 tub", grams: 150.0), synonyms: []),
        .init(id: "Hüttenkäse", de: "Hüttenkäse", en: "Cottage cheese", category: .dairy, per100g: Nutrients(kcal: 99.0, proteinGrams: 12.6, carbsGrams: 2.6, fatGrams: 4.3, fiberGrams: nil), portion: .init(de: "1 Becher", en: "1 tub", grams: 200.0), synonyms: ["Körniger Frischkäse"]),
        .init(id: "Gouda", de: "Gouda", en: "Gouda", category: .dairy, per100g: Nutrients(kcal: 352.0, proteinGrams: 24.9, carbsGrams: 0.0, fatGrams: 28.0, fiberGrams: nil), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 25.0), synonyms: ["Käse"]),
        .init(id: "Mozzarella", de: "Mozzarella", en: "Mozzarella", category: .dairy, per100g: Nutrients(kcal: 251.0, proteinGrams: 18.0, carbsGrams: 1.0, fatGrams: 19.5, fiberGrams: nil), portion: .init(de: "1 Kugel", en: "1 ball", grams: 125.0), synonyms: []),
        .init(id: "Feta", de: "Feta", en: "Feta", category: .dairy, per100g: Nutrients(kcal: 261.0, proteinGrams: 14.0, carbsGrams: 4.0, fatGrams: 21.0, fiberGrams: nil), portion: nil, synonyms: ["Schafskäse"]),
        .init(id: "Parmesan", de: "Parmesan", en: "Parmesan", category: .dairy, per100g: Nutrients(kcal: 395.0, proteinGrams: 35.8, carbsGrams: 0.0, fatGrams: 28.0, fiberGrams: nil), portion: .init(de: "1 EL gerieben", en: "1 tbsp grated", grams: 5.0), synonyms: []),
        .init(id: "Butter", de: "Butter", en: "Butter", category: .fat, per100g: Nutrients(kcal: 743.0, proteinGrams: 0.7, carbsGrams: 0.6, fatGrams: 82.0, fiberGrams: nil), portion: .init(de: "1 Portion", en: "1 pat", grams: 10.0), synonyms: []),
        .init(id: "Sahne 30 %", de: "Sahne 30 %", en: "Cream 30 %", category: .dairy, per100g: Nutrients(kcal: 293.0, proteinGrams: 2.4, carbsGrams: 3.2, fatGrams: 30.0, fiberGrams: nil), portion: nil, synonyms: ["Schlagsahne"]),
        .init(id: "Ei", de: "Ei", en: "Egg", category: .egg, per100g: Nutrients(kcal: 139.0, proteinGrams: 12.6, carbsGrams: 0.7, fatGrams: 9.5, fiberGrams: nil), portion: .init(de: "1 Ei (M)", en: "1 egg (M)", grams: 55.0), synonyms: ["Eier", "Hühnerei"]),
        .init(id: "Hähnchenbrust (roh)", de: "Hähnchenbrust (roh)", en: "Chicken breast (raw)", category: .meat, per100g: Nutrients(kcal: 105.0, proteinGrams: 23.5, carbsGrams: 0.0, fatGrams: 1.2, fiberGrams: nil), portion: .init(de: "1 Stück", en: "1 piece", grams: 150.0), synonyms: ["Hähnchen", "Hühnchen"]),
        .init(id: "Hähnchenbrust (gebraten)", de: "Hähnchenbrust (gebraten)", en: "Chicken breast (cooked)", category: .meat, per100g: Nutrients(kcal: 156.0, proteinGrams: 31.0, carbsGrams: 0.0, fatGrams: 3.6, fiberGrams: nil), portion: .init(de: "1 Stück", en: "1 piece", grams: 120.0), synonyms: []),
        .init(id: "Putenbrust (roh)", de: "Putenbrust (roh)", en: "Turkey breast (raw)", category: .meat, per100g: Nutrients(kcal: 105.0, proteinGrams: 24.0, carbsGrams: 0.0, fatGrams: 1.0, fiberGrams: nil), portion: nil, synonyms: ["Pute"]),
        .init(id: "Rinderhackfleisch (roh)", de: "Rinderhackfleisch (roh)", en: "Ground beef (raw)", category: .meat, per100g: Nutrients(kcal: 249.0, proteinGrams: 17.2, carbsGrams: 0.0, fatGrams: 20.0, fiberGrams: nil), portion: nil, synonyms: ["Hackfleisch", "Hack"]),
        .init(id: "Rumpsteak (roh)", de: "Rumpsteak (roh)", en: "Sirloin steak (raw)", category: .meat, per100g: Nutrients(kcal: 124.0, proteinGrams: 22.0, carbsGrams: 0.0, fatGrams: 4.0, fiberGrams: nil), portion: .init(de: "1 Steak", en: "1 steak", grams: 200.0), synonyms: ["Steak"]),
        .init(id: "Schweineschnitzel (roh)", de: "Schweineschnitzel (roh)", en: "Pork schnitzel (raw)", category: .meat, per100g: Nutrients(kcal: 106.0, proteinGrams: 22.0, carbsGrams: 0.0, fatGrams: 2.0, fiberGrams: nil), portion: nil, synonyms: ["Schnitzel"]),
        .init(id: "Lachs (roh)", de: "Lachs (roh)", en: "Salmon (raw)", category: .fish, per100g: Nutrients(kcal: 203.0, proteinGrams: 20.4, carbsGrams: 0.0, fatGrams: 13.4, fiberGrams: nil), portion: .init(de: "1 Filet", en: "1 fillet", grams: 125.0), synonyms: ["Lachsfilet"]),
        .init(id: "Thunfisch (Dose, naturell)", de: "Thunfisch (Dose, naturell)", en: "Tuna (canned in water)", category: .fish, per100g: Nutrients(kcal: 109.0, proteinGrams: 25.5, carbsGrams: 0.0, fatGrams: 0.8, fiberGrams: nil), portion: .init(de: "1 Dose", en: "1 can", grams: 150.0), synonyms: ["Thunfisch"]),
        .init(id: "Garnelen (roh)", de: "Garnelen (roh)", en: "Shrimp (raw)", category: .fish, per100g: Nutrients(kcal: 85.0, proteinGrams: 20.0, carbsGrams: 0.0, fatGrams: 0.5, fiberGrams: nil), portion: nil, synonyms: ["Shrimps", "Krabben"]),
        .init(id: "Salami", de: "Salami", en: "Salami", category: .meat, per100g: Nutrients(kcal: 376.0, proteinGrams: 22.0, carbsGrams: 1.0, fatGrams: 32.0, fiberGrams: nil), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 10.0), synonyms: []),
        .init(id: "Kochschinken", de: "Kochschinken", en: "Cooked ham", category: .meat, per100g: Nutrients(kcal: 113.0, proteinGrams: 19.5, carbsGrams: 1.0, fatGrams: 3.5, fiberGrams: nil), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 20.0), synonyms: ["Schinken"]),
        .init(id: "Bratwurst", de: "Bratwurst", en: "Bratwurst", category: .meat, per100g: Nutrients(kcal: 299.0, proteinGrams: 13.0, carbsGrams: 1.0, fatGrams: 27.0, fiberGrams: nil), portion: .init(de: "1 Stück", en: "1 piece", grams: 100.0), synonyms: ["Rostbratwurst"]),
        .init(id: "Mandeln", de: "Mandeln", en: "Almonds", category: .nuts, per100g: Nutrients(kcal: 595.0, proteinGrams: 21.0, carbsGrams: 9.0, fatGrams: 50.0, fiberGrams: 12.5), portion: .init(de: "1 Handvoll", en: "1 handful", grams: 25.0), synonyms: []),
        .init(id: "Walnüsse", de: "Walnüsse", en: "Walnuts", category: .nuts, per100g: Nutrients(kcal: 687.0, proteinGrams: 15.2, carbsGrams: 7.0, fatGrams: 65.0, fiberGrams: 6.7), portion: .init(de: "1 Handvoll", en: "1 handful", grams: 25.0), synonyms: []),
        .init(id: "Erdnussbutter", de: "Erdnussbutter", en: "Peanut butter", category: .nuts, per100g: Nutrients(kcal: 610.0, proteinGrams: 25.0, carbsGrams: 12.0, fatGrams: 50.0, fiberGrams: 6.0), portion: .init(de: "1 EL", en: "1 tbsp", grams: 15.0), synonyms: []),
        .init(id: "Olivenöl", de: "Olivenöl", en: "Olive oil", category: .fat, per100g: Nutrients(kcal: 884.0, proteinGrams: 0.0, carbsGrams: 0.0, fatGrams: 100.0, fiberGrams: nil), portion: .init(de: "1 EL", en: "1 tbsp", grams: 10.0), synonyms: ["Öl"]),
        .init(id: "Rapsöl", de: "Rapsöl", en: "Rapeseed oil", category: .fat, per100g: Nutrients(kcal: 884.0, proteinGrams: 0.0, carbsGrams: 0.0, fatGrams: 100.0, fiberGrams: nil), portion: .init(de: "1 EL", en: "1 tbsp", grams: 10.0), synonyms: []),
        .init(id: "Vollmilchschokolade", de: "Vollmilchschokolade", en: "Milk chocolate", category: .sweets, per100g: Nutrients(kcal: 537.0, proteinGrams: 7.5, carbsGrams: 56.0, fatGrams: 31.0, fiberGrams: 2.0), portion: .init(de: "1 Riegel (4 Stück)", en: "1 bar (4 pieces)", grams: 25.0), synonyms: ["Schokolade"]),
        .init(id: "Zartbitterschokolade 70 %", de: "Zartbitterschokolade 70 %", en: "Dark chocolate 70 %", category: .sweets, per100g: Nutrients(kcal: 565.0, proteinGrams: 9.0, carbsGrams: 30.0, fatGrams: 43.0, fiberGrams: 11.0), portion: .init(de: "2 Stück", en: "2 pieces", grams: 10.0), synonyms: []),
        .init(id: "Gummibärchen", de: "Gummibärchen", en: "Gummy bears", category: .sweets, per100g: Nutrients(kcal: 337.0, proteinGrams: 6.9, carbsGrams: 77.0, fatGrams: 0.1, fiberGrams: nil), portion: .init(de: "1 Handvoll", en: "1 handful", grams: 25.0), synonyms: []),
        .init(id: "Kartoffelchips", de: "Kartoffelchips", en: "Potato chips", category: .snacks, per100g: Nutrients(kcal: 538.0, proteinGrams: 6.0, carbsGrams: 50.0, fatGrams: 34.0, fiberGrams: 4.0), portion: .init(de: "1 Handvoll", en: "1 handful", grams: 30.0), synonyms: ["Chips"]),
        .init(id: "Honig", de: "Honig", en: "Honey", category: .sweets, per100g: Nutrients(kcal: 320.0, proteinGrams: 0.3, carbsGrams: 80.0, fatGrams: 0.0, fiberGrams: nil), portion: .init(de: "1 TL", en: "1 tsp", grams: 10.0), synonyms: []),
        .init(id: "Konfitüre", de: "Konfitüre", en: "Jam", category: .sweets, per100g: Nutrients(kcal: 242.0, proteinGrams: 0.4, carbsGrams: 60.0, fatGrams: 0.0, fiberGrams: nil), portion: .init(de: "1 TL", en: "1 tsp", grams: 15.0), synonyms: ["Marmelade"]),
        .init(id: "Zucker", de: "Zucker", en: "Sugar", category: .sweets, per100g: Nutrients(kcal: 400.0, proteinGrams: 0.0, carbsGrams: 100.0, fatGrams: 0.0, fiberGrams: nil), portion: .init(de: "1 TL", en: "1 tsp", grams: 5.0), synonyms: []),
        .init(id: "Lebkuchen", de: "Lebkuchen", en: "Gingerbread (Lebkuchen)", category: .seasonal, per100g: Nutrients(kcal: 395.0, proteinGrams: 6.0, carbsGrams: 60.0, fatGrams: 14.0, fiberGrams: 4.0), portion: .init(de: "1 Stück", en: "1 piece", grams: 40.0), synonyms: ["Elisenlebkuchen"]),
        .init(id: "Gebrannte Mandeln", de: "Gebrannte Mandeln", en: "Candied almonds", category: .seasonal, per100g: Nutrients(kcal: 510.0, proteinGrams: 10.0, carbsGrams: 50.0, fatGrams: 29.0, fiberGrams: 5.0), portion: .init(de: "1 Tüte", en: "1 bag", grams: 100.0), synonyms: []),
        .init(id: "Christstollen", de: "Christstollen", en: "Christmas stollen", category: .seasonal, per100g: Nutrients(kcal: 401.0, proteinGrams: 6.0, carbsGrams: 55.0, fatGrams: 17.0, fiberGrams: 2.0), portion: .init(de: "1 Scheibe", en: "1 slice", grams: 60.0), synonyms: ["Stollen"]),
        .init(id: "Pizza Margherita", de: "Pizza Margherita", en: "Pizza margherita", category: .dish, per100g: Nutrients(kcal: 245.0, proteinGrams: 10.0, carbsGrams: 30.0, fatGrams: 9.0, fiberGrams: 2.0), portion: .init(de: "1 Pizza", en: "1 pizza", grams: 350.0), synonyms: ["Pizza"]),
        .init(id: "Döner Kebab", de: "Döner Kebab", en: "Doner kebab", category: .dish, per100g: Nutrients(kcal: 218.0, proteinGrams: 11.0, carbsGrams: 21.0, fatGrams: 10.0, fiberGrams: 1.5), portion: .init(de: "1 Stück", en: "1 piece", grams: 350.0), synonyms: ["Döner"]),
        .init(id: "Pommes frites", de: "Pommes frites", en: "French fries", category: .dish, per100g: Nutrients(kcal: 300.0, proteinGrams: 3.4, carbsGrams: 36.0, fatGrams: 15.0, fiberGrams: 3.5), portion: .init(de: "1 Portion", en: "1 serving", grams: 150.0), synonyms: ["Pommes"]),
        .init(id: "Currywurst mit Soße", de: "Currywurst mit Soße", en: "Currywurst with sauce", category: .dish, per100g: Nutrients(kcal: 230.0, proteinGrams: 9.0, carbsGrams: 12.0, fatGrams: 16.0, fiberGrams: 0.5), portion: .init(de: "1 Portion", en: "1 serving", grams: 200.0), synonyms: ["Currywurst"]),
    ]

    public static let drinks: [CatalogFood] = [
        .init(id: "Glühwein", de: "Glühwein", en: "Mulled wine", category: .drink, per100g: Nutrients(kcal: 95.0, proteinGrams: 0.0, carbsGrams: 10.0, fatGrams: 0.0, alcoholGrams: 7.9), portion: .init(de: "1 Tasse (0,2 l)", en: "1 cup (0.2 l)", grams: 200.0), synonyms: []),
        .init(id: "Rotwein", de: "Rotwein", en: "Red wine", category: .drink, per100g: Nutrients(kcal: 83.0, proteinGrams: 0.1, carbsGrams: 2.6, fatGrams: 0.0, alcoholGrams: 10.3), portion: .init(de: "1 Glas (0,2 l)", en: "1 glass (0.2 l)", grams: 200.0), synonyms: ["Wein"]),
        .init(id: "Weißwein", de: "Weißwein", en: "White wine", category: .drink, per100g: Nutrients(kcal: 77.0, proteinGrams: 0.1, carbsGrams: 2.6, fatGrams: 0.0, alcoholGrams: 9.5), portion: .init(de: "1 Glas (0,2 l)", en: "1 glass (0.2 l)", grams: 200.0), synonyms: ["Wein"]),
        .init(id: "Sekt / Prosecco", de: "Sekt / Prosecco", en: "Sparkling wine", category: .drink, per100g: Nutrients(kcal: 75.0, proteinGrams: 0.1, carbsGrams: 3.5, fatGrams: 0.0, alcoholGrams: 8.7), portion: .init(de: "1 Glas (0,1 l)", en: "1 glass (0.1 l)", grams: 100.0), synonyms: ["Sekt", "Prosecco", "Champagner"]),
        .init(id: "Pils", de: "Pils", en: "Lager beer", category: .drink, per100g: Nutrients(kcal: 41.0, proteinGrams: 0.5, carbsGrams: 3.0, fatGrams: 0.0, alcoholGrams: 3.9), portion: .init(de: "1 Flasche (0,5 l)", en: "1 bottle (0.5 l)", grams: 500.0), synonyms: ["Bier"]),
        .init(id: "Weizenbier", de: "Weizenbier", en: "Wheat beer", category: .drink, per100g: Nutrients(kcal: 46.0, proteinGrams: 0.5, carbsGrams: 3.5, fatGrams: 0.0, alcoholGrams: 4.3), portion: .init(de: "1 Glas (0,5 l)", en: "1 glass (0.5 l)", grams: 500.0), synonyms: ["Weißbier", "Hefeweizen"]),
        .init(id: "Alkoholfreies Bier", de: "Alkoholfreies Bier", en: "Non-alcoholic beer", category: .drink, per100g: Nutrients(kcal: 25.0, proteinGrams: 0.3, carbsGrams: 5.5, fatGrams: 0.0, alcoholGrams: 0.3), portion: .init(de: "1 Flasche (0,5 l)", en: "1 bottle (0.5 l)", grams: 500.0), synonyms: []),
        .init(id: "Radler", de: "Radler", en: "Shandy", category: .drink, per100g: Nutrients(kcal: 41.0, proteinGrams: 0.3, carbsGrams: 6.5, fatGrams: 0.0, alcoholGrams: 2.0), portion: .init(de: "1 Flasche (0,5 l)", en: "1 bottle (0.5 l)", grams: 500.0), synonyms: []),
        .init(id: "Aperol Spritz", de: "Aperol Spritz", en: "Aperol spritz", category: .drink, per100g: Nutrients(kcal: 72.0, proteinGrams: 0.0, carbsGrams: 6.8, fatGrams: 0.0, alcoholGrams: 6.5), portion: .init(de: "1 Glas (0,2 l)", en: "1 glass (0.2 l)", grams: 200.0), synonyms: ["Spritz"]),
        .init(id: "Gin Tonic", de: "Gin Tonic", en: "Gin and tonic", category: .drink, per100g: Nutrients(kcal: 69.0, proteinGrams: 0.0, carbsGrams: 6.8, fatGrams: 0.0, alcoholGrams: 5.9), portion: .init(de: "1 Glas (0,2 l)", en: "1 glass (0.2 l)", grams: 200.0), synonyms: []),
        .init(id: "Schnaps (40 %)", de: "Schnaps (40 %)", en: "Spirits (40 %)", category: .drink, per100g: Nutrients(kcal: 221.0, proteinGrams: 0.0, carbsGrams: 0.0, fatGrams: 0.0, alcoholGrams: 31.6), portion: .init(de: "1 Glas (2 cl)", en: "1 shot (2 cl)", grams: 20.0), synonyms: ["Schnaps", "Wodka", "Korn"]),
        .init(id: "Cola", de: "Cola", en: "Cola", category: .drink, per100g: Nutrients(kcal: 42.0, proteinGrams: 0.0, carbsGrams: 10.6, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Dose (0,33 l)", en: "1 can (0.33 l)", grams: 330.0), synonyms: ["Coca-Cola", "Pepsi"]),
        .init(id: "Cola Zero", de: "Cola Zero", en: "Cola zero", category: .drink, per100g: Nutrients(kcal: 0.3, proteinGrams: 0.0, carbsGrams: 0.0, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Dose (0,33 l)", en: "1 can (0.33 l)", grams: 330.0), synonyms: ["Cola light", "Coke Zero", "Coca-Cola Zero", "Pepsi Max"]),
        .init(id: "Orangensaft", de: "Orangensaft", en: "Orange juice", category: .drink, per100g: Nutrients(kcal: 42.0, proteinGrams: 0.7, carbsGrams: 9.8, fatGrams: 0.2, alcoholGrams: nil), portion: .init(de: "1 Glas (0,2 l)", en: "1 glass (0.2 l)", grams: 200.0), synonyms: ["O-Saft"]),
        .init(id: "Apfelschorle", de: "Apfelschorle", en: "Apple spritzer", category: .drink, per100g: Nutrients(kcal: 24.0, proteinGrams: 0.1, carbsGrams: 5.6, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Glas (0,3 l)", en: "1 glass (0.3 l)", grams: 300.0), synonyms: ["Schorle"]),
        .init(id: "Cappuccino", de: "Cappuccino", en: "Cappuccino", category: .drink, per100g: Nutrients(kcal: 33.0, proteinGrams: 1.9, carbsGrams: 2.6, fatGrams: 1.6, alcoholGrams: nil), portion: .init(de: "1 Tasse", en: "1 cup", grams: 200.0), synonyms: []),
        .init(id: "Wasser", de: "Wasser", en: "Water", category: .drink, per100g: Nutrients(kcal: 0.0, proteinGrams: 0.0, carbsGrams: 0.0, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Glas (0,25 l)", en: "1 glass (0.25 l)", grams: 250.0), synonyms: ["Mineralwasser", "Sprudel", "Leitungswasser"]),
        .init(id: "Kaffee (schwarz)", de: "Kaffee (schwarz)", en: "Coffee (black)", category: .drink, per100g: Nutrients(kcal: 2.0, proteinGrams: 0.3, carbsGrams: 0.0, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Tasse (0,2 l)", en: "1 cup (0.2 l)", grams: 200.0), synonyms: ["Kaffee", "Filterkaffee", "Americano", "Espresso"]),
        .init(id: "Tee (ungesüßt)", de: "Tee (ungesüßt)", en: "Tea (unsweetened)", category: .drink, per100g: Nutrients(kcal: 1.0, proteinGrams: 0.0, carbsGrams: 0.2, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Tasse (0,25 l)", en: "1 cup (0.25 l)", grams: 250.0), synonyms: ["Tee", "Grüner Tee", "Kräutertee"]),
        .init(id: "Latte Macchiato", de: "Latte Macchiato", en: "Latte macchiato", category: .drink, per100g: Nutrients(kcal: 34.0, proteinGrams: 2.5, carbsGrams: 3.6, fatGrams: 1.1, alcoholGrams: nil), portion: .init(de: "1 Glas (0,3 l)", en: "1 glass (0.3 l)", grams: 300.0), synonyms: ["Latte", "Milchkaffee"]),
        .init(id: "Energy Drink", de: "Energy Drink", en: "Energy drink", category: .drink, per100g: Nutrients(kcal: 45.0, proteinGrams: 0.0, carbsGrams: 11.0, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Dose (0,25 l)", en: "1 can (0.25 l)", grams: 250.0), synonyms: ["Red Bull", "Monster"]),
        .init(id: "Energy Drink zuckerfrei", de: "Energy Drink zuckerfrei", en: "Energy drink sugar-free", category: .drink, per100g: Nutrients(kcal: 3.0, proteinGrams: 0.0, carbsGrams: 0.0, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Dose (0,25 l)", en: "1 can (0.25 l)", grams: 250.0), synonyms: ["Red Bull Zero", "Monster Ultra"]),
        .init(id: "Eistee", de: "Eistee", en: "Iced tea", category: .drink, per100g: Nutrients(kcal: 27.0, proteinGrams: 0.0, carbsGrams: 6.8, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Flasche (0,5 l)", en: "1 bottle (0.5 l)", grams: 500.0), synonyms: ["Ice Tea", "Eistee Pfirsich"]),
        .init(id: "Limonade", de: "Limonade", en: "Lemonade / soda", category: .drink, per100g: Nutrients(kcal: 38.0, proteinGrams: 0.0, carbsGrams: 9.4, fatGrams: 0.0, alcoholGrams: nil), portion: .init(de: "1 Dose (0,33 l)", en: "1 can (0.33 l)", grams: 330.0), synonyms: ["Fanta", "Sprite", "Spezi", "Limo"]),
        .init(id: "Kokoswasser", de: "Kokoswasser", en: "Coconut water", category: .drink, per100g: Nutrients(kcal: 19.0, proteinGrams: 0.7, carbsGrams: 3.7, fatGrams: 0.2, alcoholGrams: nil), portion: .init(de: "1 Packung (0,33 l)", en: "1 carton (0.33 l)", grams: 330.0), synonyms: []),
        .init(id: "Haferdrink", de: "Haferdrink", en: "Oat drink", category: .drink, per100g: Nutrients(kcal: 46.0, proteinGrams: 1.0, carbsGrams: 6.6, fatGrams: 1.5, alcoholGrams: nil), portion: .init(de: "1 Glas (0,2 l)", en: "1 glass (0.2 l)", grams: 200.0), synonyms: ["Hafermilch", "Oatly"]),
    ]

    public static var all: [CatalogFood] { foods + drinks }

    /// Suche nach Name, englischem Name und Synonymen. Treffer am Wortanfang zuerst.
    public static func search(_ query: String, limit: Int = 20) -> [CatalogFood] {
        let needle = normalize(query)
        guard needle.count >= 2 else { return [] }
        let scored: [(CatalogFood, Int)] = all.compactMap { food in
            let names = [food.de, food.en] + food.synonyms
            var best: Int?
            for name in names.map(normalize) {
                let score: Int?
                if name == needle { score = 0 }
                else if name.hasPrefix(needle) { score = 1 }
                else if name.split(separator: " ").contains(where: { $0.hasPrefix(needle) }) { score = 2 }
                else if name.contains(needle) { score = 3 }
                else { score = nil }
                if let score { best = min(best ?? score, score) }
            }
            return best.map { (food, $0) }
        }
        return scored.sorted { ($0.1, $0.0.de) < ($1.1, $1.0.de) }.prefix(limit).map(\.0)
    }

    /// Suche für Getränke: Getränke zuerst, dann übrige Treffer (z. B. Milch).
    public static func drinkSearch(_ query: String, limit: Int = 6) -> [CatalogFood] {
        let results = search(query, limit: 40)
        let drinksFirst = results.filter { $0.category == .drink } + results.filter { $0.category != .drink }
        return Array(drinksFirst.prefix(limit))
    }

    /// Kleinbuchstaben, ohne Akzente/Umlaute-Unterschiede („Brötchen“ = „brotchen“).
    public static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
