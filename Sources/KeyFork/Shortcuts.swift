import AppKit
import Carbon
import Core

func tr(_ zh: String, _ en: String) -> String {
  Locale.preferredLanguages.first?.hasPrefix("zh") == true ? zh : en
}
extension Chord {
  init(event: NSEvent) {
    let f = event.modifierFlags
    var m: UInt32 = 0
    if f.contains(.command) { m |= 256 }
    if f.contains(.option) { m |= 2048 }
    if f.contains(.control) { m |= 4096 }
    if f.contains(.shift) { m |= 512 }
    self.init(UInt32(event.keyCode), m)
  }
  var reserved: Bool {
    if mods == 256 && [0, 6, 7, 8, 9, 12, 13, 4, 46, 35, 1, 31, 45].contains(code) { return true }
    var result: Unmanaged<CFArray>?
    guard CopySymbolicHotKeys(&result) == 0,
      let list = result?.takeRetainedValue() as? [[String: NSNumber]]
    else { return false }
    return list.contains { row in
      row["kHISymbolicHotKeyEnabled"]?.boolValue == true
        && row["kHISymbolicHotKeyCode"]?.uint32Value == code
        && (row["kHISymbolicHotKeyModifiers"]?.uint32Value ?? 0) & 0x1b00 == mods
    }
  }
}
final class HotKeys {
  private var handler: EventHandlerRef?
  private var refs: [EventHotKeyRef] = []
  private var routes: [UInt32: UUID] = [:]
  private var serial: UInt32 = 0
  var invoke: ((UUID) -> Void)?
  init() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        var key = EventHotKeyID()
        guard let context,
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &key) == 0, key.signature == 0x4b46_4f52
        else { return OSStatus(eventNotHandledErr) }
        let owner = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
        if let id = owner.routes[key.id] { owner.invoke?(id) }
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }
  func clear() {
    for ref in refs { UnregisterEventHotKey(ref) }
    refs = []
    routes = [:]
  }
  deinit {
    clear()
    if let handler { RemoveEventHandler(handler) }
  }
  func bind(_ group: Group) -> String? {
    guard let c = group.chord, c.supported, !group.items.isEmpty else {
      return tr("请先设置快捷键并添加应用。", "Choose a shortcut and add an app.")
    }
    guard !c.reserved else {
      return tr("系统或常用编辑快捷键，请换一个组合。", "Reserved system or editing shortcut. Choose another.")
    }
    guard handler != nil else { return tr("无法启动热键服务", "Hotkey service unavailable") }
    serial &+= 1
    var ref: EventHotKeyRef?
    let status = RegisterEventHotKey(
      c.code, c.mods, EventHotKeyID(signature: 0x4b46_4f52, id: serial),
      GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
    guard status == 0, let ref else {
      return status == -9878
        ? tr(
          "该键已被独占，请关闭原快捷键或更换组合。",
          "Already claimed exclusively. Disable the original shortcut or choose another.")
        : tr("注册失败", "Registration failed") + " (\(status))"
    }
    refs.append(ref)
    routes[serial] = group.id
    return nil
  }
}

extension Target {
  var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) }
  var icon: NSImage {
    url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage(
      named: NSImage.applicationIconName)!
  }
  var title: String { menu.last ?? name }
}
func alert(_ message: String) {
  let a = NSAlert()
  a.messageText = "KeyFork"
  a.informativeText = message
  a.runModal()
}

final class Store: ObservableObject {
  @Published var groups: [Group]
  @Published var selected: UUID?
  @Published var errors: [UUID: String] = [:]
  @Published var paused = UserDefaults.standard.bool(forKey: "paused")
  @Published var confirm = false
  @Published var recording = false
  @Published var hint = ""
  let hot = HotKeys()
  let picker = PickerController()
  var local: Any?
  init() {
    let sample = Group(
      tr("随手工具", "Quick tools"), chord: Chord(38, 0x1b00),
      items: [
        Target("com.apple.calculator", tr("计算器", "Calculator")),
        Target("com.apple.TextEdit", tr("文本编辑", "TextEdit")),
        Target("com.apple.Preview", tr("预览", "Preview")),
      ])
    let loaded = UserDefaults.standard.data(forKey: "groups").flatMap {
      try? JSONDecoder().decode([Group].self, from: $0)
    }
    groups = loaded ?? [sample]
    selected = groups.first?.id
    hot.invoke = { [weak self] id in
      guard let self, let g = self.groups.first(where: { $0.id == id }) else { return }
      self.picker.show(g)
    }
    local = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, self.recording else { return e }
      if e.keyCode == 53 {
        self.stopRecording()
        return nil
      }
      let chord = Chord(event: e)
      guard chord.supported, !chord.reserved else {
        self.hint = tr("请使用其他组合，至少包含 ⌃、⌥ 或 ⌘。", "Try another combination with ⌃, ⌥ or ⌘.")
        return nil
      }
      if let duplicate = self.groups.first(where: { $0.chord == chord && $0.id != self.selected }) {
        self.hint =
          tr("已绑定到「", "Already used by “") + duplicate.name
          + tr("」，请将应用添加到该组。", "”. Add apps there.")
        return nil
      }
      self.recording = false
      self.hint = ""
      self.edit {
        $0.chord = chord
        $0.enabled = false
      }
      return nil
    }
    sync()
  }
  var current: Group? { groups.first { $0.id == selected } }
  func sync() {
    hot.clear()
    errors = [:]
    defer { UserDefaults.standard.set(try? JSONEncoder().encode(groups), forKey: "groups") }
    UserDefaults.standard.set(paused, forKey: "paused")
    guard !paused && !recording else { return }
    for i in groups.indices where groups[i].enabled {
      if let msg = hot.bind(groups[i]) {
        errors[groups[i].id] = msg
        groups[i].enabled = false
      }
    }
  }
  func edit(_ change: (inout Group) -> Void) {
    guard let i = groups.firstIndex(where: { $0.id == selected }) else { return }
    change(&groups[i])
    if groups[i].items.isEmpty { groups[i].enabled = false }
    sync()
  }
  func stopRecording() {
    recording = false
    hint = ""
    sync()
  }
  func create() {
    stopRecording()
    let g = Group(tr("新建分组", "New group"))
    groups.append(g)
    selected = g.id
    sync()
  }
  func add(_ t: Target) {
    if current?.items.count == 9 {
      alert(tr("每组最多九项。", "Each group supports up to nine actions."))
      return
    }
    var added = false
    edit { added = $0.add(t) }
    if !added { alert(tr("该操作已存在。", "Action already exists.")) }
  }
  func choose() {
    let p = NSOpenPanel()
    p.directoryURL = URL(fileURLWithPath: "/Applications")
    p.allowedContentTypes = [.applicationBundle]
    p.allowsMultipleSelection = true
    if p.runModal() == .OK {
      for url in p.urls {
        guard let id = Bundle(url: url)?.bundleIdentifier,
          NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
        else {
          alert(tr("无法定位应用", "Cannot resolve application"))
          continue
        }
        add(
          Target(
            id,
            FileManager.default.displayName(atPath: url.path).replacingOccurrences(
              of: ".app", with: "")))
      }
    }
  }
}
