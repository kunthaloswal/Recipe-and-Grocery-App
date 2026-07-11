import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            ContentView()
                .tabItem {
                    Label("Recipes", systemImage: "book.closed")
                }

            MealPlanView()
                .tabItem {
                    Label("Weekly Plan", systemImage: "calendar")
                }

            GroceryListView()
                .tabItem {
                    Label("Grocery", systemImage: "cart")
                }
        }
    }
}
