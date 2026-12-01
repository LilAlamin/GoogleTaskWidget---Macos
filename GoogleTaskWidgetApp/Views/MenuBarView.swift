import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject var store: TaskStore
    @Environment(\.openWindow) private var openWindow

    @State private var newTaskTitle = ""
    @State private var newTaskNotes = ""
    @State private var newTaskHasDueDate = false
    @State private var newTaskDueDate = Date()
    @State private var newTaskListId: String? = nil
    @State private var showAddOptions = false

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if !store.isReadyToDisplayTasks {
                onboardingView
            } else {
                quickAddBar
                Divider()
                filterBar
                Divider()
                taskListContent
            }

            if let err = store.errorMessage {
                Divider()
                errorBanner(err)
            }

            Divider()
            footerBar
        }
        .frame(width: 370, height: 520)
        .onAppear {
            store.reloadFromDisk()
            Task { await store.syncIfStale(minAgeSeconds: 10) }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Google Tasks")
                        .font(.headline)
                    if store.settings.demoMode {
                        Text("DEMO")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.2))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }
                if store.isReadyToDisplayTasks {
                    Text("\(store.incompleteCount) aktif • \(store.todayCount) hari ini")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                Task { await store.syncNow() }
            } label: {
                if store.isSyncing {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .help("Sinkronkan sekarang")
            .disabled(!store.isReadyToDisplayTasks || store.isSyncing)

            Button {
                openDashboardWindow()
            } label: {
                Image(systemName: "macwindow")
            }
            .buttonStyle(.borderless)
            .help("Buka Jendela Utama (Dashboard & Detail)")

            Button {
                openSettingsWindow()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Pengaturan & Akun Google")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Onboarding

    private var onboardingView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checklist.checked")
                .font(.system(size: 40))
                .foregroundStyle(.blue.gradient)

            Text("Hubungkan Google Tasks")
                .font(.title3.weight(.semibold))

            Text("Tampilkan reminder dari akun Google kamu di Menu Bar dan Desktop Widget macOS.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            VStack(spacing: 8) {
                Button {
                    openSettingsWindow()
                } label: {
                    Label("Hubungkan Akun Google", systemImage: "person.badge.key.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    store.enableDemoMode(true)
                } label: {
                    Label("Coba Mode Demo Dulu", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            .padding(.horizontal, 36)
            .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Quick Add

    private var quickAddBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                TextField("Tambah task atau reminder baru...", text: $newTaskTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        submitNewTask()
                    }

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showAddOptions.toggle()
                    }
                } label: {
                    Image(systemName: showAddOptions ? "calendar.badge.minus" : "calendar.badge.plus")
                        .foregroundStyle(newTaskHasDueDate ? .blue : .secondary)
                }
                .buttonStyle(.borderless)
                .help("Atur tanggal jatuh tempo & catatan")

                Button {
                    submitNewTask()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(newTaskTitle.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary.opacity(0.4) : Color.blue)
                }
                .buttonStyle(.borderless)
                .disabled(newTaskTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if showAddOptions {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Catatan (opsional)", text: $newTaskNotes)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)

                    HStack(spacing: 8) {
                        Toggle("Tanggal:", isOn: $newTaskHasDueDate)
                            .toggleStyle(.checkbox)
                            .font(.caption)

                        if newTaskHasDueDate {
                            DatePicker("", selection: $newTaskDueDate, displayedComponents: .date)
                                .labelsHidden()
                                .controlSize(.small)
                        }

                        Spacer()

                        if !store.googleTaskListsOnly.isEmpty {
                            Picker("", selection: Binding(
                                get: { newTaskListId ?? store.googleTaskListsOnly.first?.id ?? "" },
                                set: { newTaskListId = $0 }
                            )) {
                                ForEach(store.googleTaskListsOnly) { list in
                                    Text(list.title).tag(list.id)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .frame(maxWidth: 120)
                        }
                    }
                }
                .padding(8)
                .background(Color.primary.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        VStack(spacing: 6) {
            if store.hasClassroomDataOrAuth {
                Picker("Sumber", selection: Binding(
                    get: { store.settings.sourceFilter },
                    set: { val in
                        store.updateSettings {
                            $0.sourceFilter = val
                            $0.selectedListId = nil
                        }
                    }
                )) {
                    ForEach(SourceFilter.allCases) { src in
                        Text(src.displayName).tag(src)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Picker("Daftar", selection: Binding(
                    get: { store.settings.selectedListId ?? "__ALL__" },
                    set: { val in
                        store.updateSettings { $0.selectedListId = (val == "__ALL__") ? nil : val }
                    }
                )) {
                    Text("Semua Daftar").tag("__ALL__")
                    ForEach(filteredListsForPicker) { list in
                        Text(list.source == .googleClassroom ? "🎓 \(list.title)" : list.title).tag(list.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                Spacer()

                Toggle("Selesai", isOn: Binding(
                    get: { store.settings.showCompleted },
                    set: { val in store.updateSettings { $0.showCompleted = val } }
                ))
                .toggleStyle(.checkbox)
                .font(.caption)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(DueDateFilter.allCases) { filter in
                        let isSelected = store.settings.dueFilter == filter
                        Button {
                            store.updateSettings { $0.dueFilter = filter }
                        } label: {
                            HStack(spacing: 3) {
                                Text(filter.displayName)
                                if filter == .overdue && store.overdueCount > 0 {
                                    Text("\(store.overdueCount)")
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .background(isSelected ? Color.white.opacity(0.25) : Color.red.opacity(0.2))
                                        .foregroundStyle(isSelected ? .white : .red)
                                        .clipShape(Capsule())
                                }
                            }
                            .font(.caption)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(isSelected ? Color.blue : Color.primary.opacity(0.07))
                            .foregroundStyle(isSelected ? .white : .primary)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Task List

    private var taskListContent: some View {
        Group {
            if store.filteredTasks.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text("Tidak ada task untuk filter ini")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(store.filteredTasks) { task in
                        MenuBarTaskRow(
                            task: task,
                            showListPill: store.settings.selectedListId == nil,
                            onToggle: { Task { await store.toggleTask(task) } },
                            onOpenDetail: { openTaskDetail(task) },
                            onDelete: { Task { await store.deleteTask(task) } }
                        )
                        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    // MARK: - Error & Footer

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption2)
                .lineLimit(2)
            Spacer()
            Button {
                store.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.1))
    }

    private var footerBar: some View {
        HStack {
            if store.snapshot.lastUpdated > .distantPast {
                Text("Sinkron: \(store.snapshot.lastUpdated, style: .time)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("Belum disinkronkan")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Keluar") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - Helpers

    private func submitNewTask() {
        let title = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        let notes = newTaskNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let due: Date? = newTaskHasDueDate ? newTaskDueDate : nil
        let targetList = newTaskListId ?? store.settings.selectedListId

        newTaskTitle = ""
        newTaskNotes = ""
        newTaskHasDueDate = false
        showAddOptions = false

        Task {
            await store.addTask(title: title, notes: notes.isEmpty ? nil : notes, listId: targetList, dueDate: due)
        }
    }

    private var filteredListsForPicker: [GoogleTaskList] {
        switch store.settings.sourceFilter {
        case .all:
            return store.snapshot.taskLists
        case .googleTasks:
            return store.snapshot.taskLists.filter { $0.source == .googleTasks }
        case .googleClassroom:
            return store.snapshot.taskLists.filter { $0.source == .googleClassroom }
        }
    }

    private func openTaskDetail(_ task: GoogleTask) {
        store.selectedTaskForDetail = task
        WindowActivationManager.enterRegularMode()
        openWindow(id: "dashboard")
    }

    private func openDashboardWindow() {
        WindowActivationManager.enterRegularMode()
        openWindow(id: "dashboard")
    }

    private func openSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "settings")
    }
}

/// Isolated row view backed by NSTableView cell recycling in MenuBarView's List.
/// Local hover state prevents parent list re-evaluation during scrolling.
private struct MenuBarTaskRow: View {
    let task: GoogleTask
    let showListPill: Bool
    let onToggle: () -> Void
    let onOpenDetail: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    private var dueBadgeColor: Color {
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
                        .foregroundStyle(task.isCompleted ? .green : (task.isOverdue ? .red : .secondary))
                }
                .buttonStyle(.plain)
                .padding(.top, 1)
            }

            Button(action: onOpenDetail) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.callout)
                        .strikethrough(task.isCompleted, color: .secondary)
                        .foregroundStyle(task.isCompleted ? .secondary : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let notes = task.notes, !notes.isEmpty {
                        Text(notes)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        if let dueLabel = task.formattedDueDate {
                            Label(dueLabel, systemImage: task.hasDueTime ? "clock" : "calendar")
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(dueBadgeColor.opacity(0.14))
                                .foregroundStyle(dueBadgeColor)
                                .clipShape(Capsule())
                        }

                        if showListPill {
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isHovered {
                HStack(spacing: 6) {
                    Button(action: onOpenDetail) {
                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Lihat detail tugas")

                    if !task.isClassroom {
                        Button(action: onDelete) {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Hapus task")
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovered ? Color.primary.opacity(0.05) : Color.clear)
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
