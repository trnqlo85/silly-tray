<p align="center">
  <img src="assets/icon.png" width="120" alt="Silly Tray app icon" />
</p>

<h1 align="center">Silly Tray</h1>

<p align="center">
  A tiny, native macOS menu bar tray for your newest <strong>Downloads</strong> and <strong>Desktop</strong> files.
</p>

<p align="center">
  <sub>Requires macOS 13 (Ventura) or newer · Universal Binary (Apple Silicon &amp; Intel)</sub>
</p>

<p align="center">
  <img src="assets/demo.gif" width="720" alt="Silly Tray demo showing menu bar open, tab switching, Quick Look preview, and drag and drop" />
</p>

---

## What It Does

Stop opening Finder just to hunt down the PDF you downloaded or the screenshot you snapped 10 seconds ago.

**Silly Tray** sits quietly in your Mac's menu bar. Click the tray icon and your newest files, from **Downloads** or **Desktop** (including screenshots), show up right away, sorted newest-first with real thumbnail previews.

- **One-click folder switch**: Flip between **Downloads** and **Desktop** at the top of the tray.
- **Instant Quick Look (`Space`)**: Click any file and press `Space` to preview it right on top of the tray, just like Finder. Use `↑` and `↓` to flip through files without closing the preview.
- **Drag & drop anywhere**: Grab one or multiple files straight out of the tray and drop them into Slack, Mail, a browser upload box, or any Finder folder to move them.
- **Multi-select like Finder**: Click a file, scroll, and `Shift+Click` to select a whole range (or `⌘+Click` individual files, or `⌘A` for all).
- **Clean up fast**: Press `⌘Delete` (or `⇧Delete`) to send selected files straight to the Trash.
- **Your view, your pace**: Use the gear button to pick **Compact (Latest 8)**, **Recent (Latest 20)**, or **All Files (Scrollable)**, plus **Launch at Login**.
- **Pop-out floating window**: Click the **Pop Out** icon in the header (or choose **Window Style: Floating Window** in the gear menu) to detach Silly Tray into a movable floating panel. Pin it open while dragging multiple files, or click **Dock to Menu Bar** to snap it back.
- **Global shortcut & crowded menu bar ready**: Press `⌥⇧D` anywhere (customizable in the gear menu) or open **Silly Tray** from Spotlight/Raycast. If your menu bar icon is hidden behind a MacBook notch or a menu bar manager, `⌥⇧D` automatically opens the floating panel instead.
- **Optional colored icon & fresh-file dot**: Enable **Colored Menu Bar Icon** in the gear menu for a warm coastal tint, and spot new downloads or screenshots with a subtle indicator dot on the tray icon.
- **9 languages**: Automatically matches your macOS system language (`English`, `Español`, `Deutsch`, `Français`, `Português`, `Italiano`, `日本語`, `简体中文`, `한국어`), or switch live anytime from the gear menu.
- **Built-in GitHub update check**: Quietly checks for new GitHub releases once a day (and on demand via **Check for Updates…**) so you never miss a release.

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="assets/screenshot-downloads-dark.png" alt="Downloads tab in Dark Mode" /><br />
      <sub><strong>Downloads (Dark Mode)</strong></sub>
    </td>
    <td align="center">
      <img src="assets/screenshot-quicklook.png" alt="Quick Look preview floating above the tray" /><br />
      <sub><strong>Quick Look Preview (<code>Space</code>) Above the Tray</strong></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="assets/screenshot-multiselect-light.png" alt="Light Mode with multi-select and context menu" /><br />
      <sub><strong>Light Mode, Multi-Select &amp; Context Menu</strong></sub>
    </td>
    <td align="center">
      <img src="assets/screenshot-settings.png" alt="Compact, Recent, and All display settings menu" /><br />
      <sub><strong>Compact / Recent / All Display Settings</strong></sub>
    </td>
  </tr>
</table>

---

## Install

> **Requirements:** macOS 13 (Ventura) or newer · Universal Binary (Apple Silicon & Intel).

