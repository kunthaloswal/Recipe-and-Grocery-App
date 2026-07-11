import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var recipeStore: RecipeStore
    @State private var searchText = ""
    @State private var showingAddRecipe = false

    private var filteredRecipes: [Recipe] {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return recipeStore.recipes
        }

        let query = searchText.lowercased()
        return recipeStore.recipes.filter { recipe in
            recipe.title.lowercased().contains(query)
            || recipe.ingredients.joined(separator: " ").lowercased().contains(query)
            || recipe.instructions.joined(separator: " ").lowercased().contains(query)
            || recipe.tags.joined(separator: " ").lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionEyebrow(title: "Kitchen Library")
                        Text("Your saved recipes, ready to plan and shop.")
                            .font(.title2.weight(.heavy))
                            .foregroundStyle(AppTheme.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 4)

                    if filteredRecipes.isEmpty {
                        ContentUnavailableView(
                            "No Recipes",
                            systemImage: "book.closed",
                            description: Text("Add a recipe with screenshots, dictation, or manual entry.")
                        )
                        .padding(.top, 80)
                    } else {
                        ForEach(filteredRecipes) { recipe in
                            NavigationLink {
                                RecipeDetailView(recipe: recipe)
                            } label: {
                                RecipeRowView(recipe: recipe)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete", role: .destructive) {
                                    recipeStore.delete(recipe)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(AppTheme.background)
            .navigationTitle("Recipes")
            .searchable(text: $searchText, prompt: "Search recipes")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddRecipe = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddRecipe) {
                AddRecipeView()
            }
        }
    }
}
