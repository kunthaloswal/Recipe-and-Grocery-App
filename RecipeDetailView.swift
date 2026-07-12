import SwiftUI

struct RecipeDetailView: View {
    @EnvironmentObject private var recipeStore: RecipeStore
    @EnvironmentObject private var groceryStore: GroceryStore
    @EnvironmentObject private var mealPlanStore: MealPlanStore

    let recipe: Recipe

    @State private var showingEditRecipe = false
    @State private var showingEditTags = false
    @State private var showingRememberProduce = false
    @State private var ingredientSelectionRequest: IngredientSelectionRequest?
    @State private var groceryConfirmationMessage: String?
    @State private var scaleFactor = 1.0

    private var currentRecipe: Recipe {
        recipeStore.recipes.first { $0.id == recipe.id } ?? recipe
    }

    private var scaledIngredients: [String] {
        currentRecipe.ingredients.map { scaledIngredient($0, by: scaleFactor) }
    }

    var body: some View {
        let recipe = currentRecipe

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionEyebrow(title: "Recipe")
                    Text(recipe.title)
                        .font(.largeTitle.weight(.heavy))
                        .foregroundStyle(AppTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    if !recipe.ingredients.isEmpty {
                        Label("\(recipe.ingredients.count) ingredients", systemImage: "list.bullet")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppTheme.mutedInk)
                    }
                }

                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionEyebrow(title: "Tags")