### Option 1: Homebrew (Recommended)

```bash
brew tap trnqlo85/silly-tray https://github.com/trnqlo85/silly-tray
brew install --cask --no-quarantine trnqlo85/silly-tray/silly-tray
```

*(Why `--no-quarantine`? Silly Tray is open-source and ad-hoc signed rather than notarized with a paid Apple Developer ID.)*

### Option 2: Download DMG

1. Download **`SillyTray-1.2.0.dmg`** from the [Latest Release](https://github.com/trnqlo85/silly-tray/releases/latest).
2. Open the DMG and drag **Silly Tray.app** into **Applications**.
3. Unblock on first launch using the guide below.

#### First Launch: Unblocking on macOS Sequoia+

Because Silly Tray is open-source and ad-hoc signed rather than notarized with a paid Apple Developer ID, macOS will show **"Apple could not verify 'Silly Tray' is free of malware"** the first time you open a DMG download (note: **Homebrew `--no-quarantine`** skips this dialog entirely, and on **macOS 13 Ventura to 14 Sonoma**, **Right-click → Open** still works directly).

<p align="center">
  <img src="assets/gatekeeper-not-opened.jpg" width="280" alt="macOS Gatekeeper dialog showing Silly Tray Not Opened with Done button" />
</p>

1. Click **Done** *(not Move to Trash)*.
2. Open **System Settings → Privacy & Security**, or run this one-liner in **Terminal** to jump straight to that screen:
   ```bash
   open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
   ```
3. Scroll down to **Security**, click **Open Anyway**, and confirm with Touch ID or your Mac password.

<p align="center">
  <img src="assets/gatekeeper-open-anyway.png" width="460" alt="System Settings Privacy and Security pane showing Open Anyway button for Silly Tray" />
</p>

**Or skip System Settings altogether** by clearing the macOS quarantine attribute in Terminal:

```bash
xattr -cr "/Applications/Silly Tray.app"
```

### Option 3: Build from Source

Requires macOS 13 (Ventura) or newer and Swift 6 (`swift` CLI / Xcode Command Line Tools):

```bash
git clone https://github.com/trnqlo85/silly-tray.git
cd silly-tray
./scripts/build_app.sh
open "build/Silly Tray.app"
```

Pass `--dmg` to also package `dist/SillyTray-1.2.0.dmg` and its `.sha256` checksum. By default `./scripts/build_app.sh` builds a Universal Binary (`arm64` + `x86_64`); pass `--host-only` for a faster single-architecture local build.

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌥⇧D` | Toggle Silly Tray anywhere (customizable in Settings) |
| `Space` | Toggle Quick Look preview (stays above the tray) |
| `↑` / `↓` | Move selection (works while Quick Look is open) |
| `Shift+Click` / `⌘+Click` / `⌘A` | Select multiple files |
| `↩` (or double-click) | Open selected file(s) |
| `⌘Delete` / `⇧Delete` | Move selected file(s) to Trash |
| `⌘C` | Copy selected file(s) |
| `⌘1` / `⌘2` | Switch between Downloads and Desktop |
| `Esc` | Close Quick Look (or close the tray) |

### Crowded Menu Bar Tip

If you have 20+ menu bar icons or a MacBook with a camera notch:
- Hold `⌘` and drag the Silly Tray icon rightward toward Control Center so macOS keeps it visible instead of hiding it behind the notch.
- Use `⌥⇧D` (or launch Silly Tray via Spotlight/Raycast) anytime to open the tray, even when the icon is tucked away by a menu bar manager.

---

## Permissions & Privacy

On first open, macOS will ask for permission to read your **Downloads** and **Desktop** folders. Your files never leave your Mac: there is zero telemetry, analytics, or background indexing. The only optional network request checks the public GitHub Releases API (`api.github.com`) once a day to let you know when a newer version is available, and you can toggle **Check for Updates Automatically** off anytime from the gear menu.

---

## License

MIT © 2026 [trnqlo85](https://github.com/trnqlo85)
