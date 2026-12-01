<p align="center">
  <img src="assets/icon.png" width="110" alt="GoogleTaskWidget Icon" />
</p>

<h1 align="center">GoogleTaskWidget</h1>

<p align="center">
  <strong>Native macOS Desktop Widget, Menu Bar App &amp; 3-Column Dashboard for Google Tasks, Reminders, and Google Classroom — built in pure SwiftUI &amp; WidgetKit.</strong>
</p>

<p align="center">
  <a href="https://github.com/LilAlamin/GoogleTaskWidget---Macos/stargazers"><img src="https://img.shields.io/github/stars/LilAlamin/GoogleTaskWidget---Macos?style=flat&logo=github&label=Stars&color=3b82f6" alt="Stars" /></a>
  <a href="https://github.com/LilAlamin/GoogleTaskWidget---Macos/network/members"><img src="https://img.shields.io/github/forks/LilAlamin/GoogleTaskWidget---Macos?style=flat&logo=github&label=Forks&color=3b82f6" alt="Forks" /></a>
  <a href="https://github.com/LilAlamin/GoogleTaskWidget---Macos/releases"><img src="https://img.shields.io/github/downloads/LilAlamin/GoogleTaskWidget---Macos/total?style=flat&label=Downloads&color=22c55e" alt="Downloads" /></a>
  <a href="https://github.com/LilAlamin/GoogleTaskWidget---Macos/releases/latest"><img src="https://img.shields.io/github/v/release/LilAlamin/GoogleTaskWidget---Macos?style=flat&label=Release&color=3b82f6" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-3b82f6?style=flat&logo=apple&logoColor=white" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-native-F05138?style=flat&logo=swift&logoColor=white" alt="Swift native" />
</p>

<p align="center">
  <a href="https://github.com/LilAlamin/GoogleTaskWidget---Macos/releases/latest">
    <img src="https://img.shields.io/badge/DOWNLOAD-GOOGLETASKWIDGET%20FOR%20MACOS-1a73e8?style=for-the-badge" alt="Download GoogleTaskWidget for macOS" />
  </a>
  <a href="#google-cloud-oauth-setup">
    <img src="https://img.shields.io/badge/SETUP-GOOGLE%20OAUTH%20GUIDE-6366f1?style=for-the-badge" alt="Google OAuth Setup Guide" />
  </a>
  <a href="https://github.com/LilAlamin/GoogleTaskWidget---Macos/issues">
    <img src="https://img.shields.io/badge/ISSUES-REPORT%20BUG-f59e0b?style=for-the-badge" alt="Report Bug" />
  </a>
</p>

---

**GoogleTaskWidget** brings your **Google Tasks / Reminders** and **Google Classroom assignments** (including separate campus/school Gmail accounts!) straight onto your macOS Desktop, Notification Center, Menu Bar, and a native 3-column Dashboard window.

Everything is **100% native SwiftUI, WidgetKit & AppIntents** — no Electron, no WebViews, and zero third-party dependencies. Lightweight (~9 MB Universal Binary for Apple Silicon & Intel Macs) with full **Stage Manager** support.

---

## Features

| Feature | Details |
|---|---|
| **Google Classroom (Campus Account)** | Separate OAuth login for your school/campus Gmail — automatically detects active courses, new assignments, exact deadline date & time (e.g. `Hari ini, 23.59`), full instructions, attachments, and submission status (*Ditugaskan* vs *Diserahkan*) |
| **Interactive Desktop Widgets** | Native **Small**, **Medium**, and **Large** widgets for macOS Desktop & Notification Center — check off Google Tasks directly, click any assignment to jump straight to its full instructions, or click anywhere on the widget to open the Dashboard |
| **3-Column Native Dashboard GUI** | Stage Manager–compatible macOS window with sidebar (Smart Views, Classroom Courses, Task Lists), instant search, inline quick-add, and a full detail pane with selectable instructions, clickable attachments, and **"Buka di Google Classroom"** button |
| **Per-Widget Filters** | Right-click any widget → **Edit "Google Tasks"** to filter by specific **Task List / Classroom Course**, **Due Date** (*Semua, Hari Ini, Terlambat, Mendatang, Tanpa Tanggal*), and completed visibility |
| **Menu Bar Companion App** | Quick access from the Menu Bar with source tabs (`Semua / Tasks / Classroom`), fast scrolling, quick-add tasks, and one-click sync |
| **Smart macOS Notifications** | Daily reminders on task due dates (with quick **"Tandai Selesai"** action) plus automatic **2-hour-before-deadline alerts** for timed Google Classroom assignments |
| **Built-in Demo Mode** | Preview Tasks, Classroom assignments, Dashboard GUI, and Desktop Widgets immediately before setting up Google Cloud |

