import AppKit
import SwiftUI

enum DashboardSidebarItem: Hashable {
    case all
    case today
    case overdue
    case upcoming
    case completed
    case allClassroom
    case allTasks
    case list(String)
}

struct MainDashboardView: View {
    @EnvironmentObject var store: TaskStore
    @Environment(\.openWindow) private var openWindow

    @State private var sidebarSelection: DashboardSidebarItem? = .all
    @State private var searchText: String = ""
    @State private var showQuickAdd: Bool = false
    @State private var newTaskTitle: String = ""
    @State private var newTaskNotes: String = ""
    @State private var newTaskHasDueDate: Bool = false
    @State private var newTaskDueDate: Date = Date()
    @State private var newTaskListId: String? = nil

    private var classroomLists: [GoogleTaskList] {
        store.snapshot.taskLists.filter { $0.source == .googleClassroom }
    }

    private var googleTaskLists: [GoogleTaskList] {
        store.snapshot.taskLists.filter { $0.source == .googleTasks }
    }

    private var displayedTasks: [GoogleTask] {
        let base: [GoogleTask]
        switch sidebarSelection ?? .all {
        case .all:
            base = store.sortedAllTasks.filter { !$0.isCompleted }
        case .today:
            base = store.sortedAllTasks.filter { !$0.isCompleted && $0.isDueToday }
        case .overdue:
            base = store.sortedAllTasks.filter { $0.isOverdue }
        case .upcoming:
            base = store.sortedAllTasks.filter { !$0.isCompleted && $0.isDueUpcoming }
        case .completed:
            base = store.sortedAllTasks.filter { $0.isCompleted }
        case .allClassroom:
            base = store.sortedAllTasks.filter { $0.isClassroom && !$0.isCompleted }
        case .allTasks:
            base = store.sortedAllTasks.filter { !$0.isClassroom && !$0.isCompleted }
        case let .list(listId):
            base = store.sortedAllTasks.filter { $0.taskListId == listId && !$0.isCompleted }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return base }
        return base.filter { task in
            task.title.localizedCaseInsensitiveContains(query)
                || task.taskListTitle.localizedCaseInsensitiveContains(query)
                || (task.notes?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var sectionTitle: String {
        switch sidebarSelection ?? .all {
        case .all: return "Semua Tugas"
        case .today: return "Hari Ini"
        case .overdue: return "Terlambat"
        case .upcoming: return "Mendatang"
        case .completed: return "Selesai"
        case .allClassroom: return "Google Classroom"
        case .allTasks: return "Google Tasks"
        case let .list(listId):
            return store.snapshot.taskLists.first(where: { $0.id == listId })?.title ?? "Daftar Tugas"
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebarView
                .navigationSplitViewColumnWidth(min: 205, ideal: 230, max: 280)
        } content: {
            taskListColumn
                .navigationSplitViewColumnWidth(min: 310, ideal: 370, max: 460)
        } detail: {
            detailColumn
        }
        .frame(minWidth: 880, idealWidth: 1020, minHeight: 560, idealHeight: 660)
        .onAppear {
            store.reloadFromDisk()
            Task { await store.syncIfStale(minAgeSeconds: 10) }
            if store.selectedTaskForDetail == nil, let first = displayedTasks.first {
                store.selectedTaskForDetail = first
            }
        }
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        List(selection: $sidebarSelection) {
            Section("Ringkasan") {
                sidebarRow(
                    title: "Semua Tugas",
                    icon: "tray.full.fill",
                    color: .blue,
                    count: store.counts.incomplete
                )
                .tag(DashboardSidebarItem.all)

                sidebarRow(
                    title: "Hari Ini",
                    icon: "calendar.circle.fill",
                    color: .orange,
                    count: store.counts.today
                )
                .tag(DashboardSidebarItem.today)

                sidebarRow(
                    title: "Terlambat",
                    icon: "exclamationmark.circle.fill",
                    color: .red,
                    count: store.counts.overdue
                )
                .tag(DashboardSidebarItem.overdue)

                sidebarRow(
                    title: "Mendatang",
                    icon: "calendar.badge.clock",
                    color: .purple,
                    count: store.counts.upcoming
                )
                .tag(DashboardSidebarItem.upcoming)

                sidebarRow(
                    title: "Selesai",
                    icon: "checkmark.seal.fill",
                    color: .green,
                    count: store.counts.completed
                )
                .tag(DashboardSidebarItem.completed)
            }

            if store.hasClassroomDataOrAuth || !classroomLists.isEmpty {
                Section("Google Classroom") {
                    sidebarRow(
                        title: "Semua Classroom",
                        icon: "graduationcap.fill",
                        color: .green,
                        count: store.counts.classroomActive
                    )
                    .tag(DashboardSidebarItem.allClassroom)

                    ForEach(classroomLists) { course in
                        sidebarRow(
                            title: course.title,
                            icon: "book.closed.fill",
                            color: .teal,
                            count: store.counts.activeByListId[course.id, default: 0]
                        )
                        .tag(DashboardSidebarItem.list(course.id))
                    }
                }
            }

            Section("Google Tasks") {
                sidebarRow(
                    title: "Semua Tasks",
                    icon: "checkmark.circle.fill",
                    color: .blue,
                    count: store.counts.tasksActive
                )
                .tag(DashboardSidebarItem.allTasks)

                ForEach(googleTaskLists) { list in
                    sidebarRow(
                        title: list.title,
                        icon: "list.bullet",
                        color: .blue,
                        count: store.counts.activeByListId[list.id, default: 0]
                    )
                    .tag(DashboardSidebarItem.list(list.id))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    Button {
                        Task { await store.syncNow() }
                    } label: {
                        if store.isSyncing {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Sinkronkan", systemImage: "arrow.clockwise")
                                .font(.caption)
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(store.isSyncing)

                    Spacer()

                    Button {
                        openWindow(id: "settings")
                    } label: {
                        Label("Pengaturan", systemImage: "gearshape")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(.bar)
        }
    }

    private func sidebarRow(title: String, icon: String, color: Color, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 18)
            Text(title)
                .lineLimit(1)
            Spacer()
            if count > 0 {
                Text("\(count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: - Task List Column

    private var taskListColumn: some View {
        VStack(spacing: 0) {
            // Header + Actions
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sectionTitle)
                        .font(.title3.weight(.bold))
                        .lineLimit(1)
                    Text("\(displayedTasks.count) tugas ditampilkan")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showQuickAdd.toggle()
                    }
                } label: {
                    Label("Task Baru", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Cari tugas, deskripsi, atau mata kuliah...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            // Inline Quick Add
            if showQuickAdd {
                quickAddPanel
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }

            Divider()

            if !store.isReadyToDisplayTasks {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 36))
                        .foregroundStyle(.blue)
                    Text("Belum terhubung ke akun Google")
                        .font(.headline)
                    Button("Buka Pengaturan") {
                        openWindow(id: "settings")
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if displayedTasks.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(.green.opacity(0.75))
                    Text("Tidak ada tugas di bagian ini")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(displayedTasks) { task in
                        let isSelected = store.selectedTaskForDetail?.id == task.id
                            && store.selectedTaskForDetail?.taskListId == task.taskListId
                        DashboardTaskRow(
                            task: task,
                            isSelected: isSelected,
                            onSelect: { store.selectedTaskForDetail = task },
                            onToggle: { Task { await store.toggleTask(task) } }
                        )
                        .listRowInsets(EdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 10))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var quickAddPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Judul task baru...", text: $newTaskTitle)
                .textFieldStyle(.roundedBorder)
                .onSubmit { submitQuickTask() }

            TextField("Catatan (opsional)", text: $newTaskNotes)
                .textFieldStyle(.roundedBorder)
                .font(.caption)

            HStack(spacing: 8) {
                Toggle("Deadline", isOn: $newTaskHasDueDate)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                if newTaskHasDueDate {
                    DatePicker("", selection: $newTaskDueDate, displayedComponents: .date)
                        .labelsHidden()
                        .controlSize(.small)
                }

                Spacer()

                if !googleTaskLists.isEmpty {
                    Picker("", selection: Binding(
                        get: { newTaskListId ?? googleTaskLists.first?.id ?? "" },
                        set: { newTaskListId = $0 }
                    )) {
                        ForEach(googleTaskLists) { list in
                            Text(list.title).tag(list.id)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 120)
                }

                Button("Simpan") {
                    submitQuickTask()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(newTaskTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(10)
        .background(Color.blue.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Detail Column

    private var detailColumn: some View {
        Group {
            if let selected = store.selectedTaskForDetail,
               let liveTask = store.snapshot.tasks.first(where: { $0.id == selected.id && $0.taskListId == selected.taskListId }) ?? Optional(selected) {
                TaskDetailView(embedded: true)
                    .id("\(liveTask.taskListId)-\(liveTask.id)")
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text("Pilih tugas di sebelah kiri")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text("Instruksi lengkap, deadline, lampiran, dan link Google Classroom akan tampil di sini.")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func dueColor(for task: GoogleTask) -> Color {
        if task.isCompleted { return .secondary }
        if task.isOverdue { return .red }
        if task.isDueToday { return .blue }
        return .secondary
    }

    private func submitQuickTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let notes = newTaskNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let due = newTaskHasDueDate ? newTaskDueDate : nil
        let targetList = newTaskListId ?? googleTaskLists.first?.id

        newTaskTitle = ""
        newTaskNotes = ""
        newTaskHasDueDate = false
        showQuickAdd = false

        Task {
            await store.addTask(title: trimmed, notes: notes.isEmpty ? nil : notes, listId: targetList, dueDate: due)
        }
    }
}

private struct DashboardTaskRow: View {
    let task: GoogleTask
    let isSelected: Bool
    let onSelect: () -> Void
    let onToggle: () -> Void

    private var dueColor: Color {
        if task.isCompleted { return .secondary }
        if task.isOverdue { return .red }
        if task.isDueToday { return .blue }
        return .secondary
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if task.isClassroom {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "graduationcap.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(task.isCompleted ? .green : (task.isOverdue ? .red : .green))
                    .padding(.top, 2)
            } else {
                Button(action: onToggle) {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(task.isCompleted ? .green : (task.isOverdue ? .red : .blue))
                }
                .buttonStyle(.plain)
                .padding(.top, 1)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.callout.weight(.medium))
                    .strikethrough(task.isCompleted, color: .secondary)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    .lineLimit(2)

                if let notes = task.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    if let dueLabel = task.formattedDueDate {
                        Label(dueLabel, systemImage: task.hasDueTime ? "clock" : "calendar")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(dueColor.opacity(0.14))
                            .foregroundStyle(dueColor)
                            .clipShape(Capsule())
                    }

                    Text(task.taskListTitle)
                        .font(.system(size: 10))
                        .foregroundStyle(task.isClassroom ? .green : .secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((task.isClassroom ? Color.green : Color.primary).opacity(0.08))
                        .clipShape(Capsule())
                }
            }

            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }
}