                        if recipe.tags.isEmpty {
                            Text("No tags yet.")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.mutedInk)
                        } else {
                            FlowTagsView(tags: recipe.tags)
                        }

                        Button("Edit Tags") {
                            showingEditTags = true
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }

                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionEyebrow(title: "Ingredients", tint: AppTheme.produce)

                            Spacer()

                            Menu {
                                ForEach([0.5, 1.0, 1.5, 2.0, 3.0], id: \.self) { factor in
                                    Button(scaleTitle(for: factor)) {
                                        scaleFactor = factor
                                    }
                                }
                            } label: {
                                Label(scaleTitle(for: scaleFactor), systemImage: "arrow.up.left.and.arrow.down.right")
                                    .font(.caption.weight(.semibold))
                            }

                            Button("Remember Veggies") {
                                showingRememberProduce = true
                            }
                            .font(.caption.weight(.semibold))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(scaledIngredients, id: \.self) { ingredient in
                                HStack(alignment: .top, spacing: 9) {
                                    Circle()
                                        .fill(AppTheme.produce.opacity(0.75))
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 8)

                                    Text(ingredient)
                                        .foregroundStyle(AppTheme.ink)
                                }
                            }
                        }

                        HStack(spacing: 12) {
                            Button("Add Veggies") {
                                ingredientSelectionRequest = ingredientRequest(for: .produce, recipe: recipe)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AppTheme.produce)

                            Button("Add Dairy") {
                                groceryStore.addDairyIngredients(from: scaledIngredients, sourceRecipeTitle: recipe.title)
                                showGroceryConfirmation("Dairy ingredients added to grocery list.")
                            }
                            .buttonStyle(.bordered)
                            .tint(AppTheme.dairy)
                        }
                    }
                }

                if !recipe.instructions.isEmpty {
                    CardContainer {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionEyebrow(title: "Instructions", tint: AppTheme.tomato)

                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(recipe.instructions.indices, id: \.self) { index in
                                    HStack(alignment: .top, spacing: 12) {
                                        Text("\(index + 1)")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(AppTheme.tomato)
                                            .frame(width: 24, height: 24)
                                            .background(AppTheme.accentSoft, in: Circle())

                                        Text(recipe.instructions[index])
                                            .foregroundStyle(AppTheme.ink)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .background(AppTheme.background)
        .navigationTitle(recipe.title)
        .navigationBarTitleDisplayMode(.inline)
        .tint(AppTheme.accent)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button("All Ingredients") {
                        groceryStore.addIngredients(from: scaledIngredients, sourceRecipeTitle: recipe.title)
                        showGroceryConfirmation("All ingredients added to grocery list.")
                    }

                    Button("Veggies + Dairy") {
                        groceryStore.addProduceAndDairyIngredients(from: scaledIngredients, sourceRecipeTitle: recipe.title)
                        showGroceryConfirmation("Veggies and dairy ingredients added to grocery list.")
                    }

                    Button("Spices") {
                        groceryStore.addSpiceIngredients(from: scaledIngredients, sourceRecipeTitle: recipe.title)
                        showGroceryConfirmation("Spices added to grocery list.")
                    }
                } label: {
                    Label("Add Ingredients", systemImage: "cart.badge.plus")
                }

                Button {
                    mealPlanStore.toggleRecipe(recipe, from: recipeStore.recipes)
                } label: {
                    Label(
                        mealPlanStore.isPlanned(recipe) ? "Remove from Weekly Planner" : "Add to Weekly Planner",
                        systemImage: "calendar.badge.plus"
                    )
                }

                Button {
                    showingEditRecipe = true
                } label: {
                    Image(systemName: "pencil")
                }
            }
        }
        .sheet(isPresented: $showingEditRecipe) {
            AddRecipeView(recipe: recipe)
        }
        .sheet(isPresented: $showingEditTags) {
            EditTagsView(recipe: recipe)
        }
        .sheet(isPresented: $showingRememberProduce) {
            RememberProduceIngredientsView(recipe: recipe)
        }
        .sheet(item: $ingredientSelectionRequest) { request in
            IngredientSelectionView(request: request)
        }
        .alert("Grocery List Updated", isPresented: Binding(
            get: { groceryConfirmationMessage != nil },
            set: { if !$0 { groceryConfirmationMessage = nil } }
        )) {
            Button("OK", role: .cancel) { groceryConfirmationMessage = nil }
        } message: {
            Text(groceryConfirmationMessage ?? "")
        }
    }

    private func showGroceryConfirmation(_ message: String) {
        groceryConfirmationMessage = message
    }

    private func ingredientRequest(for category: GroceryCategory, recipe: Recipe) -> IngredientSelectionRequest {
        IngredientSelectionRequest(
            recipeTitle: recipe.title,
            category: category,
            ingredients: groceryStore.ingredients(in: category, from: scaledIngredients)
        )
    }

    private func scaleTitle(for factor: Double) -> String {
        factor == 1 ? "1x" : "\(factor.cleanScale)x"
    }

    private func scaledIngredient(_ ingredient: String, by factor: Double) -> String {
        guard factor != 1 else { return ingredient }

        let pattern = #"^(\s*)(\d+(?:\.\d+)?|\d+/\d+)(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: ingredient, range: NSRange(ingredient.startIndex..., in: ingredient)),
              match.numberOfRanges == 4,
              let quantityRange = Range(match.range(at: 2), in: ingredient) else {
            return ingredient
        }

        let quantityText = String(ingredient[quantityRange])
        guard let quantity = numericValue(from: quantityText) else { return ingredient }

        let scaled = formatQuantity(quantity * factor)
        let prefixRange = Range(match.range(at: 1), in: ingredient).map { String(ingredient[$0]) } ?? ""
        let restRange = Range(match.range(at: 3), in: ingredient).map { String(ingredient[$0]) } ?? ""
        return "\(prefixRange)\(scaled)\(restRange)"
    }

    private func numericValue(from text: String) -> Double? {
        if text.contains("/") {
            let parts = text.split(separator: "/").compactMap { Double($0) }
            guard parts.count == 2, parts[1] != 0 else { return nil }
            return parts[0] / parts[1]
        }

        return Double(text)
    }

    private func formatQuantity(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded.rounded() == rounded {
            return String(Int(rounded))
        }

        let commonFractions: [(Double, String)] = [
            (0.25, "1/4"),
            (0.33, "1/3"),
            (0.5, "1/2"),
            (0.67, "2/3"),
            (0.75, "3/4")
        ]

        let whole = floor(rounded)
        let fraction = rounded - whole
        if let match = commonFractions.first(where: { abs($0.0 - fraction) < 0.03 }) {
            return whole > 0 ? "\(Int(whole)) \(match.1)" : match.1
        }

        return String(format: "%.2f", rounded).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    }
}

private extension Double {
    var cleanScale: String {
        rounded() == self ? String(Int(self)) : String(self)
    }
}

private struct EditTagsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var recipeStore: RecipeStore

    let recipe: Recipe
    @State private var tagsText: String

    init(recipe: Recipe) {
        self.recipe = recipe
        _tagsText = State(initialValue: recipe.tags.joined(separator: ", "))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tags") {
                    TextField("Comma-separated tags", text: $tagsText)
                        .textInputAutocapitalization(.words)

                    Text("Tags help the weekly planner avoid recommending too many similar recipes.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedInk)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Edit Tags")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = recipe
                        updated.tags = Recipe.normalizedTags(splitListText(tagsText))
                        recipeStore.update(updated)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct FlowTagsView: View {
    let tags: [String]

    var body: some View {
        WrappingTagLayout(tags: tags)
    }
}

private struct WrappingTagLayout: View {
    let tags: [String]

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 80), alignment: .leading)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.softFill, in: Capsule())
            }
        }
    }
}
