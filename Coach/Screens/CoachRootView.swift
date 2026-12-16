import SwiftUI

/// Tabs: Clients · Library · Settings (PLAN, decision 38). Empty for now: each fills in its own step.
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

/// Library (DESIGN V5); the empty state for now.
struct LibraryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Build Your First Template", systemImage: "list.bullet.rectangle")
            } description: {
                Text("A template from the Library can go to any client: they get their own copy.")
            }
            .navigationTitle("Library")
        }
    }
}

/// Settings (DESIGN V6); empty for now.
struct CoachSettingsView: View {
    var body: some View {
        NavigationStack {
            Form {}
                .navigationTitle("Settings")
        }
    }
}
