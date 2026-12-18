import SwiftUI

struct ProfileEditorView: View {
    @Environment(AppState.self) private var app
    @State private var name = ""
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                TextField("settings.profile.name", text: $name)
            }
            Section {
                Button("common.done") {
                    Task {
                        await app.updateProfile(displayName: name)
                        saved = true
                    }
                }
            }
        }
        .onAppear { name = app.displayName }
        .navigationTitle(Text("settings.profile"))
        .alert("common.done", isPresented: $saved) {
            Button("common.ok", role: .cancel) {}
        }
    }
}

#Preview {
    NavigationStack { ProfileEditorView() }
        .environment(AppState.preview(authState: .signedIn))
}
