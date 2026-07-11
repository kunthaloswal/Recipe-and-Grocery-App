import Foundation

struct MealPlanData: Codable {
    var weeklyRecipeCount: Int
    var plannedRecipeIDs: [UUID]
    var previousWeekRecipeIDs: [UUID]
    var recommendedRecipeIDs: [UUID]
    var previousRecommendedRecipeIDs: [UUID]

    init(
        weeklyRecipeCount: Int,
        plannedRecipeIDs: [UUID],
        previousWeekRecipeIDs: [UUID],
        recommendedRecipeIDs: [UUID],
        previousRecommendedRecipeIDs: [UUID]
    ) {
        self.weeklyRecipeCount = weeklyRecipeCount
        self.plannedRecipeIDs = plannedRecipeIDs
        self.previousWeekRecipeIDs = previousWeekRecipeIDs
        self.recommendedRecipeIDs = recommendedRecipeIDs
        self.previousRecommendedRecipeIDs = previousRecommendedRecipeIDs
    }
}

final class MealPlanStore: ObservableObject {
    @Published var weeklyRecipeCount: Int = 7
    @Published var plannedRecipeIDs: [UUID] = [] {
        didSet { save() }
    }
    @Published var previousWeekRecipeIDs: [UUID] = [] {
        didSet { save() }
    }
    @Published var recommendedRecipeIDs: [UUID] = [] {
        didSet { save() }
    }
    @Published var previousRecommendedRecipeIDs: [UUID] = [] {
        didSet { save() }
    }

    private let storageKey = "mealPlan.store.v1"

    init() {
        load()
    }

    func isPlanned(_ recipe: Recipe) -> Bool {
        plannedRecipeIDs.contains(recipe.id)
    }

    func toggleRecipe(_ recipe: Recipe, from recipes: [Recipe]) {
        if let index = plannedRecipeIDs.firstIndex(of: recipe.id) {
            plannedRecipeIDs.remove(at: index)
        } else {
            if plannedRecipeIDs.count >= weeklyRecipeCount {
                plannedRecipeIDs.removeFirst()
            }
            plannedRecipeIDs.append(recipe.id)
        }

        refreshRecommendations(from: recipes)
    }

    func clearAll(from recipes: [Recipe]) {
        previousWeekRecipeIDs = plannedRecipeIDs
        plannedRecipeIDs.removeAll()
        refreshRecommendations(from: recipes)
    }

    func plannedRecipes(from recipes: [Recipe]) -> [Recipe] {
        plannedRecipeIDs.compactMap { id in
            recipes.first { $0.id == id }
        }
    }

    func recommendedRecipes(from recipes: [Recipe]) -> [Recipe] {
        let plannedSet = Set(plannedRecipeIDs)
        return recommendedRecipeIDs.compactMap { id in
            guard !plannedSet.contains(id) else { return nil }
            return recipes.first { $0.id == id }
        }
    }

    func ensureRecommendations(from recipes: [Recipe]) {
        let eligibleIDs = Set(recipes.map(\.id))
        let validCurrent = recommendedRecipeIDs.filter { id in
            eligibleIDs.contains(id) && !plannedRecipeIDs.contains(id)
        }

        if validCurrent.count >= min(weeklyRecipeCount, recipes.count) {
            recommendedRecipeIDs = validCurrent
            return
        }

        recommendedRecipeIDs = makeRecommendations(from: recipes, excluding: Set(plannedRecipeIDs))
    }

    func refreshRecommendations(from recipes: [Recipe]) {
        previousRecommendedRecipeIDs = recommendedRecipeIDs
        recommendedRecipeIDs = makeRecommendations(from: recipes, excluding: Set(plannedRecipeIDs))
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(MealPlanData.self, from: data) else {
            return
        }

        weeklyRecipeCount = decoded.weeklyRecipeCount
        plannedRecipeIDs = decoded.plannedRecipeIDs
        previousWeekRecipeIDs = decoded.previousWeekRecipeIDs
        recommendedRecipeIDs = decoded.recommendedRecipeIDs
        previousRecommendedRecipeIDs = decoded.previousRecommendedRecipeIDs
    }

    private func save() {
        let data = MealPlanData(
            weeklyRecipeCount: weeklyRecipeCount,
            plannedRecipeIDs: plannedRecipeIDs,
            previousWeekRecipeIDs: previousWeekRecipeIDs,
            recommendedRecipeIDs: recommendedRecipeIDs,
            previousRecommendedRecipeIDs: previousRecommendedRecipeIDs
        )

        guard let encoded = try? JSONEncoder().encode(data) else { return }
        UserDefaults.standard.set(encoded, forKey: storageKey)
    }

    private func makeRecommendations(from recipes: [Recipe], excluding plannedIDs: Set<UUID>) -> [UUID] {
        let previousWeekSet = Set(previousWeekRecipeIDs)
        let previousRecommendedSet = Set(previousRecommendedRecipeIDs)
        let exclusionSet = previousWeekSet.union(previousRecommendedSet).union(plannedIDs)

        let eligible = recipes.filter { recipe in
            !exclusionSet.contains(recipe.id)
        }

        let targetCount = min(weeklyRecipeCount, recipes.count)
        return selectRecommendations(from: eligible, targetCount: targetCount)
    }

    private func selectRecommendations(from recipes: [Recipe], targetCount: Int) -> [UUID] {
        var shuffled = recipes.shuffled()
        var selected: [UUID] = []
        var usedTagKeys = Set<String>()
        var untagged: [UUID] = []

        for recipe in shuffled {
            let tags = recipe.tagKeys
            if tags.isEmpty {
                untagged.append(recipe.id)
                continue
            }

            if tags.isDisjoint(with: usedTagKeys) {
                selected.append(recipe.id)
                usedTagKeys.formUnion(tags)
            }

            if selected.count >= targetCount {
                return Array(selected.prefix(targetCount))
            }
        }

        if selected.count < targetCount {
            for recipeID in untagged where selected.count < targetCount {
                selected.append(recipeID)
            }
        }

        if selected.count < targetCount {
            let selectedSet = Set(selected)
            shuffled.removeAll { selectedSet.contains($0.id) }
            for recipe in shuffled where selected.count < targetCount {
                selected.append(recipe.id)
            }
        }

        return Array(selected.prefix(targetCount))
    }
}
