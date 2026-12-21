import AppKit
import Core

struct Detected {
  var group: Group
  var sources: [String: String]
}

enum DiscoverApps {
  // Suggestions are explicitly distinguished from observed bindings.
  static let assistants = [
    "com.openai.codex", "com.google.GeminiMacOS", "com.anysphere.sand", "com.t3tools.t3code",
    "com.anthropic.claudefordesktop", "com.bot.pc.doubao",
  ]
  static func suggestions() -> [Target] {
    assistants.compactMap { id in
      guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
        return nil
      }
      return Target(
        id,
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
      )
    }
  }
  static func inspect(_ apps: [NSRunningApplication], menus: Bool, suggestions: [Target])
    -> [Detected]
  {
    var discovery = Discovery()
    for app in apps {
      guard let id = app.bundleIdentifier, let name = app.localizedName, !app.isTerminated else {
        continue
      }
      let t = Target(id, name)
      let keys =
        CFPreferencesCopyKeyList(id as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        as? [String] ?? []
      for key in keys
      where key.hasPrefix("KeyboardShortcuts_") || key.lowercased().contains("hotkey")
        || key.lowercased().contains("globalshortcut")
      {
        guard let value = CFPreferencesCopyAppValue(key as CFString, id as CFString),
          let chord = Chord.preference(value)
        else { continue }
        discovery.insert(t, for: chord, source: .preference)
      }
      if menus && AXIsProcessTrusted() {
        for chord in Commands.menuChords(app) { discovery.insert(t, for: chord, source: .menu) }
      }
    }
    for t in suggestions { discovery.insert(t, for: .optionSpace, source: .suggestion) }
    return discovery.choices.compactMap { chord, matches -> Detected? in
      let hasSuggestions = matches.contains { $0.source == .suggestion }
      let name = hasSuggestions ? tr("AI 应用推荐", "AI suggestions") : tr("快捷键匹配", "Shortcut matches")
      let group = Group(name, chord: chord, items: matches.map { $0.target })
      var labels: [String: String] = [:]
      for m in matches {
        switch m.source {
        case .preference: labels[m.target.bundle] = tr("应用设置", "App preferences")
        case .menu: labels[m.target.bundle] = tr("菜单快捷键", "Menu shortcut")
        case .suggestion: labels[m.target.bundle] = tr("已安装 · 推荐", "Installed · Suggested")
        }
      }
      return Detected(group: group, sources: labels)
    }.sorted { ($0.group.chord?.title ?? "") < ($1.group.chord?.title ?? "") }
  }
}

extension Commands {
  // Only read key equivalents. Do not read command labels or document names.
  static func menuChords(_ app: NSRunningApplication) -> Set<Chord> {
    var found = Set<Chord>()
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.12)
    let end = ProcessInfo.processInfo.systemUptime + 0.7
    guard let bar: AXUIElement = attribute(root, kAXMenuBarAttribute) else { return [] }
    for top in children(bar).dropFirst() {
      if ProcessInfo.processInfo.systemUptime > end { break }
      guard let list = children(top).first else { continue }
      for item in children(list) {
        if ProcessInfo.processInfo.systemUptime > end { return found }
        guard let flags: Int = attribute(item, kAXMenuItemCmdModifiersAttribute) else { continue }
        let vk: UInt32? = attribute(item, kAXMenuItemCmdVirtualKeyAttribute)
        let code: UInt32
        if let vk, Chord.names[vk] != nil {
          code = vk
        } else if let key: String = attribute(item, kAXMenuItemCmdCharAttribute),
          let mapped = Chord.names.first(where: {
            $0.value == (key == " " ? "Space" : key.uppercased())
          })
        {
          code = mapped.key
        } else {
          continue
        }
        var mods: UInt32 = flags & 8 == 0 ? 256 : 0
        if flags & 1 != 0 { mods |= 512 }
        if flags & 2 != 0 { mods |= 2048 }
        if flags & 4 != 0 { mods |= 4096 }
        found.insert(Chord(code, mods))
      }
    }
    return found
  }
}

extension Store {
  static let home = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
  func startDiscovery() {
    let center = NSWorkspace.shared.notificationCenter
    for event in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      observers.append(
        center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
          self?.scheduleRefresh()
        })
    }
    refresh()
  }
  func scheduleRefresh() {
    pending?.invalidate()
    pending = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
      self?.refresh()
    }
  }
  func refresh() {
    generation += 1
    let ticket = generation
    trusted = AXIsProcessTrusted()
    if !automatic || paused {
      scanning = false
      detected = []
      sync()
      return
    }
    scanning = true
    let apps = NSWorkspace.shared.runningApplications.filter {
      $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier
    }
    let menus = trusted && includeMenus
    let suggestions = includeSuggestions ? DiscoverApps.suggestions() : []
    if !suggestions.isEmpty && detected.isEmpty {
      detected = DiscoverApps.inspect([], menus: false, suggestions: suggestions)
      sync()
    }
    scanQueue.async { [weak self] in
      let results = DiscoverApps.inspect(apps, menus: menus, suggestions: suggestions)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == ticket else { return }
        self.scanning = false
        self.detected = results
        self.sync()
      }
    }
  }
  func showDetected(_ d: Detected) {
    if let saved = groups.first(where: { $0.chord == d.group.chord }) {
      picker.show(saved)
    } else {
      picker.show(d.group, sources: d.sources)
    }
  }
  func toggleAuto() {
    automatic.toggle()
    if automatic && paused { paused = false }
    refresh()
  }
  func togglePause() {
    paused.toggle()
    refresh()
  }
}
