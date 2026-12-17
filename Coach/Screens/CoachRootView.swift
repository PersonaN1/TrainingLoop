import SwiftUI

/// Tabs: Clients · Library · Settings (PLAN, decision 38).
struct CoachRootView: View {
    var body: some View {
        TabView {
            ClientsView()
                .tabItem { Label("Clients", systemImage: "person.2") }
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
            CoachSettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
