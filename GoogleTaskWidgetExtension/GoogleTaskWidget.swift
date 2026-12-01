import AppIntents
import SwiftUI
import WidgetKit

struct GoogleTaskWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: GoogleTasksWidgetConfigurationIntent
    let tasks: [GoogleTask]
    let totalMatchingCount: Int
    let overdueCount: Int
    let isConfigured: Bool
    let isDemoMode: Bool
    let listDisplayTitle: String
}

struct GoogleTaskWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> GoogleTaskWidgetEntry {
        let sample = DemoDataProvider.sampleSnapshot()
        let active = SharedStore.filterAndSort(tasks: sample.tasks, listId: nil, dueFilter: .all, showCompleted: false)
        return GoogleTaskWidgetEntry(
            date: Date(),
            configuration: GoogleTasksWidgetConfigurationIntent(),
            tasks: active,
            totalMatchingCount: active.count,
            overdueCount: active.filter(\.isOverdue).count,
            isConfigured: true,
            isDemoMode: true,
            listDisplayTitle: "Google Tasks"
        )
    }

    func snapshot(for configuration: GoogleTasksWidgetConfigurationIntent, in context: Context) async -> GoogleTaskWidgetEntry {
        let store = SharedStore.shared
        let settings = store.loadSettings()
        let isAuthed = store.loadTokens() != nil || store.loadClassroomTokens() != nil
        var snap = store.loadSnapshot()

        if !isAuthed && !settings.demoMode && context.isPreview {
            snap = DemoDataProvider.sampleSnapshot()
            return buildEntry(from: snap, configuration: configuration, isConfigured: true, isDemoMode: true)
        }

        return buildEntry(
            from: snap,
            configuration: configuration,
            isConfigured: isAuthed || settings.demoMode,
            isDemoMode: settings.demoMode
        )
    }

    func timeline(for configuration: GoogleTasksWidgetConfigurationIntent, in context: Context) async -> Timeline<GoogleTaskWidgetEntry> {
        let store = SharedStore.shared
        let settings = store.loadSettings()
        let isAuthed = store.loadTokens() != nil || store.loadClassroomTokens() != nil
        var snap = store.loadSnapshot()

        // Opportunistically refresh from Google Tasks API if cache is older than 60 seconds
        if isAuthed && !settings.demoMode {
            let age = Date().timeIntervalSince(snap.lastUpdated)
            if age > 60 {
                if let fresh = try? await GoogleTasksAPI.shared.syncAll() {
                    snap = fresh
                }
            }
        }

        let entry = buildEntry(
            from: snap,
            configuration: configuration,
            isConfigured: isAuthed || settings.demoMode,
            isDemoMode: settings.demoMode
        )

        let refreshMinutes = max(15, settings.syncIntervalMinutes)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: refreshMinutes, to: Date())
            ?? Date().addingTimeInterval(900)

        return Timeline(entries: [entry], policy: .after(nextUpdate))
    }

    private func buildEntry(
        from snapshot: CachedTasksSnapshot,
        configuration: GoogleTasksWidgetConfigurationIntent,
        isConfigured: Bool,
        isDemoMode: Bool
    ) -> GoogleTaskWidgetEntry {
        let filtered = SharedStore.filterAndSort(
            tasks: snapshot.tasks,
            listId: configuration.effectiveListId,
            dueFilter: configuration.dueFilter.dueDateFilter,
            showCompleted: configuration.showCompleted
        )

        let title: String
        if let list = configuration.taskList, list.id != TaskListEntity.allLists.id {
            title = list.title
        } else if configuration.dueFilter != .all {
            title = "Tasks • \(configuration.dueFilter.dueDateFilter.displayName)"
        } else {
            title = "Google Tasks"
        }

        return GoogleTaskWidgetEntry(
            date: Date(),
            configuration: configuration,
            tasks: filtered,
            totalMatchingCount: filtered.count,
            overdueCount: filtered.filter(\.isOverdue).count,
            isConfigured: isConfigured,
            isDemoMode: isDemoMode,
            listDisplayTitle: title
        )
    }
}

struct GoogleTaskWidget: Widget {
    let kind: String = AppConfig.widgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: GoogleTasksWidgetConfigurationIntent.self,
            provider: GoogleTaskWidgetProvider()
        ) { entry in
            GoogleTaskWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Google Tasks")
        .description("Lihat dan centang reminder Google Tasks langsung dari Desktop atau Notification Center Mac.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
