import SwiftUI

struct IngredientSelectionRequest: Identifiable {
    let id = UUID()
    let recipeTitle: String
    let category: GroceryCategory
    let ingredients: [String]
}

struct IngredientSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var groceryStore: GroceryStore

    let request: IngredientSelectionRequest
    @State private var selectedIndices: Set<Int>

    init(request: IngredientSelectionRequest) {
        self.request = request
        _selectedIndices = State(initialValue: Set(request.ingredients.indices))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if request.ingredients.isEmpty {
                        ContentUnavailableView(
                            "No \(request.category.title)",
                            systemImage: request.category.icon,
                            description: Text("This recipe does not have ingredients tagged as \(request.category.title.lowercased()).")
                        )
                    } else {
                        ForEach(request.ingredients.indices, id: \.self) { index in
                            Button {
                                toggle(index)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selectedIndices.contains(index) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selectedIndices.contains(index) ? request.category.tint : AppTheme.mutedInk)

                                    Text(request.ingredients[index])
                                        .foregroundStyle(AppTheme.ink)

                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Label(request.category.title, systemImage: request.category.icon)
                        .foregroundStyle(request.category.tint)
                } footer: {
                    if !request.ingredients.isEmpty {
                        Text("All \(request.category.title.lowercased()) are selected by default. Unselect anything you do not need before adding to cart.")
                    }
                }
            }
            .navigationTitle("Add \(request.category.title)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Add to Cart") {
                        groceryStore.addIngredients(selectedIngredients, as: request.category, sourceRecipeTitle: request.recipeTitle)
                        dismiss()
                    }
                    .disabled(selectedIndices.isEmpty)
                }
            }
        }
    }

    private var selectedIngredients: [String] {
        request.ingredients.enumerated().compactMap { index, ingredient in
            selectedIndices.contains(index) ? ingredient : nil
        }
    }

    private func toggle(_ index: Int) {
        if selectedIndices.contains(index) {
            selectedIndices.remove(index)
        } else {
            selectedIndices.insert(index)
        }
    }
}

extension GroceryCategory {
    var title: String {
        switch self {
        case .produce:
            return "Veggies"
        case .dairy:
            return "Dairy"
        case .spices:
            return "Spices"
        case .pantry:
            return "Pantry"
        }
    }

    var icon: String {
        switch self {
        case .produce:
            return "leaf"
        case .dairy:
            return "drop"
        case .spices:
            return "flame"
        case .pantry:
            return "cabinet"
        }
    }

    var tint: Color {
        switch self {
        case .produce:
            return AppTheme.produce
        case .dairy:
            return AppTheme.dairy
        case .spices:
            return AppTheme.spices
        case .pantry:
            return AppTheme.pantry
        }
    }
}
