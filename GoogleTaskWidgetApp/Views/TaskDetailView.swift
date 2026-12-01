import AppKit
import SwiftUI

struct TaskDetailView: View {
    @EnvironmentObject var store: TaskStore
    @Environment(\.dismiss) private var dismiss
    var embedded: Bool = false

    private var currentTask: GoogleTask? {
        guard let selected = store.selectedTaskForDetail else { return nil }
        return store.snapshot.tasks.first(where: { $0.id == selected.id && $0.taskListId == selected.taskListId }) ?? selected
    }

    var body: some View {
        Group {
            if let task = currentTask {
                detailContent(for: task)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text("Pilih tugas untuk melihat detailnya")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(
            minWidth: embedded ? 340 : 460,
            idealWidth: embedded ? 420 : 500,
            minHeight: embedded ? 400 : 420,
            idealHeight: embedded ? 600 : 500
        )
    }

    private func detailContent(for task: GoogleTask) -> some View {
        VStack(spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Label(
                        task.isClassroom ? "Google Classroom" : "Google Tasks",
                        systemImage: task.isClassroom ? "graduationcap.fill" : "checkmark.circle.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background((task.isClassroom ? Color.green : Color.blue).opacity(0.15))
                    .foregroundStyle(task.isClassroom ? .green : .blue)
                    .clipShape(Capsule())

                    Text(task.taskListTitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer()

                    statusBadge(for: task)
                }

                Text(task.title)
                    .font(.title2.weight(.bold))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    if let fullDue = task.formattedFullDueDate {
                        Label(fullDue, systemImage: "calendar.badge.clock")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(dueColor(for: task))
                    } else {
                        Label("Tidak ada batas waktu", systemImage: "calendar")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    if let points = task.maxPoints, points > 0 {
                        Label("\(Int(points)) poin", systemImage: "star.fill")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.03))

            Divider()

            // Scrollable description + attachments
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.isClassroom ? "Instruksi Tugas" : "Catatan")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)

                        if let notes = task.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                            Text(notes)
                                .font(.body)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.primary.opacity(0.04))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else {
                            Text("Tidak ada deskripsi atau catatan tambahan.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .italic()
                        }
                    }

                    if let attachments = task.attachments, !attachments.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Lampiran & Materi")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)

                            ForEach(attachments) { att in
                                Button {
                                    if let url = URL(string: att.url) {
                                        NSWorkspace.shared.open(url)
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: iconName(for: att.kind))
                                            .font(.title3)
                                            .foregroundStyle(.blue)
                                            .frame(width: 24)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(att.title)
                                                .font(.callout.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(att.url)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(10)
                                    .background(Color.primary.opacity(0.04))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer Actions
            HStack(spacing: 10) {
                if task.isClassroom {
                    if let link = task.externalURL, let url = URL(string: link) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label("Buka di Google Classroom", systemImage: "safari")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }
                } else {
                    Button {
                        Task { await store.toggleTask(task) }
                    } label: {
                        Label(
                            task.isCompleted ? "Tandai Belum Selesai" : "Tandai Selesai",
                            systemImage: task.isCompleted ? "arrow.uturn.backward.circle" : "checkmark.circle.fill"
                        )
                    }
                    .buttonStyle(.borderedProminent)

                    Button(role: .destructive) {
                        Task {
                            await store.deleteTask(task)
                            store.selectedTaskForDetail = nil
                            dismiss()
                        }
                    } label: {
                        Label("Hapus", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()

                if !embedded {
                    Button("Tutup") {
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func statusBadge(for task: GoogleTask) -> some View {
        let (label, color): (String, Color) = {
            if task.isCompleted {
                return (task.isClassroom ? "Diserahkan" : "Selesai", .green)
            }
            if task.isOverdue {
                return ("Terlambat", .red)
            }
            return (task.isClassroom ? "Ditugaskan" : "Aktif", .blue)
        }()

        return Text(label)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func dueColor(for task: GoogleTask) -> Color {
        if task.isCompleted { return .secondary }
        if task.isOverdue { return .red }
        if task.isDueToday { return .blue }
        return .primary
    }

    private func iconName(for kind: String) -> String {
        switch kind {
        case "drive": return "doc.fill"
        case "youtube": return "play.rectangle.fill"
        case "form": return "list.bullet.clipboard.fill"
        default: return "link"
        }
    }
}
