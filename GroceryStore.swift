import Foundation

enum GroceryCategory: String, Codable, CaseIterable {
    case produce
    case dairy
    case spices
    case pantry
}

struct GroceryItem: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var normalizedName: String
    var category: GroceryCategory
    var isCompleted: Bool
    var sourceRecipeTitles: [String]

    init(
        id: UUID = UUID(),
        name: String,
        normalizedName: String? = nil,
        category: GroceryCategory,
        isCompleted: Bool = false,
        sourceRecipeTitles: [String] = []
    ) {
        self.id = id
        self.name = name
        self.normalizedName = normalizedName ?? GroceryStore.normalizedIngredientKey(for: name)
        self.category = category
        self.isCompleted = isCompleted
        self.sourceRecipeTitles = sourceRecipeTitles
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case normalizedName
        case category
        case isCompleted
        case sourceRecipeTitles
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        normalizedName = try container.decodeIfPresent(String.self, forKey: .normalizedName) ?? GroceryStore.normalizedIngredientKey(for: name)
        category = try container.decode(GroceryCategory.self, forKey: .category)
        isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        sourceRecipeTitles = try container.decodeIfPresent([String].self, forKey: .sourceRecipeTitles) ?? []
    }
}

final class GroceryStore: ObservableObject {
    @Published var items: [GroceryItem] = [] {
        didSet { saveItems() }
    }

