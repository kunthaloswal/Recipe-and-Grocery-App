import SwiftUI

@main
struct RecipeBookApp: App {
    @StateObject private var recipeStore = RecipeStore()
    @StateObject private var groceryStore = GroceryStore()
    @StateObject private var mealPlanStore = MealPlanStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(recipeStore)
                .environmentObject(groceryStore)
                .environmentObject(mealPlanStore)
        }
    }
}
