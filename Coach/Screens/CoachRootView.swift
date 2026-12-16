import SwiftUI

/// Tabs: Clients · Library · Settings (PLAN, decision 38). Clients fill in at step 3.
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

/// Clients (DESIGN V1); the empty state for now.
struct ClientsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Add Your First Client", systemImage: "person.2")
            } description: {
                Text("Give them a template from the Library, schedule sessions and send them as a link in Telegram.")
            }
            .navigationTitle("Clients")
        }
    }
}
