# Google Tasks Widget untuk macOS

Aplikasi **Menu Bar + Native macOS Widget** (Desktop & Notification Center) yang menampilkan dan menyinkronkan reminder/task dari **Google Tasks** kamu.

## Fitur Utama

- **Interactive Desktop & Notification Center Widget** (ukuran *Small*, *Medium*, dan *Large*)
  - Centang task selesai langsung dari Desktop Widget
  - Tombol sinkronisasi manual langsung di widget
  - Klik kanan widget → **Edit "Google Tasks"** untuk memilih **Task List**, **Filter Tanggal** (*Semua*, *Hari Ini*, *Terlambat*, *Mendatang*, *Tanpa Tanggal*), dan opsi menampilkan task yang sudah selesai
- **Menu Bar App**
  - Tambah task/reminder baru lengkap dengan catatan, tanggal jatuh tempo, dan pilihan Task List
  - Filter berdasarkan Task List & status tanggal jatuh tempo
  - Hapus task & sinkronisasi otomatis berkala (default setiap 15 menit)
- **Notifikasi macOS**
  - Pengingat otomatis di hari jatuh tempo task pada jam yang bisa kamu atur, lengkap dengan tombol cepat **"Tandai Selesai"** langsung dari banner notifikasi
- **Mode Demo**
  - Bisa langsung dicoba sebelum menghubungkan akun Google

---

## Cara Setup Akun Google (Google Cloud Console — Gratis)

Karena Google menyimpan *Google Reminders* di dalam **Google Tasks**, kamu cukup mengaktifkan **Google Tasks API** dan membuat **OAuth 2.0 Client ID** tipe *Desktop app*:

1. Buka [Google Cloud Console](https://console.cloud.google.com/) dan login dengan akun Google kamu.
2. Buat project baru (misalnya: `Google Task Widget`) lalu pilih project tersebut.
3. Buka menu **APIs & Services → Library**, cari **Google Tasks API**, lalu klik **Enable**.
4. Buka **APIs & Services → OAuth consent screen** (atau **Google Auth Platform**):
   - Pilih **External** (untuk akun Gmail pribadi) → **Create**.
   - Isi **App name** (`Google Task Widget`), **User support email**, dan **Developer contact email**.
   - Di bagian **Audience / Test users**, klik **Add Users** dan masukkan alamat email Google kamu sendiri (ini penting agar akunmu diizinkan login saat status app masih *Testing*).
   - Di bagian **Data Access / Scopes**, tambahkan scope `https://www.googleapis.com/auth/tasks`.
5. Buka **APIs & Services → Credentials** (atau **Clients**):
   - Klik **+ Create Credentials → OAuth client ID**.
   - Pilih Application type: **Desktop app**.
   - Beri nama (misalnya `Mac Widget`) lalu klik **Create**.
   - Klik **Download JSON** (`credentials.json`) — atau salin **Client ID** dan **Client Secret**.

---

## Cara Instal & Menjalankan di Mac

### Opsi 1: Instal dari `.dmg` (GitHub Releases)
1. Unduh `GoogleTaskWidget-1.0.dmg` dari halaman **Releases**, buka, lalu seret **GoogleTaskWidget.app** ke folder **Applications**.
2. Karena aplikasi ini belum melalui *Apple Notarization* berbayar, jika macOS menampilkan peringatan keamanan saat pertama kali dibuka, jalankan perintah ini sekali di Terminal:
   ```bash
   xattr -cr /Applications/GoogleTaskWidget.app
   ```
3. Buka **GoogleTaskWidget** dari Spotlight (`⌘Space`) atau folder **Applications**.

### Opsi 2: Build sendiri dari Source (Xcode)
```bash
open GoogleTaskWidget.xcodeproj
```
Pilih Team kamu di tab **Signing & Capabilities** (untuk kedua target: `GoogleTaskWidget` dan `GoogleTaskWidgetExtension`), lalu tekan **⌘R**. Atau jalankan `./Scripts/build_dmg.sh` untuk membuat file `.dmg`.

### 2. Hubungkan Akun Google
1. Klik ikon **✓** di **Menu Bar** kanan atas layar Mac kamu.
2. Klik **Hubungkan Akun Google** (atau ikon roda gigi ⚙️).
3. Klik **Impor credentials.json** (atau tempel Client ID & Client Secret).
4. Klik **Login dengan Google** → setujui izin di browser → selesai!

*(Ingin tes dulu? Klik **Coba Mode Demo Dulu** di Menu Bar.)*

### 3. Pasang Widget di Desktop Mac
1. Klik kanan area kosong di **Desktop Mac** → pilih **Edit Widgets...** (atau buka **Notification Center** di kanan atas → klik **Edit Widgets**).
2. Cari **Google Tasks**.
3. Pilih ukuran **Small**, **Medium**, atau **Large**, lalu klik **+** atau seret ke Desktop.
4. Klik kanan pada widget → **Edit "Google Tasks"** untuk memilih daftar task & filter tanggal yang diinginkan.

> **Tips:** Agar widget selalu terdeteksi oleh macOS setelah restart, salin `GoogleTaskWidget.app` ke folder `/Applications` lalu jalankan sekali.
