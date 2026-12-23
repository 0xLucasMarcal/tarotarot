import SwiftUI

struct HistoryView: View {
    @Environment(AppState.self) private var app
    @State private var showSignIn = false

    var body: some View {
        @Bindable var app = app
        Group {
            if app.isGuest {
                EmptyState(
                    icon: "clock.arrow.circlepath",
                    titleKey: "history.signIn",
                    actionKey: "common.signIn",
                    action: { showSignIn = true }
                )
            } else if app.readings.isEmpty, app.isLoadingReadings {
                ProgressView()
            } else if app.readings.isEmpty, app.readingsLoadFailed {
                EmptyState(
                    icon: "wifi.exclamationmark",
                    titleKey: "history.load.error",
                    actionKey: "common.retry",
                    action: { Task { await app.loadReadings() } }
                )
            } else if app.readings.isEmpty {
                EmptyState(
                    icon: "clock.arrow.circlepath",
                    titleKey: "history.empty",
                    actionKey: "history.empty.action",
                    action: nil
                )
            } else {
                List {
                    ForEach(app.readings) { reading in
                        NavigationLink {
                            ReadingDetailView(reading: reading)
                                .padding(.horizontal, 20)
                                .navigationTitle(Text("history.detail"))
                        } label: {
                            row(reading)
                        }
                    }
                    .onDelete { app.deleteReading(at: $0) }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(Text("history.title"))
        .background(Theme.background.ignoresSafeArea())
        .task { if app.readingsLoadFailed { await app.loadReadings() } }
        .sheet(isPresented: $showSignIn) { SignInSheet() }
        .alert("history.delete.error", isPresented: $app.readingDeleteFailed) {
            Button("common.ok", role: .cancel) {}
        }
    }

    private func row(_ reading: Reading) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(reading.spread.titleKey)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(reading.title).font(.headline)
            HStack {
                Text(reading.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if reading.creditsCharged == 0 {
                    Text("home.free")
                        .font(.caption)
                        .foregroundStyle(Theme.gold)
                } else {
                    Text("\(reading.creditsCharged)")
                        .font(.caption)
                        .foregroundStyle(Theme.gold)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack { HistoryView() }
        .environment(AppState.preview(authState: .signedIn))
}
