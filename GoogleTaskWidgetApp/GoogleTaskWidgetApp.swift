import SwiftUI

@main
struct GoogleTaskWidgetApp: App {
    @StateObject private var store = TaskStore()

    init() {
        NotificationManager.shared.configure()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(store)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: store.overdueCount > 0 ? "checklist.unchecked" : "checkmark.circle")
                if store.isReadyToDisplayTasks && store.incompleteCount > 0 {
                    Text("\(store.incompleteCount)")
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)

        Window("Pengaturan Google Tasks", id: "settings") {
            SettingsView()
                .environmentObject(store)
        }
        .windowResizability(.contentSize)
    }
}
