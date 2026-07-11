import SwiftUI

struct GroceryListView: View {
    @EnvironmentObject private var groceryStore: GroceryStore
    @State private var newItemName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionEyebrow(title: "Market List", tint: AppTheme.produce)
                        Text("Grouped for a faster shop.")
                            .font(.title3.weight(.heavy))
                            .foregroundStyle(AppTheme.ink)
                    }
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color.clear)

                Section {
                    HStack(spacing: 12) {
                        TextField("Add grocery item", text: $newItemName)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .onSubmit(addManualItem)

                        Button {
                            addManualItem()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .disabled(newItemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.vertical, 8)
                }
                .listRowBackground(AppTheme.card.opacity(0.55))

                ForEach(GroceryCategory.allCases, id: \.self) { category in
                    let items = items(in: category)
                    if !items.isEmpty {
                        Section {
                            ForEach(items) { item in
                                GroceryItemRow(item: item) {
                                    groceryStore.toggle(item)
                                } onDelete: {
                                    groceryStore.delete(item)
                                }
                            }
                        } header: {
                            HStack(spacing: 8) {
                                Image(systemName: category.icon)
                                Text(category.title)
                                Text("\(items.count)")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(category.tint.opacity(0.16), in: Capsule())
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(category.tint)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Grocery List")
            .tint(AppTheme.accent)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Clear Completed") {
                            groceryStore.clearCompleted()
                        }
                        .disabled(!groceryStore.items.contains { $0.isCompleted })

                        Button("Clear All", role: .destructive) {
                            groceryStore.clearAll()
                        }
                        .disabled(groceryStore.items.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .overlay {
                if groceryStore.items.isEmpty {
                    ContentUnavailableView(
                        "No Grocery Items",
                        systemImage: "cart",
                        description: Text("Add items here or send ingredients from a recipe.")
                    )
                    .padding(.top, 80)
                    .foregroundStyle(AppTheme.mutedInk)
                }
            }
        }
    }

    private func items(in category: GroceryCategory) -> [GroceryItem] {
        groceryStore.items
            .filter { $0.category == category }
            .sorted { lhs, rhs in
                if lhs.isCompleted != rhs.isCompleted {
                    return !lhs.isCompleted
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    private func addManualItem() {
        groceryStore.addItem(named: newItemName)
        newItemName = ""
    }
}

private extension GroceryCategory {
    var title: String {
        switch self {
        case .produce:
            return "Produce"
        case .dairy:
            return "Dairy"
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
        case .pantry:
            return AppTheme.pantry
        }
    }
}

private struct GroceryItemRow: View {
    let item: GroceryItem
    let onToggle: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isCompleted ? AppTheme.produce : AppTheme.mutedInk)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .strikethrough(item.isCompleted)
                    .foregroundStyle(item.isCompleted ? AppTheme.mutedInk : AppTheme.ink)

                if !item.sourceRecipeTitles.isEmpty {
                    Text("From \(item.sourceRecipeTitles.joined(separator: ", "))")
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedInk)
                        .lineLimit(2)
                }
            }

            Spacer()

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(AppTheme.mutedInk)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
        .listRowBackground(Color.clear)
    }
}
