import SwiftUI

struct MealPlanView: View {
    @EnvironmentObject private var recipeStore: RecipeStore
    @EnvironmentObject private var groceryStore: GroceryStore
    @EnvironmentObject private var mealPlanStore: MealPlanStore

    @State private var selectedSegment: MealPlanSegment = .chosen
    @State private var showRecommendedRecipes = true
    @State private var showAllRecipes = true
    @State private var ingredientSelectionRequest: IngredientSelectionRequest?

    private var plannedRecipes: [Recipe] {
        mealPlanStore.plannedRecipes(from: recipeStore.recipes)
    }

    private var recommendedRecipes: [Recipe] {
        mealPlanStore.recommendedRecipes(from: recipeStore.recipes)
    }

    private var allUnchosenRecipes: [Recipe] {
        let chosenIDs = Set(mealPlanStore.plannedRecipeIDs)
        return recipeStore.recipes.filter { !chosenIDs.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionEyebrow(title: "This Week", tint: AppTheme.tomato)
                        Text("Choose once, shop once, cook with less friction.")
                            .font(.title3.weight(.heavy))
                            .foregroundStyle(AppTheme.ink)
                    }
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color.clear)

                Section {
                    Picker("Planner View", selection: $selectedSegment) {
                        ForEach(MealPlanSegment.allCases) { segment in
                            Text(segment.title).tag(segment)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                    .listRowBackground(Color.clear)
                }

                switch selectedSegment {
                case .chosen:
                    chosenSection
                case .recommended:
                    recommendedSection
                case .allRecipes:
                    allRecipesSection
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Weekly Planner")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Start New Week") {
                        mealPlanStore.clearAll(from: recipeStore.recipes)
                        selectedSegment = .chosen
                    }
                }
            }
            .onAppear {
                mealPlanStore.ensureRecommendations(from: recipeStore.recipes)
            }
            .sheet(item: $ingredientSelectionRequest) { request in
                IngredientSelectionView(request: request)
            }
        }
    }

    private var chosenSection: some View {
        Section("Chosen for Week") {
            if plannedRecipes.isEmpty {
                Text("No recipes chosen yet.")
                    .foregroundStyle(AppTheme.mutedInk)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(plannedRecipes) { recipe in
                    RecipePlanRow(
                        recipe: recipe,
                        actionTitle: "Remove",
                        actionSystemImage: "minus.circle",
                        secondaryActionTitle: "Add Veggies",
                        secondaryActionSystemImage: "cart.badge.plus"
                    ) {
                        mealPlanStore.toggleRecipe(recipe, from: recipeStore.recipes)
                    } secondaryAction: {
                        ingredientSelectionRequest = ingredientRequest(for: .produce, recipe: recipe)
                    }
                }
            }
        }
    }

    private var recommendedSection: some View {
        Section {
            DisclosureGroup(isExpanded: $showRecommendedRecipes) {
                if recommendedRecipes.isEmpty {
                    Text("No more recommendations right now.")
                        .foregroundStyle(AppTheme.mutedInk)
                } else {
                    ForEach(recommendedRecipes) { recipe in
                        RecipePlanRow(recipe: recipe, actionTitle: "Add", actionSystemImage: "plus.circle.fill") {
                            mealPlanStore.toggleRecipe(recipe, from: recipeStore.recipes)
                        }
                    }
                }
            } label: {
                HStack {
                    Text("Recommended")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(AppTheme.ink)

                    Spacer()

                    Text("\(recommendedRecipes.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.mutedInk)
                }
            }
        }
        .listRowBackground(Color.clear)
    }

    private var allRecipesSection: some View {
        Section {
            DisclosureGroup(isExpanded: $showAllRecipes) {
                if allUnchosenRecipes.isEmpty {
                    Text("All recipes are already chosen for this week.")
                        .foregroundStyle(AppTheme.mutedInk)
                } else {
                    ForEach(allUnchosenRecipes) { recipe in
                        RecipePlanRow(recipe: recipe, actionTitle: "Add", actionSystemImage: "plus.circle.fill") {
                            mealPlanStore.toggleRecipe(recipe, from: recipeStore.recipes)
                        }
                    }
                }
            } label: {
                HStack {
                    Text("All Recipes")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(AppTheme.ink)

                    Spacer()

                    Text("\(allUnchosenRecipes.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.mutedInk)
                }
            }
        }
        .listRowBackground(Color.clear)
    }

    private func ingredientRequest(for category: GroceryCategory, recipe: Recipe) -> IngredientSelectionRequest {
        IngredientSelectionRequest(
            recipeTitle: recipe.title,
            category: category,
            ingredients: groceryStore.ingredients(in: category, from: recipe.ingredients)
        )
    }
}

private enum MealPlanSegment: String, CaseIterable, Identifiable {
    case chosen
    case recommended
    case allRecipes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chosen:
            return "Chosen"
        case .recommended:
            return "Recommended"
        case .allRecipes:
            return "All Recipes"
        }
    }
}

private struct RecipePlanRow: View {
    let recipe: Recipe
    let actionTitle: String
    let actionSystemImage: String
    var secondaryActionTitle: String? = nil
    var secondaryActionSystemImage: String? = nil
    let action: () -> Void
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink {
                RecipeDetailView(recipe: recipe)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(recipe.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)

                    if !recipe.tags.isEmpty {
                        Text(recipe.tags.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(AppTheme.mutedInk)
                    }
                }
            }

            if let secondaryActionTitle, let secondaryActionSystemImage, let secondaryAction {
                Button(action: secondaryAction) {
                    Label(secondaryActionTitle, systemImage: secondaryActionSystemImage)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(secondaryActionTitle)
            }

            Button(action: action) {
                Label(actionTitle, systemImage: actionSystemImage)
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(actionTitle)
        }
        .padding(.vertical, 8)
        .listRowBackground(Color.clear)
    }
}
