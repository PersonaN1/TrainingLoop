import SwiftUI
import TrainingLoopCore

/// Settings (PLAN, decision 38; DESIGN V6): TrainingLoop's Settings (V12) without the groups Coach has no use for,
/// plus the coach's signature first. No language row (the system setting, as in TrainingLoop) and no iCloud row.
/// Exercises: hidden built-in ones and the archive, the same screens as TrainingLoop's.
struct CoachSettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(CoachSignature.self) private var signature

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        CoachNameView()
                    } label: {
                        LabeledContent("Coach Name") {
                            if signature.hasName {
                                Text(signature.name)
                            } else {
                                Text("Not Set").foregroundStyle(.tertiary)
                            }
                        }
                    }
                } header: {
                    Text("Signature")
                } footer: {
                    Text("This is how clients see your shipments.")
                }

                Section("Workout") {
                    Picker("Units", selection: $settings.weightUnit) {
                        ForEach(WeightUnit.allCases, id: \.self) { unit in
                            Text(unit.title).tag(unit)
                        }
                    }
                }

                Section("Display") {
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(AppSettings.Theme.allCases, id: \.self) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }
                }

                ExerciseSettingsSection()

                Section("About") {
                    Link("Privacy Policy", destination: CoachSupportLinks.privacy)
                    Link("Support", destination: CoachSupportLinks.support)
                    LabeledContent("Version", value: Bundle.main.versionString)
                }
            }
            .navigationTitle("Settings")
        }
    }
}

/// The Coach name on its own screen: typed here or on the first shipment (DESIGN V4), saved when leaving.
struct CoachNameView: View {
    @Environment(CoachSignature.self) private var signature
    @State private var draft = ""
    /// The name when the screen opened: leaving without an edit keeps a name iCloud brought meanwhile.
    @State private var original = ""
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            Section {
                TextField("Ivan Petrov", text: $draft)
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($focused)
                    .onSubmit { signature.rename(draft) }
                    .onChange(of: draft) { _, text in
                        if text.count > CoachSignature.maxNameLength {
                            draft = String(text.prefix(CoachSignature.maxNameLength))
                        }
                    }
            } footer: {
                Text("Clients see it in TrainingLoop: “Workouts from …”.")
            }
        }
        .navigationTitle("Coach Name")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            draft = signature.name
            original = signature.name
            focused = true
        }
        .onDisappear {
            if draft != original { signature.rename(draft) }
        }
    }
}

/// Coach's pages in the project's GitHub Pages site, `site/coach/` (PLAN, decision 44; published at step 6).
enum CoachSupportLinks {
    static let privacy = URL(string: "https://personan1.github.io/TrainingLoop/coach/privacy/")!
    static let support = URL(string: "https://personan1.github.io/TrainingLoop/coach/support/")!
}

#Preview {
    CoachSettingsView()
        .environment(AppSettings())
        .environment(CoachSignature(defaults: UserDefaults(suiteName: "preview")!))
}
