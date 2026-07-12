import Foundation

struct ParsedRecipeText {
    let title: String?
    let ingredients: [String]
    let instructions: [String]
    let discardedLines: [String]
}

enum RecipeImportTextCleaner {
    static func cleanedOCRText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .components(separatedBy: .newlines)
            .map(cleanOCRLine)
            .filter { !$0.isEmpty }
            .filter { !isOCRNoiseLine($0) }
            .joined(separator: "\n")
    }

    static func cleanedImportedIngredients(_ ingredients: [String]) -> [String] {
        ingredients
            .map(cleanOCRLine)
            .map(removeListMarker)
            .filter { !$0.isEmpty }
            .filter { !isOCRNoiseLine($0) }
            .filter { !isSectionOnlyLine($0) }
            .filter { !isInstructionLikeLine($0) }
            .uniquedByNormalizedText()
    }

    static func cleanedImportedSteps(_ steps: [String]) -> [String] {
        steps
            .map(cleanOCRLine)
            .map(removeListMarker)
            .filter { !$0.isEmpty }
            .filter { !isOCRNoiseLine($0) }
            .filter { !isSectionOnlyLine($0) }
            .filter { !isIncompleteOCRFragment($0) }
            .filter { !isStandaloneIngredientLikeLine($0) }
            .uniquedByNormalizedText()
    }

    private static func cleanOCRLine(_ line: String) -> String {
        line
            .removingLeadingListMarkers()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func removeListMarker(_ line: String) -> String {
        line
            .replacingOccurrences(of: #"^(\d+[\).:-]?|[ivx]+[\).:-]?)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isOCRNoiseLine(_ line: String) -> Bool {
        let lower = normalizedImportKey(line)
        guard !lower.isEmpty else { return true }

        if lower.range(of: #"^\d{1,2}:\d{2}\s*[ap]?\s*m?$"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"^[123]x$"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"^for\s+\d+$"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"^[a-z]{1,3}$"#, options: .regularExpression) != nil { return true }
        if lower.contains(".com") || lower.contains("www.") || lower.hasPrefix("http") { return true }
        if ["ingredients", "ingredient", "instructions", "instruction", "steps", "method"].contains(lower) { return true }

        let blockedFragments = [
            "business video",
            "wa business",
            "hebbarskitchen",
            "anki",
            "av",
            "goh",
            "scale",
            "servings"
        ]

        return blockedFragments.contains { lower == $0 || lower.contains($0) }
    }

    private static func isSectionOnlyLine(_ line: String) -> Bool {
        let lower = normalizedImportKey(line).trimmingCharacters(in: CharacterSet(charactersIn: ":"))
        return lower.hasPrefix("for ") || ["for blanching", "for sabzi", "for tempering", "for tadka"].contains(lower)
    }

    private static func isIncompleteOCRFragment(_ line: String) -> Bool {
        let lower = normalizedImportKey(line)
        if lower.contains("=") { return true }
        if lower.hasSuffix("-") { return true }
        if lower.range(of: #"[a-z]{1,3}=$"#, options: .regularExpression) != nil { return true }
        return false
    }

    private static func isInstructionLikeLine(_ line: String) -> Bool {
        let lower = normalizedImportKey(line)
        let actionWords = [
            "add", "boil", "cook", "drain", "heat", "saute", "mix",
            "stir", "cover", "serve", "garnish", "blanch", "fry", "roast"
        ]

        return actionWords.contains { lower.hasPrefix($0 + " ") || lower.contains(" " + $0 + " ") }
    }

    private static func isStandaloneIngredientLikeLine(_ line: String) -> Bool {
        let lower = normalizedImportKey(line)
        let hasQuantity = lower.range(of: #"\b\d+([\/.]\d+)?\b"#, options: .regularExpression) != nil
            || lower.contains("\u{00BD}")
            || lower.contains("\u{00BC}")
            || lower.contains("\u{00BE}")

        guard hasQuantity else { return false }

        let words = lower.split(separator: " ")
        return words.count <= 7 && !isInstructionLikeLine(line)
    }

    private static func normalizedImportKey(_ text: String) -> String {
        text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9/.\s:=]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum RecipeTextParser {
    static func parse(_ text: String) -> ParsedRecipeText {
        let lines = normalizedLines(from: RecipeImportTextCleaner.cleanedOCRText(text))
        guard !lines.isEmpty else {
            return ParsedRecipeText(title: nil, ingredients: [], instructions: [], discardedLines: [])
        }

        let sections = sectionedLines(lines)
        let title = inferTitle(from: lines, sections: sections)
        let ingredients = extractIngredients(from: sections, allLines: lines)
        let instructions = extractInstructions(from: sections, allLines: lines)
        let kept = Set((ingredients + instructions + [title].compactMap { $0 }).map(normalizedKey))
        let discarded = lines.filter { !kept.contains(normalizedKey($0)) && !isSectionHeader($0) }

        return ParsedRecipeText(
            title: title,
            ingredients: RecipeImportTextCleaner.cleanedImportedIngredients(ingredients),
            instructions: RecipeImportTextCleaner.cleanedImportedSteps(instructions),
            discardedLines: discarded
        )
    }

    private static func normalizedLines(from text: String) -> [String] {
        let replacements = [
            "\r": "\n",
            "\u{2022}": "-",
            "\u{2023}": "-",
            "\u{25E6}": "-",
            "\u{2043}": "-",
            "\u{2219}": "-",
            "\u{00A0}": " "
        ]

        var cleaned = text
        for (source, target) in replacements {
            cleaned = cleaned.replacingOccurrences(of: source, with: target)
        }

        return cleaned
            .components(separatedBy: .newlines)
            .map(cleanLine)
            .filter { !$0.isEmpty }
            .filter { !isNoiseLine($0) }
            .uniquedByNormalizedText()
    }

    private static func sectionedLines(_ lines: [String]) -> [RecipeSection: [String]] {
        var sections: [RecipeSection: [String]] = [:]
        var current: RecipeSection?

        for line in lines {
            if let section = sectionHeader(for: line) {
                current = section
                continue
            }

            if let current {
                sections[current, default: []].append(line)
            }
        }

        return sections
    }

    private static func inferTitle(from lines: [String], sections: [RecipeSection: [String]]) -> String? {
        if let explicit = sections[.title]?.first(where: { !$0.isEmpty }) {
            return cleanTitle(explicit)
        }

        return lines.first { line in
            let lower = line.lowercased()
            guard !isSectionHeader(line), !isLikelyIngredient(line), !isLikelyInstruction(line) else { return false }
            guard line.count <= 80 else { return false }
            return titleWords.contains(where: { lower.contains($0) }) || line.split(separator: " ").count <= 7
        }.map(cleanTitle)
    }

    private static func extractIngredients(from sections: [RecipeSection: [String]], allLines: [String]) -> [String] {
        let sectionLines = ingredientSections.flatMap { sections[$0] ?? [] }
        let source = sectionLines.isEmpty ? allLines : sectionLines

        return source
            .map(cleanIngredient)
            .filter { !$0.isEmpty }
            .filter { isLikelyIngredient($0) }
            .filter { !isLikelyInstruction($0) || ingredientScore($0) > instructionScore($0) }
            .uniquedByNormalizedText()
    }

    private static func extractInstructions(from sections: [RecipeSection: [String]], allLines: [String]) -> [String] {
        let sectionLines = instructionSections.flatMap { sections[$0] ?? [] }
        let source = sectionLines.isEmpty ? allLines : sectionLines

        return source
            .map(cleanInstruction)
            .filter { !$0.isEmpty }
            .filter { isLikelyInstruction($0) }
            .filter { !isLikelyIngredient($0) || instructionScore($0) >= ingredientScore($0) }
            .uniquedByNormalizedText()
    }

    private static func cleanLine(_ line: String) -> String {
        line
            .removingLeadingListMarkers()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanTitle(_ line: String) -> String {
        cleanLine(line)
            .replacingOccurrences(of: #"^(title|recipe name)\s*:?\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanIngredient(_ line: String) -> String {
        cleanLine(line)
            .replacingOccurrences(of: #"^(\d+[\).:-]?|[ivx]+[\).:-]?)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"^(ingredients?|for the|for)\s*:?\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanInstruction(_ line: String) -> String {
        cleanLine(line)
            .replacingOccurrences(of: #"^(\d+[\).:-]?|step\s+\d+[\).:-]?)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isLikelyIngredient(_ line: String) -> Bool {
        ingredientScore(line) >= 2
    }

    private static func isLikelyInstruction(_ line: String) -> Bool {
        instructionScore(line) >= 2
    }

    private static func ingredientScore(_ line: String) -> Int {
        let lower = normalizedKey(line)
        var score = 0

        if containsQuantityOrUnit(lower) { score += 3 }
        if foodWords.contains(where: { lower.contains($0) }) { score += 2 }
        if ingredientDescriptors.contains(where: { lower.contains($0) }) { score += 1 }
        if lower.split(separator: " ").count <= 8 { score += 1 }
        if actionVerbs.contains(where: { lower.hasPrefix($0 + " ") }) { score -= 2 }
        if lower.contains(".") && lower.split(separator: " ").count > 10 { score -= 1 }

        return score
    }

    private static func instructionScore(_ line: String) -> Int {
        let lower = normalizedKey(line)
        var score = 0

        if actionVerbs.contains(where: { lower.hasPrefix($0 + " ") || lower.contains(" " + $0 + " ") }) { score += 3 }
        if lower.range(of: #"^\d+[\).:-]"#, options: .regularExpression) != nil { score += 2 }
        if lower.split(separator: " ").count >= 5 { score += 1 }
        if lower.contains(".") { score += 1 }
        if containsQuantityOrUnit(lower) && lower.split(separator: " ").count <= 7 { score -= 2 }

        return score
    }

    private static func containsQuantityOrUnit(_ lower: String) -> Bool {
        if lower.range(of: #"\b\d+([\/.]\d+)?\b"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"\b(one|two|three|four|five|six|seven|eight|nine|ten|half|quarter)\b"#, options: .regularExpression) != nil { return true }
        if lower.range(of: #"\b(tsp|teaspoon|tbsp|tablespoon|cup|cups|g|gm|gram|grams|kg|ml|l|liter|litre|oz|lb|pinch|handful|clove|cloves|inch|can|cans|slice|slices|sprig|sprigs)\b"#, options: .regularExpression) != nil { return true }
        return lower.contains("\u{00BD}") || lower.contains("\u{00BC}") || lower.contains("\u{00BE}")
    }

    private static func isNoiseLine(_ line: String) -> Bool {
        let lower = normalizedKey(line)
        if lower.count <= 1 { return true }
        if lower.hasPrefix("http") || lower.contains("www.") { return true }
        if lower.range(of: #"^\d+:\d{2}$"#, options: .regularExpression) != nil { return true }
        if noiseWords.contains(where: { lower == $0 || lower.contains($0) }) { return true }
        return false
    }

    private static func isSectionHeader(_ line: String) -> Bool {
        sectionHeader(for: line) != nil
    }

    private static func sectionHeader(for line: String) -> RecipeSection? {
        let lower = normalizedKey(line).trimmingCharacters(in: CharacterSet(charactersIn: ":"))

        if ["title", "recipe title", "recipe name"].contains(lower) { return .title }
        if ["ingredients", "ingredient", "ingredient list", "you need", "what you need"].contains(lower) { return .ingredients }
        if ["method", "directions", "instructions", "steps", "preparation", "procedure"].contains(lower) { return .instructions }
        if lower.hasPrefix("for ") || lower.hasPrefix("for the ") { return .ingredients }

        return nil
    }

    private static func normalizedKey(_ text: String) -> String {
        text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9/.\s]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private enum RecipeSection {
    case title
    case ingredients
    case instructions
}

private let ingredientSections: [RecipeSection] = [.ingredients]
private let instructionSections: [RecipeSection] = [.instructions]

private let actionVerbs: Set<String> = [
    "add", "bake", "beat", "blend", "boil", "chop", "combine", "cook", "cover",
    "cut", "drain", "fry", "garnish", "grind", "heat", "knead", "marinate",
    "mix", "pour", "preheat", "pressure", "roast", "saute", "sautee", "simmer",
    "stir", "strain", "temper", "toast", "toss", "whisk", "serve"
]

private let ingredientDescriptors: Set<String> = [
    "chopped", "sliced", "minced", "crushed", "grated", "diced", "peeled",
    "optional", "fresh", "dry", "dried", "powder", "paste", "puree", "finely",
    "roughly", "to taste"
]

private let titleWords: Set<String> = [
    "recipe", "masala", "curry", "sabzi", "sabji", "dal", "rice", "pasta",
    "paneer", "chicken", "cake", "bread", "soup", "salad", "paratha"
]

private let noiseWords: Set<String> = [
    "advertisement", "sponsored", "subscribe", "follow", "share", "save",
    "comment", "comments", "likes", "like", "view more", "read more", "jump to",
    "print recipe", "pin recipe", "nutrition", "calories", "rating", "reviews",
    "servings", "prep time", "cook time", "total time", "author", "posted",
    "instagram", "facebook", "youtube", "tiktok", "pinterest"
]

private let foodWords: Set<String> = [
    "achar", "ajwain", "almond", "amchur", "apple", "asafoetida", "atta",
    "avocado", "badam", "baingan", "baking powder", "baking soda", "banana",
    "bay leaf", "beans", "besan", "bhindi", "bread", "butter", "cabbage",
    "capsicum", "cardamom", "carrot", "cashew", "cauliflower", "chana",
    "cheese", "chicken", "chilli", "chili", "cilantro", "cinnamon", "clove",
    "coconut", "coriander", "cream", "cucumber", "curd", "curry leaves",
    "dahi", "dal", "dalchini", "dhania", "egg", "elaichi", "flour", "garlic",
    "garam masala", "ghee", "ginger", "gobi", "green chilli", "haldi", "hing",
    "imli", "jaggery", "jeera", "kadi patta", "kasuri methi", "ketchup",
    "laung", "lemon", "lime", "maida", "mango", "masala", "masoor", "methi",
    "milk", "mint", "mirchi", "moong", "mustard", "oil", "onion", "paneer",
    "paprika", "peas", "pepper", "poha", "potato", "rai", "rajma", "rava",
    "red chilli", "rice", "sabudana", "salt", "sarson", "saunf", "semolina",
    "sooji", "sugar", "tamarind", "tej patta", "tomato", "turmeric", "water",
    "wheat", "yogurt"
]

private extension Array where Element == String {
    func uniquedByNormalizedText() -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        for item in self {
            let key = item
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                .lowercased()
                .replacingOccurrences(of: #"[^a-z0-9/.\s]"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(item)
        }

        return result
    }
}

private extension String {
    func removingLeadingListMarkers() -> String {
        var result = trimmingCharacters(in: .whitespacesAndNewlines)

        while let first = result.first, leadingListMarkerCharacters.contains(first) {
            result.removeFirst()
            result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return result
    }
}

private let leadingListMarkerCharacters: Set<Character> = [
    "-",
    "_",
    "*",
    Character(UnicodeScalar(0x2022)!),
    Character(UnicodeScalar(0x2013)!),
    Character(UnicodeScalar(0x2014)!)
]
