<p align="center"><img src="Assets/Icon.png" width="106" alt="KeyFork"></p>

# KeyFork

**One shortcut, up to nine actions.** Open a floating picker on your Mac, then press a number to switch apps or run a menu command.

[Download for Apple silicon](https://github.com/Leyiteyanzhi/KeyFork/releases/latest) · [简体中文](README.zh-CN.md) · [Report a problem](https://github.com/Leyiteyanzhi/KeyFork/issues)

## Try it in a minute

1. Unzip the release, move KeyFork.app to Applications and open it. Requires macOS 14+. The binary is ad-hoc signed and **not notarized**. Gatekeeper may block the download. Review the source and build locally if you prefer. See [Apple’s guidance](https://support.apple.com/102445).
2. Click **Preview picker** in Quick tools. Press **1** for Calculator, **2** for TextEdit or **3** for Preview. The example starts disabled.
3. Click the shortcut to record your own, or keep **⌃⌥⇧⌘J**. Turn on **Enable group**. Changing the binding turns it off until you enable it again.
4. Use the shortcut anywhere. Choose with 1–9, a click, or ↑/↓ and Return. Escape cancels. Close the settings window to keep KeyFork in the menu bar. Pause or quit there to release shortcuts.

## How conflicts work

KeyFork uses macOS RegisterEventHotKey in exclusive mode. It checks system shortcuts, rejects duplicate bindings within KeyFork, and reports exclusive registration failures. Shared registrations can be suppressed while a group is active. Apps that listen for raw events may still respond. A successful registration does not prove a key was unused. Key labels use US physical key positions.

To share a key, add the apps to one group. Launching an app activates it. This does not replay its original global command. macOS does not expose a complete list of global hotkey owners.

**Match app menus** optionally looks for matching first-level menu commands in the running apps in a group. Grant Accessibility only if you want this feature. Select a match to add it as a separate action. Nested menus, dynamically renamed items and apps without standard accessibility menus may not work. Only add commands you intend to execute immediately. The picker launches the app and attempts to press that command once.

## Privacy

No network service, analytics, or global keystroke recorder. KeyFork stores group names, app identifiers, selected menu paths and shortcuts in local preferences. Only the recorder and picker handle key presses in KeyFork windows. Global hotkeys use system registration. Launching apps needs no Accessibility or Input Monitoring permission.

## Build & test

Use a recent Swift toolchain with the macOS 26 SDK or newer. No third-party dependencies.

```sh
git clone https://github.com/Leyiteyanzhi/KeyFork.git
cd KeyFork
swift run CoreTests
./Scripts/build.sh
open dist/KeyFork.app
```

The script builds for the host architecture and produces an ad-hoc signed app and ZIP. Open Package.swift in Xcode to edit. The picker uses Liquid Glass on macOS 26+ and native material on earlier versions. English and Simplified Chinese are included.

Contributions welcome. Include macOS version, keyboard layout, app version and reproducible steps with bug reports. Never attach sensitive keyboard logs.

[MIT license](LICENSE)
