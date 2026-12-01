import AppKit
import SwiftUI

final class AppURLDelegate: NSObject, NSApplicationDelegate {
    var onOpenURL: ((URL) -> Void)?

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            onOpenURL?(url)
        }
    }
}

@main
struct GoogleTaskWidgetApp: App {
    @NSApplicationDelegateAdaptor(AppURLDelegate.self) private var appDelegate
    @StateObject private var store = TaskStore()
    @Environment(\.openWindow) private var openWindow

    init() {
        NotificationManager.shared.configure()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(store)
                .onAppear {
                    wireURLHandler()
                }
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

        Window("Google Tasks & Classroom", id: "dashboard") {
            MainDashboardView()
                .environmentObject(store)
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
        }
        .defaultSize(width: 1020, height: 660)

        Window("Pengaturan Google Tasks", id: "settings") {
            SettingsView()
                .environmentObject(store)
        }
        .windowResizability(.contentSize)
    }

    private func wireURLHandler() {
        appDelegate.onOpenURL = { url in
            Task { @MainActor in
                handleIncomingURL(url)
            }
        }
    }

    @MainActor
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme == AppConfig.urlScheme else { return }

        if url.host == "task",
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            let listId = comps.queryItems?.first(where: { $0.name == "listId" })?.value ?? ""
            let taskId = comps.queryItems?.first(where: { $0.name == "taskId" })?.value ?? ""
            if !taskId.isEmpty {
                store.selectTaskForDetail(listId: listId, taskId: taskId)
            }
        } else {
            store.reloadFromDisk()
        }

        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "dashboard")
    }
}
