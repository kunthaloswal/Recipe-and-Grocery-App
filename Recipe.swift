import Foundation

struct Recipe: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var ingredients: [String]
    var instructions: [String]
    var tags: [String]

    init(
        id: UUID = UUID(),
        title: String,
        ingredients: [String] = [],
        instructions: [String] = [],
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.ingredients = ingredients
        self.instructions = instructions
        self.tags = Recipe.normalizedTags(tags)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case ingredients
        case instructions
        case tags
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decode(String.self, forKey: .title)
        ingredients = try container.decodeIfPresent([String].self, forKey: .ingredients) ?? []
        instructions = try container.decodeIfPresent([String].self, forKey: .instructions) ?? []
        tags = Recipe.normalizedTags(try container.decodeIfPresent([String].self, forKey: .tags) ?? [])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(ingredients, forKey: .ingredients)
        try container.encode(instructions, forKey: .instructions)
        try container.encode(tags, forKey: .tags)
    }
}

extension Recipe {
    var tagKeys: Set<String> {
        Set(tags.map { $0.lowercased() })
    }

    static func normalizedTags(_ tags: [String]) -> [String] {
        let hiddenDefaultTags: Set<String> = ["breakfast", "dinner"]
        var seen = Set<String>()
        var results: [String] = []

        for tag in tags {
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            let key = trimmed.lowercased()
            guard !hiddenDefaultTags.contains(key) else { continue }
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            results.append(trimmed)
        }

        return results
    }
}

func splitListText(_ text: String) -> [String] {
    text
        .components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: ",;")))
        .map { cleanListItem($0) }
        .filter { !$0.isEmpty }
}

func joinedMultilineText(_ items: [String]) -> String {
    items.joined(separator: "\n")
}

private func cleanListItem(_ text: String) -> String {
    var item = text.trimmingCharacters(in: .whitespacesAndNewlines)

    while let first = item.first, listMarkerCharacters.contains(first) {
        item.removeFirst()
        item = item.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    let parts = item.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
    guard let marker = parts.first, parts.count == 2 else {
        return item
    }

    let trimmedMarker = marker.trimmingCharacters(in: CharacterSet(charactersIn: ".:)"))
    if !trimmedMarker.isEmpty, trimmedMarker.allSatisfy(\.isNumber) {
        return String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    return item
}

private let listMarkerCharacters: Set<Character> = [
    "-",
    "*",
    Character(UnicodeScalar(0x2022)!),
    Character(UnicodeScalar(0x2013)!),
    Character(UnicodeScalar(0x2014)!)
]
