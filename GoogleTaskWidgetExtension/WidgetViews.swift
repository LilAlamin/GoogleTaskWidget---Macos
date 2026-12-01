import AppIntents
import SwiftUI
import WidgetKit

struct GoogleTaskWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: GoogleTaskWidgetEntry

    private var homeDeepLinkURL: URL {
        URL(string: "\(AppConfig.urlScheme)://home")!
    }

    var body: some View {
        Group {
            if !entry.isConfigured {
                unconfiguredView
            } else {
                switch family {
                case .systemSmall:
                    smallView
                case .systemMedium:
                    mediumView
                case .systemLarge:
                    largeView
                default:
                    mediumView
                }
            }
        }
        .widgetURL(homeDeepLinkURL)
    }

    // MARK: - Unconfigured State

    private var unconfiguredView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                Text("Google Tasks")
                    .font(.headline)
            }
            Spacer()
            Text("Buka aplikasi Google Tasks di Menu Bar untuk login akun Google atau aktifkan Mode Demo.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - Small Widget

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.blue)
                Text(entry.listDisplayTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(entry.totalMatchingCount)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if entry.tasks.isEmpty {
                emptyStateView(compact: true)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(entry.tasks.prefix(3)) { task in
                        widgetTaskRow(task, showListBadge: false, showNotes: false, compact: true)
                    }
                }
                Spacer(minLength: 0)
                if entry.totalMatchingCount > 3 {
                    Text("+\(entry.totalMatchingCount - 3) lainnya")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Medium Widget

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 6) {
            widgetHeader

            if entry.tasks.isEmpty {
                emptyStateView(compact: false)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(entry.tasks.prefix(4)) { task in
                        widgetTaskRow(task, showListBadge: false, showNotes: false, compact: false)
                    }
                }
                Spacer(minLength: 0)
                if entry.totalMatchingCount > 4 {
                    Text("+\(entry.totalMatchingCount - 4) task lainnya")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Large Widget

    private var largeView: some View {
        VStack(alignment: .leading, spacing: 8) {
            widgetHeader

            Divider()

            if entry.tasks.isEmpty {
                emptyStateView(compact: false)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(entry.tasks.prefix(8)) { task in
                        widgetTaskRow(
                            task,
                            showListBadge: entry.configuration.effectiveListId == nil,
                            showNotes: true,
                            compact: false
                        )
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    if entry.totalMatchingCount > 8 {
                        Text("+\(entry.totalMatchingCount - 8) task lainnya")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Diperbarui \(entry.date, style: .time)")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Components

    private var widgetHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.blue)

            Text(entry.listDisplayTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            if entry.isDemoMode {
                Text("DEMO")
                    .font(.system(size: 8, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.orange.opacity(0.2))
                    .foregroundStyle(.orange)
                    .clipShape(Capsule())
            }

            Spacer()

            if entry.overdueCount > 0 {
                Text("\(entry.overdueCount) terlambat")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red.opacity(0.15))
                    .foregroundStyle(.red)
                    .clipShape(Capsule())
            }

            Button(intent: RefreshTasksIntent()) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func widgetTaskRow(
        _ task: GoogleTask,
        showListBadge: Bool,
        showNotes: Bool,
        compact: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: compact ? 6 : 8) {
            if task.isClassroom {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "graduationcap.fill")
                    .font(.system(size: compact ? 12 : 14))
                    .foregroundStyle(task.isCompleted ? .green : (task.isOverdue ? .red : .green))
            } else {
                Button(intent: ToggleTaskCompletionIntent(
                    taskId: task.id,
                    taskListId: task.taskListId,
                    markCompleted: !task.isCompleted
                )) {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: compact ? 13 : 15))
                        .foregroundStyle(task.isCompleted ? .green : (task.isOverdue ? .red : .blue))
                }
                .buttonStyle(.plain)
            }

            if compact {
                taskRowBody(task, showListBadge: showListBadge, showNotes: showNotes, compact: true)
            } else {
                Link(destination: task.detailDeepLinkURL) {
                    taskRowBody(task, showListBadge: showListBadge, showNotes: showNotes, compact: false)
                }
            }
        }
    }

    private func taskRowBody(
        _ task: GoogleTask,
        showListBadge: Bool,
        showNotes: Bool,
        compact: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title)
                    .font(compact ? .caption : .callout)
                    .strikethrough(task.isCompleted, color: .secondary)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    .lineLimit(1)

                if showNotes, let notes = task.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if !compact {
                HStack(spacing: 4) {
                    if showListBadge {
                        Text(task.taskListTitle)
                            .font(.system(size: 9))
                            .foregroundStyle(task.isClassroom ? .green : .secondary)
                            .lineLimit(1)
                    }
                    if let dueLabel = task.formattedDueDate {
                        Text(dueLabel)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(dueColor(for: task).opacity(0.14))
                            .foregroundStyle(dueColor(for: task))
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private func emptyStateView(compact: Bool) -> some View {
        VStack(spacing: 4) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(compact ? .title3 : .title2)
                .foregroundStyle(.green.opacity(0.75))
            Text("Semua beres!")
                .font(compact ? .caption : .callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func dueColor(for task: GoogleTask) -> Color {
        if task.isCompleted { return .secondary }
        if task.isOverdue { return .red }
        if task.isDueToday { return .blue }
        return .secondary
    }
}
