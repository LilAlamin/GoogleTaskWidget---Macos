import AppKit
import SwiftUI

/// Switches activation policy dynamically so the Dashboard window participates natively
/// in macOS Stage Manager, Mission Control, and Cmd+Tab while keeping the app hidden
/// from the Dock when only the Menu Bar icon is running.
@MainActor
enum WindowActivationManager {
    static func enterRegularMode() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    static func leaveRegularModeIfNoWindowsVisible() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let hasVisibleMainWindow = NSApp.windows.contains { window in
                window.isVisible
                    && window.level == .normal
                    && !window.className.contains("MenuBarExtra")
                    && window.title == "Google Tasks & Classroom"
            }
            if !hasVisibleMainWindow && NSApp.activationPolicy() != .accessory {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}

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
                .onAppear {
                    WindowActivationManager.enterRegularMode()
                }
                .onDisappear {
                    WindowActivationManager.leaveRegularModeIfNoWindowsVisible()
                }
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

        WindowActivationManager.enterRegularMode()
        openWindow(id: "dashboard")
    }
}