---

## Installation

### Option 1: Install from `.dmg` (Recommended)

1. Download **`GoogleTaskWidget-1.3.dmg`** from the [Latest Release](https://github.com/LilAlamin/GoogleTaskWidget---Macos/releases/latest).
2. Open the `.dmg` and drag **GoogleTaskWidget.app** into **Applications**.
3. Because this open-source build is not notarized with a paid Apple Developer account, run this command once in Terminal if macOS Gatekeeper blocks the first launch:
   ```bash
   xattr -cr /Applications/GoogleTaskWidget.app
   ```
4. Launch **GoogleTaskWidget** from Spotlight (`⌘Space`) or **Applications** — a checkmark icon will appear in your Menu Bar.

### Option 2: Build from Source (Xcode)

Requirements: **macOS 14.0+** and **Xcode 15+**.

```bash
git clone https://github.com/LilAlamin/GoogleTaskWidget---Macos.git
cd GoogleTaskWidget---Macos
open GoogleTaskWidget.xcodeproj
```

Select your Apple Development Team under **Signing & Capabilities** for both targets (`GoogleTaskWidget` and `GoogleTaskWidgetExtension`), then press **`⌘R`** to build and run.

To package a Universal Release `.dmg`:
```bash
./Scripts/build_dmg.sh
```

---

## Google Cloud OAuth Setup

You only need a single free **Google Cloud Desktop OAuth Client ID** (no credit card required, one-time ~2 minute setup) for both **Google Tasks** and **Google Classroom**:

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create (or select) a project.
2. Go to **APIs & Services → Library** and click **Enable** for:
   - **Google Tasks API**
   - **Google Classroom API** *(optional — enable if you want campus Classroom sync)*
3. Go to **Google Auth Platform** (or **OAuth consent screen**):
   - Choose **External**, fill in an app name and your email.
   - Under **Audience → Test users**, click **+ Add users** and add **your personal Gmail** (and **your campus Gmail** if using Classroom).
4. Go to **Clients** (or **APIs & Services → Credentials**):
   - Click **+ Create client → OAuth client ID**.
   - Application type: **Desktop app** → click **Create**.
   - Click **Download JSON** (`credentials.json`).
5. Open **GoogleTaskWidget** in your Menu Bar → **Pengaturan (⚙️)** → **Impor credentials.json**:
   - Click **Login dengan Google** for your personal Google Tasks account.
   - Click **Login Akun Kampus (Classroom)** for your campus Google Classroom account.

> **Privacy:** Your `credentials.json`, OAuth tokens, and cached tasks stay 100% local on your Mac inside macOS's sandboxed App Group container (`~/Library/Group Containers/<TeamID>.com.ronald.googletaskwidget/GoogleTaskWidgetData/`).

---

## Adding the Desktop Widget

1. Right-click anywhere on your macOS **Desktop** → choose **Edit Widgets...** (or open **Notification Center** → **Edit Widgets**).
2. Search for **Google Tasks**.
3. Pick **Small**, **Medium**, or **Large** and drag it onto your Desktop.
4. Right-click the widget → **Edit "Google Tasks"** to filter by Task List, Classroom Course, or due date.
