import SwiftUI

struct RememberProduceIngredientsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var groceryStore: GroceryStore

    let recipe: Recipe

    @State private var selectedIndices: Set<Int>

    init(recipe: Recipe) {
        self.recipe = recipe
        _selectedIndices = State(initialValue: Set(recipe.ingredients.indices))
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Choose ingredients to remember as produce") {
                    Text("Use Save to remember checked ingredients as produce, or Delete to remove checked ingredients from the custom produce list.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedInk)

                    ForEach(recipe.ingredients.indices, id: \.self) { index in
                        Button {
                            toggle(index)
                        } label: {
                            HStack {
                                Image(systemName: selectedIndices.contains(index) ? "checkmark.circle.fill" : "circle")
                                Text(recipe.ingredients[index])
                                Spacer()
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }

                Section("Remove from Produce List") {
                    if groceryStore.rememberedProduceTerms.isEmpty {
                        Text("No custom produce ingredients saved yet.")
                            .foregroundStyle(AppTheme.mutedInk)
                    } else {
                        ForEach(groceryStore.rememberedProduceTerms, id: \.self) { term in
                            HStack {
                                Text(term)
                                Spacer()
                                Button(role: .destructive) {
                                    groceryStore.removeRememberedProduceTerm(term)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                        .labelStyle(.iconOnly)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove \(term) from produce list")
                            }
                        }
                        .onDelete { offsets in
                            let terms = groceryStore.rememberedProduceTerms
                            for offset in offsets {
                                groceryStore.removeRememberedProduceTerm(terms[offset])
                            }
                        }
                    }
                }
            }
            .navigationTitle("Remember Produce")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        groceryStore.rememberProduceIngredients(selectedIngredients)
                        dismiss()
                    }
                    .disabled(selectedIndices.isEmpty)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Delete", role: .destructive) {
                        groceryStore.removeRememberedProduceIngredients(selectedIngredients)
                        dismiss()
                    }
                    .disabled(selectedIndices.isEmpty)
                }
            }
        }
    }

    private var selectedIngredients: [String] {
        groceryStore.customProduceSelection(
            from: recipe.ingredients,
            selectedIndices: selectedIndices
        )
    }

    private func toggle(_ index: Int) {
        if selectedIndices.contains(index) {
            selectedIndices.remove(index)
        } else {
            selectedIndices.insert(index)
        }
    }
}
