# Panelumi

**English** · [繁體中文](README.zh-TW.md)

[![CI](https://github.com/jwcrystal/panelumi/actions/workflows/ci.yml/badge.svg)](https://github.com/jwcrystal/panelumi/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/jwcrystal/panelumi)](https://github.com/jwcrystal/panelumi/releases)
[![Platform](https://img.shields.io/badge/macOS-14%2B-blue)](#install)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)

Eighteen Mac settings you would otherwise dig through System Settings or Terminal for — hidden files, Keep Awake, Night Shift, Dark Mode, a keyboard lock for wiping the keys, ejecting disks — each one click away in the menu bar. Plus a screenshot tool that lets you annotate right where you captured, without opening a second window, and on-device text and QR-code recognition.

Native Swift on AppKit and SwiftUI, no third-party dependencies, free and Apache-2.0-licensed.

<p align="center"><img src="docs/images/menu.png" width="360" alt="The Panelumi menu: switch rows with their live state, then Permissions, Settings and Quit"></p>

## Why Panelumi

- **One click instead of a Terminal command.** Showing hidden files or hiding desktop icons normally means `defaults write …` followed by `killall Finder`. Here it is a menu row, and the row shows the current state.
- **One menu instead of several apps.** Keep Awake, screen cleaning, quick audio recording and an annotating screenshot tool live in the same menu, so there is less to install and fewer icons in the menu bar.
- **Permissions asked once, in one window.** No dialogs popping up mid-task; a switch that is missing a permission says what is off instead of prompting.
- **Your menu, your order.** Hide the switches you never use and drag the rest into place.
- **Screenshots without switching apps.** Drag a region, mark it up where it is, then `Enter` to copy or `Space` to save.

**Status: pre-1.0 (0.15.5).** Usable day to day, in English and Traditional Chinese. The settings file format may still change before 1.0.

## Install

### From a release

Needs macOS 14 or later. Download the zip from [Releases](https://github.com/jwcrystal/panelumi/releases) and move `Panelumi.app` to `/Applications`. Releases are built by CI and signed with a stable self-signed certificate rather than a paid Apple Developer ID. They are not notarized, so macOS blocks the first launch once:

1. Double-click it and click **Done** on the warning.
2. Open System Settings › Privacy & Security, scroll to Security, click **Open Anyway**, then authenticate.
3. Launch it again. From then on it opens normally.

`xattr -dr com.apple.quarantine /Applications/Panelumi.app` does the same from a terminal. Right-click → Open stopped working in macOS 15. Every release from 0.9.1 on is signed with the same certificate, so updating keeps the Accessibility, Automation and Screen Recording grants. Coming from 0.9.0 or earlier, or switching between a release and a local build, asks for them once more.

To see whether a newer release is out, choose **Check for Updates…** in the menu. It compares the running version with the latest GitHub release and offers the download page. The same menu shows the running version just below that item.

Rather than checking by hand, you can turn on **Check for updates automatically** in Settings › General. Panelumi then asks GitHub for the latest release at most once a day — when the app launches and when the menu opens — silently: a newer version shows up as a menu item, and nothing else changes. The check sends your IP address and a user agent string to GitHub's API; there is no analytics.

### Build from source

Needs macOS 14 or later and the Xcode command line tools (`swift --version` should report 5.9 or later).

```bash
git clone https://github.com/jwcrystal/panelumi.git && cd panelumi
swift test                      # 159 tests, no UI needed
./scripts/build-app.sh          # builds build/Panelumi.app
open build/Panelumi.app
```

`./scripts/setup-signing.sh` is optional but worth running once per machine: it creates a locally trusted, self-signed `Panelumi Local Signing` certificate, which `build-app.sh` then signs with. Without it, every rebuild changes the ad-hoc CDHash and macOS treats the app as new, so Accessibility and Automation grants are asked for again.

Launch at login needs the app in `/Applications`; until then the toggle in Settings › General reports the system error.

## Switches

| Switch | What it does | Needs |
|---|---|---|
| Show Hidden Files | Shows dotfiles and hidden folders in Finder (Finder restarts) | |
| Hide Desktop Icons | Clears the desktop for a screen share or a screenshot (Finder restarts) | |
| Dock Autohide | Hides the Dock until the pointer reaches the screen edge (the Dock restarts) | |
| Screen Clean | Blacks out every screen and locks the keyboard so both can be wiped | Accessibility |
| Keep Awake | Keeps the Mac from sleeping, indefinitely or for a set time; Keep Display On also stops the screen from turning off | |
| Dark Mode | Switches the system appearance | Automation |
| Mute Sound | Mutes the current output device without touching its volume | |
| Mute Microphone | Mutes the current input device; the menu says "Not available" when the device has no mute | |
| Lock Keyboard | Ignores key presses while you clean; unlocks itself after 5 minutes | Accessibility |
| Lock Screen | Locks the screen immediately | |
| Night Shift | Turns Night Shift on or off | |
| Stage Manager | Turns Stage Manager on or off | |
| Stage Manager Autohide | Hides the Stage Manager strip | |
| Empty Trash | Empties the Trash; the menu shows how many items are in it | Automation |
| Empty Pasteboard | Clears the clipboard | |
| Recording | Records audio from a chosen microphone; elapsed time in the menu | Microphone |
| Screenshot | Region, window, multi-window and full-screen capture with an in-place editor ([below](#screenshot-editor)) | Screen Recording |
| Recognize Text | Select a region or window and read its text or QR code on this Mac; shows the result to edit and copy, or copies straight away with Silent recognition | Screen Recording |
| Quit All Apps | Quits every app except Finder; unsaved work still prompts | |
| Eject Disk | Ejects every removable volume | |

How each one is implemented is listed under [Development](#how-each-switch-works).

Settings › Customize reorders and hides switches; the choice is stored in `~/Library/Application Support/Panelumi/config.json`. Rows are dragged into place; a context menu offers Move Up / Move Down / Show in Menu for keyboard use.

Settings › Screenshot holds the capture options; Settings › Recognize Text holds the text-recognition shortcut, Silent recognition and Auto copy; Settings › Recording does the same for audio.

Settings › Recording picks the folder and the microphone. `AVAudioRecorder` only records from the macOS default input, so a chosen microphone becomes the default for as long as a recording runs, and the previous device is restored on stop or quit.

## Screenshot editor

<p align="center"><img src="docs/images/editor.png" width="640" alt="The in-place editor: a frozen region with a red rectangle, an arrow and a label, and the toolbar under it"></p>

- `⌥E` starts a capture (change it in Settings › Screenshot). Drag a region, or click a window to capture that window alone (`⇧`-click several to compose them, then `Return` to edit); `F` takes the whole screen, `R` restores the last region.
- A window pick also takes what was open at that moment: an app's menu, a status-item popover, a floating panel, a desktop widget, or the Dock. Each is captured at the press and cropped to what it draws, so a panel that lives inside a larger transparent window comes out as the panel. The menu bar takes a region instead, as it always has.
- Editing happens **in place**: the selection stays on screen, everything outside it dims, and the toolbar sits under the region — no second window.
- A region can be carried as a block: with no tool picked, drag just inside its edge. A window pick has the same eight handles and can be pulled smaller, but never past the windows it was composed from — there are no pixels out there.
- Tools: rectangle, ellipse, line, arrow (straight / curved / elbow), freehand, highlighter, text (with an optional bubble), numbered markers, mosaic and blur. Hovering a tool shows its name and shortcut letter; picking one reveals its style row below, and clicking the active tool again (or `Esc`, or `V`) puts it down. `⇥` hides the toolbar.
- With no tool picked, clicking an existing mark edits that object — the style row shows its own values — and dragging or the eight handles moves and resizes it; `⌫` deletes the selected mark.
- Colours come from a shared 10-colour palette with recently used and a custom page (hex or RGB); `I` is an eyedropper. Colour and line width are remembered between launches.
- While selecting, the colour and pixel coordinates under the pointer are shown; `⌥` cycles HEX / RGB / HSL and `C` copies the value and leaves capture mode.
- The whole screen freezes the moment the shortcut is pressed, so an open menu or a tooltip is still in the picture and mosaic and blur are exactly what gets saved. A delayed capture counts down in a small pill; press the shortcut again to cancel it.
- `Enter` copies, `Space` saves (`~/Downloads`, PNG by default), `P` pins on screen, `⌘Z` / `⇧⌘Z` undo and redo the marks (the style row keeps the colour and width you set), `Esc` closes; the folder, file-name prefix, format, quality and delay live in Settings › Screenshot.
- The signature button adds a watermark (the macOS full user name, or text from Settings) with a sub-bar for on/off, position (or tiled), size and colour, clipped to the capture; **More…** has the rest, including hiding it from the image while keeping the text in the file metadata. Settings › Screenshot sets the default position, size, angle, opacity and colour.
- Pinned images: the corner × or `Esc` closes, scroll resizes, `⌘`-scroll changes opacity.

## Permissions

macOS TCC cannot be pre-granted. Panelumi shows a **Set up Panelumi** window when a permission is missing, and that window is the only place the app triggers a permission dialog:

- **Automation — System Events** — Dark Mode.
- **Automation — Finder** — Empty Trash and its item count.
- **Accessibility** — Lock Keyboard and Screen Clean.
- **Microphone** — Recording.
- **Screen Recording** — Screenshot and Recognize Text; macOS applies the grant after a relaunch.

Grant there once and the menu never prompts again; using a switch with a missing permission just explains what is off. Reopen the window from the menu's **Permissions…** item or Settings › General. Accessibility and Automation status is also listed in Settings › General.

## Development

```bash
build/Panelumi.app/Contents/MacOS/Panelumi --dump          # every switch + live state
build/Panelumi.app/Contents/MacOS/Panelumi --run keepAwake # run one switch, print result
build/Panelumi.app/Contents/MacOS/Panelumi --hotkeys       # register a probe shortcut, report conflicts
build/Panelumi.app/Contents/MacOS/Panelumi --permissions   # what the app sees for each permission
build/Panelumi.app/Contents/MacOS/Panelumi --menu          # the menu as it is built
build/Panelumi.app/Contents/MacOS/Panelumi --capture-test  # capture the main display, report the result
build/Panelumi.app/Contents/MacOS/Panelumi --editor-demo   # editor over $PANELUMI_DEMO_IMAGE, for screenshots
build/Panelumi.app/Contents/MacOS/Panelumi --ocr-demo      # text recognition over $PANELUMI_DEMO_IMAGE
build/Panelumi.app/Contents/MacOS/Panelumi --audio-inputs  # microphones CoreAudio offers, default marked
build/Panelumi.app/Contents/MacOS/Panelumi --timed-demo    # run the 3 s delayed capture for a visual check
```

```
Sources/PanelumiKit/             # no AppKit UI, unit-testable
  SwitchItem.swift             # one menu row: title, icon, state, action, submenu
  SwitchCatalog.swift          # the built-in switches
  Config.swift                 # order, visibility and shortcuts, JSON persistence
  HotkeyBinding.swift          # key + Carbon modifiers + key-cap label
  Shell.swift / Automation.swift
  Switches/                    # one file per switch
Sources/PanelumiCore/        # the app code, as a library: AppKit + SwiftUI
  Launcher.swift               # PanelumiLauncher.run(), the one public entry point
  MenuController.swift         # NSStatusItem + NSMenu, rebuilt on config change
  HotkeyCenter.swift           # Carbon registration, conflict reporting
  HotkeyRecorder.swift         # NSEvent -> binding, local capture monitor
  SettingsView.swift           # SwiftUI settings
  Screenshot/                  # capture, in-place editor, annotations
Sources/Panelumi/            # thin executable
  main.swift                   # calls PanelumiLauncher.run()
Tests/PanelumiKitTests/          # switches, config, hotkeys, Trash counting
Tests/ScreenshotTests/         # annotation history, styles, capture and selection
Tests/HandoffContractTests/    # handoff API and Sendable, from an outside client module
```

### How each switch works

| Switch | How it works | Note |
|---|---|---|
| Show Hidden Files | `defaults write com.apple.finder AppleShowAllFiles` + Finder restart | Finder restarts |
| Hide Desktop Icons | `defaults write com.apple.finder CreateDesktop` + Finder restart | Finder restarts; menu says "Icons hidden" |
| Dock Autohide | `defaults write com.apple.dock autohide` + `killall Dock` | launchd restarts the Dock |
| Screen Clean | Black overlay on every screen at screen-saver level + keyboard lock | Click once to reveal Stop Clean |
| Keep Awake | `ProcessInfo.beginActivity` (adds `.idleDisplaySleepDisabled` with Keep Display On), optional duration and expiry in the menu | Shown in `pmset -g assertions` |
| Dark Mode | System Events appearance preferences | Needs Automation |
| Mute Sound / Mute Microphone | Core Audio `kAudioDevicePropertyMute` on the default output or input device, falling back to per-channel mute | Volume is never zeroed; a device with no settable mute shows "Not available" |
| Lock Keyboard | `CGEventTap` swallowing key events, auto-unlocks after 5 min | Needs Accessibility |
| Lock Screen | private `SACLockScreenImmediate` from `login.framework` | Falls back to ⌃⌘Q via System Events |
| Night Shift | private `CBBlueLightClient` from `CoreBrightness` (`dlopen`) | No public API; verified on macOS 27 |
| Stage Manager | `com.apple.WindowManager GloballyEnabled` + WindowManager restart | Key name needs a visual check on this Mac |
| Stage Manager Autohide | `com.apple.WindowManager AutoHide` + restart | Same |
| Empty Trash | Finder AppleScript: `count items in trash`, `empty trash` | Needs Automation; direct `~/.Trash` reads are blocked by TCC |
| Empty Pasteboard | `NSPasteboard.clearContents()` | |
| Recording | `AVAudioRecorder` to the folder chosen in Settings › Recording (default `~/Music/Panelumi`), with a microphone picker; elapsed time in the menu | Needs Microphone |
| Screenshot | ScreenCaptureKit region, single-window, multi-window and full-screen capture; borderless editor with rectangle, ellipse, line, arrow, pen, highlighter, text, numbering, mosaic and blur; copy, save, pin | Needs Screen Recording |
| Recognize Text | Same overlay as Screenshot, finishing on selection; Vision `VNRecognizeTextRequest` (accurate, language detection, Traditional/Simplified Chinese, English, Japanese, Korean) and `VNDetectBarcodesRequest` | Runs on device; a QR code wins over surrounding text |
| Quit All Apps | `NSRunningApplication.terminate()`, skips Finder and Panelumi | Unsaved work still prompts |
| Eject Disk | `NSWorkspace.unmountAndEjectDevice`, counts removable volumes | |

Adding a switch is one `SwitchItem` plus one class; `docs/adding-a-switch.md` walks through it.

The designated requirement the signature keeps stable across rebuilds is:

```
identifier "io.github.jwcrystal.panelumi" and certificate leaf = H"…"
```

Verify with `codesign -d -r- build/Panelumi.app`.

## Not on the App Store

Panelumi cannot ship on the Mac App Store in this form, and does not try to:

- It uses private APIs (`SACLockScreenImmediate`, `CBBlueLightClient`), which App Review rejects outright.
- It is not sandboxed and drives Finder and System Events through Apple Events.
- Lock Keyboard is a `CGEventTap` that swallows every key event.
- It has no App Store identifier, no entitlement set and no team signing.
- Private APIs can break on any macOS update; a failing switch degrades to an explanation rather than a crash, but no release here promises otherwise.

Releases attach a CI-built zip, signed with a self-signed certificate and not notarized, so the first launch needs **Open Anyway** (see [Install](#from-a-release)). Build from source instead if you would rather sign it with your own identity, or notarize a Developer ID build before handing it to someone else.

## Localisation

The interface ships in English and Traditional Chinese (Taiwan). English wording in the source doubles as the key; `Resources/zh-Hant.lproj/Localizable.strings` holds the translations, and `scripts/build-app.sh` copies every `.lproj` into the bundle. `./scripts/check-localizations.sh` fails when a `t()` key has no entry or a translation drops a `%@`/`%d` placeholder. A language with no file simply shows English. Settings › General › Language overrides the choice for the app itself — system, English or 繁體中文 — and offers a relaunch, since macOS resolves a bundle's language once at launch.

## Approach

Panelumi keeps to a short, flat native menu, a local build outside the sandbox, and one `SwitchItem` per switch.

## Feedback

Bug reports, questions and switch ideas go to [GitHub Issues](https://github.com/jwcrystal/panelumi/issues). For a bug, include your macOS version, the Panelumi version (Settings › About) and, if a switch misbehaves, the output of `/Applications/Panelumi.app/Contents/MacOS/Panelumi --dump` and `--permissions`.

## License

[Apache License 2.0](LICENSE). Copyright © 2026 Jared Wang. See [NOTICE](NOTICE) for attribution and [TRADEMARKS.md](TRADEMARKS.md) for brand usage. Previously published MIT-licensed versions remain available under their original license.
