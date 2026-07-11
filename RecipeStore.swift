import Foundation

final class RecipeStore: ObservableObject {
    @Published var recipes: [Recipe] {
        didSet { save() }
    }

    private let storageKey = "recipes.store.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([Recipe].self, from: data) {
            recipes = decoded
        } else {
            recipes = RecipeStore.sampleRecipes
        }
    }

    func add(_ recipe: Recipe) {
        recipes.insert(recipe, at: 0)
    }

    func update(_ recipe: Recipe) {
        guard let index = recipes.firstIndex(where: { $0.id == recipe.id }) else {
            add(recipe)
            return
        }

        recipes[index] = recipe
    }

    func delete(_ recipe: Recipe) {
        recipes.removeAll { $0.id == recipe.id }
    }

    func recipe(with id: UUID) -> Recipe? {
        recipes.first { $0.id == id }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(recipes) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

extension RecipeStore {
    static var sampleRecipes: [Recipe] {
        [
            Recipe(
                title: "Paneer Butter Masala",
                ingredients: ["Paneer", "Tomatoes", "Onion", "Butter", "Cream", "Garam masala"],
                instructions: ["Cook the onion and tomato base.", "Add paneer and simmer.", "Finish with cream and butter."],
                tags: ["Indian", "Paneer"]
            ),
            Recipe(
                title: "Vegetable Poha",
                ingredients: ["Poha", "Onion", "Peas", "Potato", "Peanuts", "Coriander"],
                instructions: ["Rinse poha.", "Temper spices and vegetables.", "Toss everything together and finish with lemon."],
                tags: ["Indian"]
            ),
            Recipe(
                title: "Greek Yogurt Bowl",
                ingredients: ["Greek yogurt", "Honey", "Berries", "Granola"],
                instructions: ["Spoon yogurt into a bowl.", "Top with fruit and granola.", "Drizzle honey on top."],
                tags: ["Quick"]
            )
        ]
    }
}