    private let customProduceKey = "grocery.custom.produce.v1"
    private let itemsStorageKey = "grocery.items.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: itemsStorageKey),
           let decoded = try? JSONDecoder().decode([GroceryItem].self, from: data) {
            items = decoded
        }
    }

    private var customProduceTerms: Set<String> {
        get {
            let stored = UserDefaults.standard.stringArray(forKey: customProduceKey) ?? []
            return Set(stored)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: customProduceKey)
        }
    }

    func addIngredients(from ingredients: [String], sourceRecipeTitle: String? = nil) {
        for ingredient in ingredients {
            let trimmed = ingredient.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            addItem(name: trimmed, category: category(for: trimmed), sourceRecipeTitle: sourceRecipeTitle)
        }
    }

    func addProduceIngredients(from ingredients: [String], sourceRecipeTitle: String? = nil) {
        addIngredients(from: ingredients, matching: .produce, sourceRecipeTitle: sourceRecipeTitle)
    }

    func addDairyIngredients(from ingredients: [String], sourceRecipeTitle: String? = nil) {
        addIngredients(from: ingredients, matching: .dairy, sourceRecipeTitle: sourceRecipeTitle)
    }

    func addSpiceIngredients(from ingredients: [String], sourceRecipeTitle: String? = nil) {
        addIngredients(from: ingredients, matching: .spices, sourceRecipeTitle: sourceRecipeTitle)
    }

    func addIngredients(_ ingredients: [String], as category: GroceryCategory, sourceRecipeTitle: String? = nil) {
        for ingredient in ingredients {
            let trimmed = ingredient.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            addItem(name: trimmed, category: category, sourceRecipeTitle: sourceRecipeTitle)
        }
    }

    func addProduceAndDairyIngredients(from ingredients: [String], sourceRecipeTitle: String? = nil) {
        for ingredient in ingredients {
            let trimmed = ingredient.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            let category = category(for: trimmed)
            switch category {
            case .produce:
                addItem(name: trimmed, category: .produce, sourceRecipeTitle: sourceRecipeTitle)
            case .dairy:
                addItem(name: trimmed, category: .dairy, sourceRecipeTitle: sourceRecipeTitle)
            case .spices:
                continue
            case .pantry:
                continue
            }
        }
    }

    func ingredients(in category: GroceryCategory, from ingredients: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        for ingredient in ingredients {
            let trimmed = ingredient.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, self.category(for: trimmed) == category else { continue }

            let key = GroceryStore.normalizedIngredientKey(for: trimmed)
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(trimmed)
        }

        return result
    }

    func rememberProduceIngredients(_ ingredients: [String]) {
        let cleaned = ingredients
            .map { GroceryStore.normalizedIngredientKey(for: $0) }
            .filter { !$0.isEmpty }

        customProduceTerms.formUnion(cleaned)
    }

    var rememberedProduceTerms: [String] {
        customProduceTerms.sorted()
    }

    func removeRememberedProduceTerm(_ term: String) {
        let normalized = GroceryStore.normalizedIngredientKey(for: term)
        var terms = customProduceTerms
        terms.remove(term)
        terms.remove(normalized)
        customProduceTerms = terms
    }

    func removeRememberedProduceIngredients(_ ingredients: [String]) {
        var terms = customProduceTerms
        for ingredient in ingredients {
            let normalized = GroceryStore.normalizedIngredientKey(for: ingredient)
            terms.remove(ingredient)
            terms.remove(normalized)
        }
        customProduceTerms = terms
    }

    func customProduceSelection(from ingredients: [String], selectedIndices: Set<Int>) -> [String] {
        ingredients.enumerated().compactMap { index, ingredient in
            selectedIndices.contains(index) ? ingredient : nil
        }
    }

    func addItem(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addItem(name: trimmed, category: category(for: trimmed), sourceRecipeTitle: nil)
    }

    func toggle(_ item: GroceryItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isCompleted.toggle()
    }

    func delete(_ item: GroceryItem) {
        items.removeAll { $0.id == item.id }
    }

    func deleteItems(withIDs ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
    }

    func clearCompleted() {
        items.removeAll { $0.isCompleted }
    }

    func clearAll() {
        items.removeAll()
    }

    func category(for ingredient: String) -> GroceryCategory {
        let normalized = GroceryStore.normalizedIngredientText(for: ingredient)
        let ingredientKey = GroceryStore.normalizedIngredientKey(for: ingredient)

        if customProduceTerms.contains(normalized) || customProduceTerms.contains(ingredientKey) {
            return .produce
        }

        if GroceryStore.prioritySpiceKeywords.contains(where: { normalized.contains($0) }) {
            return .spices
        }

        if GroceryStore.produceKeywords.contains(where: { normalized.contains($0) }) {
            return .produce
        }

        if GroceryStore.dairyKeywords.contains(where: { normalized.contains($0) }) {
            return .dairy
        }

        if GroceryStore.spiceKeywords.contains(where: { normalized.contains($0) }) {
            return .spices
        }

        return .pantry
    }

    private func addItem(name: String, category: GroceryCategory, sourceRecipeTitle: String?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let normalizedName = GroceryStore.normalizedIngredientKey(for: trimmed)

        if let index = items.firstIndex(where: { $0.normalizedName == normalizedName }) {
            items[index].category = preferredCategory(existing: items[index].category, incoming: category)
            items[index].sourceRecipeTitles = mergedSources(items[index].sourceRecipeTitles, sourceRecipeTitle)
            return
        }

        items.append(GroceryItem(
            name: trimmed,
            normalizedName: normalizedName,
            category: category,
            sourceRecipeTitles: mergedSources([], sourceRecipeTitle)
        ))
    }

    private func addIngredients(from ingredients: [String], matching category: GroceryCategory, sourceRecipeTitle: String?) {
        addIngredients(self.ingredients(in: category, from: ingredients), as: category, sourceRecipeTitle: sourceRecipeTitle)
    }

    private func preferredCategory(existing: GroceryCategory, incoming: GroceryCategory) -> GroceryCategory {
        if existing == incoming {
            return existing
        }

        if existing == .pantry {
            return incoming
        }

        return existing
    }

    private func mergedSources(_ sources: [String], _ newSource: String?) -> [String] {
        var result = sources
        guard let newSource = newSource?.trimmingCharacters(in: .whitespacesAndNewlines),
              !newSource.isEmpty else {
            return result
        }

        if !result.contains(where: { $0.localizedCaseInsensitiveCompare(newSource) == .orderedSame }) {
            result.append(newSource)
        }

        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func saveItems() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: itemsStorageKey)
    }

    static func normalizedIngredientText(for ingredient: String) -> String {
        ingredient
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizedIngredientKey(for ingredient: String) -> String {
        let words = normalizedIngredientText(for: ingredient)
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }

        let filteredWords = words
            .filter { !$0.allSatisfy(\.isNumber) }
            .filter { !quantityWords.contains($0) }
            .filter { !unitWords.contains($0) }
            .filter { !prepWords.contains($0) }

        let phrase = filteredWords.joined(separator: " ")
        for synonym in ingredientSynonyms {
            if synonym.aliases.contains(where: { phrase == $0 || phrase.contains($0) }) {
                return synonym.key
            }
        }

        let key = filteredWords
            .map(singularized)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return key.isEmpty ? normalizedIngredientText(for: ingredient) : key
    }

    private static func singularized(_ word: String) -> String {
        if word.hasSuffix("ies"), word.count > 3 {
            return String(word.dropLast(3)) + "y"
        }

        if word.hasSuffix("es"), word.count > 3 {
            return String(word.dropLast(2))
        }

        if word.hasSuffix("s"), word.count > 3 {
            return String(word.dropLast())
        }

        return word
    }

    private static let quantityWords: Set<String> = [
        "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "half", "quarter", "few", "some"
    ]

    private static let unitWords: Set<String> = [
        "cup", "cups", "tbsp", "tablespoon", "tablespoons", "tsp", "teaspoon", "teaspoons",
        "gram", "grams", "g", "kg", "kilogram", "kilograms", "ml", "liter", "liters",
        "l", "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds", "pinch", "pinches",
        "slice", "slices", "piece", "pieces", "clove", "cloves", "inch", "inches"
    ]

    private static let prepWords: Set<String> = [
        "fresh", "frozen", "dried", "dry", "chopped", "diced", "sliced", "minced", "grated",
        "crushed", "powder", "whole", "small", "medium", "large", "ripe", "optional",
        "to", "taste", "finely", "roughly", "thinly", "peeled", "seeded"
    ]

    private static let ingredientSynonyms: [(key: String, aliases: [String])] = [
        ("tomato", ["tomato", "tomatoes", "tamatar"]),
        ("onion", ["onion", "onions", "pyaaz", "pyaz"]),
        ("potato", ["potato", "potatoes", "aloo", "alu"]),
        ("cilantro", ["cilantro", "coriander leaves", "dhania", "hara dhania"]),
        ("green chili", ["green chili", "green chilli", "hari mirch", "mirch"]),
        ("eggplant", ["eggplant", "brinjal", "baingan"]),
        ("okra", ["okra", "bhindi"]),
        ("spinach", ["spinach", "palak"]),
        ("yogurt", ["yogurt", "yoghurt", "curd", "dahi"]),
        ("cottage cheese", ["paneer", "cottage cheese"]),
        ("bread", ["bread", "bread slices"])
    ]

    private static let produceKeywords: [String] = [
        "apple", "apples", "banana", "bananas", "berry", "berries", "blueberry", "blueberries",
        "strawberry", "strawberries", "grape", "grapes", "orange", "oranges", "lemon", "lemons",
        "lime", "limes", "mango", "mangoes", "papaya", "papayas", "pear", "pears", "peach", "peaches",
        "plum", "plums", "pineapple", "pineapples", "avocado", "avocados", "tomato", "tomatoes",
        "onion", "onions", "potato", "potatoes", "sweet potato", "sweet potatoes", "spinach",
        "lettuce", "cabbage", "carrot", "carrots", "broccoli", "cauliflower", "beans", "bean",
        "peas", "pea", "corn", "cucumber", "cucumbers", "capsicum", "bell pepper", "peppers",
        "chili", "chilli", "chilies", "chillies", "ginger", "garlic", "coriander", "cilantro",
        "mint", "basil", "parsley", "dill", "methi", "palak", "dhania", "hari mirch", "mirch",
        "bhindi", "okra", "brinjal", "eggplant", "baingan", "lauki", "bottle gourd", "tinda",
        "parwal", "karela", "pumpkin", "ash gourd", "ridge gourd", "drumstick", "coconut",
        "lemongrass", "spring onion", "spring onions", "shallot", "shallots", "radish", "radishes",
        "beet", "beets", "beetroot", "beetroots", "turnip", "turnips", "zucchini", "courgette",
        "bread"
    ]

    private static let dairyKeywords: [String] = [
        "milk", "yogurt", "curd", "paneer", "cheese", "butter", "ghee", "cream", "buttermilk",
        "sour cream", "kefir", "mozzarella", "cheddar", "parmesan", "ricotta", "mascarpone",
        "whipped cream", "condensed milk"
    ]

    private static let spiceKeywords: [String] = [
        "ajwain", "amchur", "asafoetida", "bay leaf", "black pepper", "cardamom", "cayenne",
        "cinnamon", "clove", "coriander powder", "cumin", "cumin seed", "curry powder",
        "fennel", "fenugreek", "garam masala", "haldi", "hing", "jeera", "kasuri methi",
        "mustard seed", "nutmeg", "paprika", "pepper", "rai", "red chili", "red chilli",
        "saffron", "saunf", "sesame seed", "star anise", "tej patta", "turmeric"
    ]

    private static let prioritySpiceKeywords: [String] = [
        "ajwain", "amchur", "asafoetida", "cardamom", "cinnamon", "clove", "coriander powder",
        "cumin", "cumin seed", "curry powder", "fennel", "fenugreek", "garam masala", "haldi",
        "hing", "jeera", "kasuri methi", "masala", "mustard seed", "paprika", "red chili powder",
        "red chilli powder", "saffron", "saunf", "star anise", "tej patta", "turmeric"
    ]
}
