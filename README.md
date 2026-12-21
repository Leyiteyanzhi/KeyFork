<p align="center"><img src="Assets/Icon.png" width="106" alt="KeyFork"></p>

# KeyFork

**One shortcut, up to nine actions.** Open a floating picker on your Mac, then press a number to switch apps or run a menu command.

[Download for Apple silicon](https://github.com/Leyiteyanzhi/KeyFork/releases/latest) · [简体中文](README.zh-CN.md) · [Report a problem](https://github.com/Leyiteyanzhi/KeyFork/issues)

## Try it in a minute

1. Unzip the release, move KeyFork.app to Applications and open it. Requires macOS 14+. The binary is ad-hoc signed and **not notarized**. Gatekeeper may block the download. Review the source and build locally if you prefer. See [Apple’s guidance](https://support.apple.com/102445).
2. Turn on **Auto-detect**. No groups are required. KeyFork checks readable shortcut preferences of running desktop apps and refreshes after launches, exits and wake. Use Refresh after editing another app’s shortcuts.
3. Press a matched shortcut, then **1–9** to activate an app. Arrow keys and Return, a click, or Esc also work. Closing settings leaves the menu bar control available.
4. **⌥ Space** can also show installed AI assistants. These are labeled suggestions, not detected registrations. Turn this off for exact matches only.
5. Optional menu matching requires Accessibility. KeyFork checks first-level menu shortcuts with multiple modifiers including Control or Option, plus Option-Space. A matching menu in two apps does not imply a global conflict. Enabling menu matching can override those combinations across apps. Automatic picks only activate an app.
6. Custom groups always take precedence, including when switched off. Use the recorder or **Choose manually** if another app intercepts a key. Pause all shortcuts from the menu bar to release them.

## Discovery scope

Only a subset of preferences is readable. KeyFork recognizes keyboard shortcut JSON or dictionaries with carbonKeyCode/carbonModifiers or keyCode/modifierFlags in supported fields. Matches require two different apps. It registers only candidate combinations, rather than monitoring all typing. Apps with private bindings, background-only helpers and nonstandard menus may be missed. Menu suggestions are not persisted.

## How conflicts work

KeyFork uses macOS RegisterEventHotKey in exclusive mode. It checks system shortcuts, rejects duplicate bindings within KeyFork, and reports exclusive registration failures. Shared registrations can be suppressed while a group is active. Apps that listen for raw events may still respond. A successful registration does not prove a key was unused. Key labels use US physical key positions.

To share a key, add the apps to one group. Launching an app activates it. This does not replay its original global command. macOS does not expose a complete list of global hotkey owners.

**Match app menus** optionally looks for matching first-level menu commands in the running apps in a group. Grant Accessibility only if you want this feature. Select a match to add it as a separate action. Nested menus, dynamically renamed items and apps without standard accessibility menus may not work. Only add commands you intend to execute immediately. The picker launches the app and attempts to press that command once.

## Privacy

No network service, analytics, or global keystroke recorder. KeyFork stores group names, app identifiers, selected menu paths and shortcuts in local preferences. The recorder can temporarily register Option-Space while waiting for input. Global hotkeys use system registration. Launching apps needs no Accessibility or Input Monitoring permission.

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
