import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: TaskStore
    @State private var showFileImporter = false

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                var comps = DateComponents()
                comps.hour = store.settings.reminderHour
                comps.minute = store.settings.reminderMinute
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                store.updateSettings {
                    $0.reminderHour = comps.hour ?? 9
                    $0.reminderMinute = comps.minute ?? 0
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                accountSection
                classroomSection
                notificationSection
                syncAndDemoSection
                widgetTipSection
            }
            .padding(20)
        }
        .frame(width: 500, height: 640)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                store.importCredentialsJSON(from: url)
            }
        }
    }

    // MARK: - Google Account Section

    private var accountSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: store.isAuthenticated ? "checkmark.shield.fill" : "person.crop.circle.badge.questionmark")
                        .font(.title2)
                        .foregroundStyle(store.isAuthenticated ? .green : .blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isAuthenticated ? "Terhubung ke Google Tasks" : "Belum Terhubung ke Google")
                            .font(.headline)
                        Text("Gunakan OAuth Client ID tipe Desktop App dari Google Cloud Console.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("OAuth Client ID")
                            .font(.caption.weight(.medium))
                        Spacer()
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Impor credentials.json", systemImage: "doc.badge.plus")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    TextField("1234567890-xxxx.apps.googleusercontent.com", text: $store.credentials.clientID)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: store.credentials.clientID) { _, _ in
                            store.saveCredentials()
                        }

                    Text("OAuth Client Secret")
                        .font(.caption.weight(.medium))
                        .padding(.top, 4)

                    SecureField("GOCSPX-xxxxxxxxxxxx", text: $store.credentials.clientSecret)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: store.credentials.clientSecret) { _, _ in
                            store.saveCredentials()
                        }
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await store.signInWithGoogle() }
                    } label: {
                        if store.isSigningIn {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Menunggu Login di Browser...")
                            }
                        } else {
                            Label(store.isAuthenticated ? "Login Ulang Google" : "Login dengan Google", systemImage: "globe")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isSigningIn || store.credentials.clientID.trimmingCharacters(in: .whitespaces).isEmpty)

                    if store.isAuthenticated {
                        Button("Putuskan Akun", role: .destructive) {
                            store.signOut()
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if let status = store.statusMessage {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                if let err = store.errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(6)
        } label: {
            Label("Akun Google", systemImage: "person.badge.key")
                .font(.subheadline.weight(.semibold))
        }
    }

    // MARK: - Google Classroom Section (Campus Account)

    private var classroomSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: store.isClassroomAuthenticated ? "graduationcap.circle.fill" : "graduationcap")
                        .font(.title2)
                        .foregroundStyle(store.isClassroomAuthenticated ? .green : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isClassroomAuthenticated ? "Terhubung ke Google Classroom" : "Google Classroom Belum Terhubung")
                            .font(.headline)
                        Text("Login terpisah khusus akun Gmail kampus untuk deteksi otomatis tugas & deadline Classroom.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await store.signInWithClassroom() }
                    } label: {
                        if store.isSigningInClassroom {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Menunggu Login Akun Kampus...")
                            }
                        } else {
                            Label(
                                store.isClassroomAuthenticated ? "Login Ulang Akun Kampus" : "Login Akun Kampus (Classroom)",
                                systemImage: "graduationcap.fill"
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(store.isSigningInClassroom || store.credentials.clientID.trimmingCharacters(in: .whitespaces).isEmpty)

                    if store.isClassroomAuthenticated {
                        Button("Putuskan Classroom", role: .destructive) {
                            store.signOutClassroom()
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Text("Pastikan Google Classroom API sudah di-Enable di Google Cloud Console dan email kampusmu sudah masuk daftar Test users.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(6)
        } label: {
            Label("Google Classroom (Akun Kampus)", systemImage: "graduationcap.fill")
                .font(.subheadline.weight(.semibold))
        }
    }

    // MARK: - Notifications Section

    private var notificationSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Aktifkan notifikasi macOS untuk task jatuh tempo", isOn: Binding(
                    get: { store.settings.notificationsEnabled },
                    set: { enabled in
                        store.updateSettings { $0.notificationsEnabled = enabled }
                        if enabled {
                            Task { _ = await NotificationManager.shared.requestAuthorization() }
                        }
                    }
                ))

                if store.settings.notificationsEnabled {
                    HStack {
                        Text("Jam pengingat harian:")
                            .font(.callout)
                        DatePicker("", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .frame(width: 90)
                        Spacer()
                        Button("Tes Notifikasi") {
                            Task { await NotificationManager.shared.sendTestNotification() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Text("Notifikasi dikirim pada tanggal jatuh tempo task dengan tombol cepat \"Tandai Selesai\".")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(6)
        } label: {
            Label("Notifikasi Pengingat", systemImage: "bell.badge")
                .font(.subheadline.weight(.semibold))
        }
    }

    // MARK: - Sync & Demo Section

    private var syncAndDemoSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Interval sinkronisasi otomatis:")
                    Spacer()
                    Picker("", selection: Binding(
                        get: { store.settings.syncIntervalMinutes },
                        set: { val in store.updateSettings { $0.syncIntervalMinutes = val } }
                    )) {
                        Text("Setiap 1 menit").tag(1)
                        Text("Setiap 2 menit").tag(2)
                        Text("Setiap 5 menit").tag(5)
                        Text("Setiap 15 menit").tag(15)
                        Text("Setiap 30 menit").tag(30)
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }

                Divider()

                Toggle("Mode Demo (pakai contoh task lokal)", isOn: Binding(
                    get: { store.settings.demoMode },
                    set: { store.enableDemoMode($0) }
                ))
                Text("Cocok untuk mencoba tampilan Desktop Widget dan checklist sebelum setup Google Cloud.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(6)
        } label: {
            Label("Sinkronisasi & Demo", systemImage: "arrow.triangle.2.circlepath")
                .font(.subheadline.weight(.semibold))
        }
    }

    // MARK: - Widget Tip

    private var widgetTipSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 4) {
                Text("Cara memasang widget di Desktop Mac:")
                    .font(.callout.weight(.medium))
                Text("1. Klik kanan di Desktop Mac → pilih **Edit Widgets...**")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("2. Cari **Google Tasks** dan pilih ukuran Small, Medium, atau Large.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("3. Klik kanan pada widget → **Edit \"Google Tasks\"** untuk filter Task List & tanggal jatuh tempo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(6)
        } label: {
            Label("Tips Widget macOS", systemImage: "macwindow.on.rectangle")
                .font(.subheadline.weight(.semibold))
        }
    }
}
