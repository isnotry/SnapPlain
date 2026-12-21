# SnapPlain · Screenshot & Plain Text Utility

[简体中文](README.md) | **English**

![macOS 14+](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey)
![Swift](https://img.shields.io/badge/Swift-6-orange)
![No dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)
![No network](https://img.shields.io/badge/network-none-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

> Press `⌥⇧S` to drag-select a screenshot region, optionally sketch on it with the brush, then copy or save. Press `⌥⇧O` to OCR text from any screen region. Press `⌥⇧V` to strip rich-text formatting from the clipboard and paste it directly. A tiny menu-bar utility, just over 2 MB.

![SnapPlain icon](https://cdn.jsdelivr.net/gh/isnotry/SnapPlain@main/docs/icon.png)

---

## What it is

SnapPlain is a lightweight macOS menu-bar utility that does three everyday things:

1. **Region screenshot + brush** — hit the global hotkey, the screen freezes, drag a rectangle, then annotate it with a freehand brush (colors, stroke widths, undo, clear) or pick any on-screen color with the eyedropper (copies `#RRGGBB`). Press `Enter` or click Done to copy the (annotated) pixels to your clipboard (optionally saved to disk too).
2. **Text OCR** — hit `⌥⇧O`, drag a region over any on-screen text (images, videos, scans, screenshots), and local Vision OCR extracts Chinese + English text into your clipboard.
3. **Paste as plain text** — text copied from web pages, Word, or chat apps gets stripped of styling, zero-width characters, and messy blank lines, then pasted straight into the frontmost app — no extra `⌘V` needed.

Built with pure native Swift (ScreenCaptureKit + Vision + AppKit + Carbon hot keys). **Zero third-party dependencies**, no Electron, no WebView, no network, no account, no telemetry.

## Features

- **Global hotkeys** — `⌥⇧S` to capture, `⌥⇧O` to OCR text, `⌥⇧V` to paste as plain text, from any app; all three are customizable
- **Settings window** — customize hotkeys, switch UI language (Follow System / 简体中文 / English), change the screenshot folder
- **Multi-display & Retina** — one overlay per screen, pixel-accurate cropping, live pixel size label
- **Drag to capture + brush annotation (WeChat-style icon panel)** — after releasing the selection, draw directly inside it with the mouse; a rounded icon panel floats below the selection (white in light mode, dark automatically in Dark Mode, with an accent blue matching the app icon) with brush, eyedropper, 6 colors, 3 stroke widths, Undo, Clear, Cancel and a blue Done button — everything is clickable, no shortcuts to memorize. Optional keys: `Enter` / `⌘C` to finish, `⌘Z` / `Delete` to undo, `Esc` to cancel. Strokes are flattened into the image and copied as PNG + TIFF
- **Color picker (eyedropper)** — click the dropper button right of the brush to enter picking mode: moving the cursor shows a circular pixel loupe, current color swatch, and hex value (e.g. `#FFFFFF`); click to copy the uppercase `#RRGGBB` value to the clipboard and return to the brush. Picks from the whole frozen screen, not just the selection, unaffected by the dim overlay
- **Simple OCR** — `⌥⇧O` region OCR with on-device Vision (Chinese + English), lines ordered top-to-bottom, cleaned and copied to clipboard
- **One-key plain paste** — cleans the clipboard then simulates `⌘V` into the focused app (needs Accessibility permission)
- **Text sanitizing** — unify line endings, strip zero-width chars, normalize non-breaking spaces, trim lines, collapse repeated blank lines
- **Optional auto-save** — toggle in the menu; saves to `~/Pictures/SnapPlain/Snap-YYYY-MM-DD-HHmmss.png`
- **Launch at login** — via `SMAppService`
- **Lightweight** — ~2.3 MB app, tens of MB idle memory, event-driven (no polling)

## Hotkeys

| Keys | Action |
|---|---|
| `⌥⇧S` (global) | Drag-select a region → annotate with brush, or pick a color with the eyedropper → `Enter` / Done copies to clipboard |
| `⌘Z` / `Delete` | Undo the last brush stroke while annotating |
| `Esc` | Cancel the current capture or annotation |
| `⌥⇧O` (global) | OCR a selected region → recognized text copied to clipboard (paste with `⌘V`) |
| `⌥⇧V` (global) | Strip rich-text formatting from clipboard text and paste it directly (copy with `⌘C` first) |

## Text sanitizing rules

`⌥⇧V` does the following, leaves only plain text on the clipboard, then simulates `⌘V`:

- Unify `\r\n` / `\r` into `\n`
- Strip zero-width characters `U+200B / 200C / 200D / FEFF / 2060`
- Normalize non-breaking spaces (`U+00A0` etc.) to regular spaces
- Trim leading and trailing whitespace on each line
- Collapse repeated blank lines into one, drop leading/trailing blank lines

## Settings

Menu bar icon → "Settings…" (or reopen SnapPlain while it's running):

- **Hotkeys**: click a key box and press a new combo (must include `⌃`, `⌥`, or `⌘`; `Esc` cancels). Each row has a Reset button; duplicates or combos taken by other apps are rejected with an alert.
- **Screenshots**: toggle auto-save, choose a save folder with "Change…", reveal it with "Open", or reset to `~/Pictures/SnapPlain`.
- **General**: UI language (Follow System / 简体中文 / English) and Launch at Login.

## Installation

Download `SnapPlain-x.y.z.zip` from [Releases](https://github.com/isnotry/SnapPlain/releases), unzip and drag `SnapPlain.app` into Applications.

The app is not signed with an Apple Developer ID — on first launch, right-click the app → Open (or allow it in System Settings → Privacy & Security).

On the first capture macOS asks for **Screen Recording** permission: enable SnapPlain under System Settings → Privacy & Security → Screen Recording. If capturing still fails after granting, quit and reopen the app.

### Build from source

Requires macOS 14+ and Xcode Command Line Tools (Swift 6):

```bash
swift build                       # compile
swift run SnapPlainCoreTests      # run text sanitizer and brush renderer self-checks
./scripts/build-app.sh            # build dist/SnapPlain.app and zip
open dist/SnapPlain.app           # launch (viewfinder icon appears in menu bar)
```

## Permissions & Privacy

| Permission | Why | Without it |
|---|---|---|
| Screen Recording | Screenshots and OCR region selection | Capture unavailable; an alert guides you to Settings |
| Accessibility | Simulating `⌘V` after cleaning for `⌥⇧V` | Auto-paste disabled; an alert guides you to Settings |
| Launch at login (optional) | Start on login | Everything else still works |

No network, no uploads, no data collection. Preferences live in local `UserDefaults`; screenshots go only to the folder you choose.

> ⚠️ When building locally, each ad-hoc re-sign changes the code fingerprint and macOS may revoke the previously granted Screen Recording permission — just re-check it in System Settings.

## Project structure

```
Sources/
├── SnapPlainCore/TextSanitizer.swift   Pure text-cleaning functions (unit-testable)
├── SnapPlainCore/AnnotationRenderer.swift Brush smoothing and image flattening (unit-testable)
└── SnapPlain/
    ├── main.swift / AppDelegate.swift  Menu-bar app entry + hotkey registration
    ├── StatusBarController.swift       Status-bar menu
    ├── Capture/ScreenCapturer.swift    ScreenCaptureKit capture of all displays
    ├── Capture/SelectionOverlay.swift  Multi-display overlay + drag selection + brush state
    ├── Capture/BrushToolbar.swift      WeChat-style icon panel (layout + drawing, dark mode / icon-blue theme)
    ├── Capture/Annotation.swift        Brush palette and stroke-width presets
    ├── Capture/CaptureController.swift Crop / flatten strokes / clipboard / save / toast
    ├── PlainText/ClipboardCleaner.swift Rich clipboard → plain text
    ├── Settings/                       Settings window + hotkey recorder
    ├── OCR/TextRecognizer.swift        On-device Vision OCR
    ├── Support/                        Carbon hotkeys, permissions, preferences, launch at login, toast
    └── ...
Resources/Info.plist · AppIcon.icns
scripts/build-app.sh
Tests/SnapPlainCoreTests/               CLI self-checks (CLT has no XCTest)
```

## License

[MIT](LICENSE) © 2026 isnotry