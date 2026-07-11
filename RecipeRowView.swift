import SwiftUI

struct RecipeRowView: View {
    let recipe: Recipe

    var body: some View {
        CardContainer {
            HStack(alignment: .top, spacing: 14) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.accentSoft)
                    .frame(width: 48, height: 58)
                    .overlay {
                        Image(systemName: "fork.knife")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                    }

                VStack(alignment: .leading, spacing: 10) {
                    Text(recipe.title)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(AppTheme.ink)
                        .lineLimit(2)

                    if !recipe.tags.isEmpty {
                        FlowTagsView(tags: recipe.tags)
                    }

                    if !recipe.ingredients.isEmpty {
                        Label("\(recipe.ingredients.count) ingredients", systemImage: "list.bullet")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.mutedInk)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(AppTheme.mutedInk.opacity(0.55))
            }
        }
    }
}
