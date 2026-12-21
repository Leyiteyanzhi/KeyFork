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
  private var captureID: UInt32?
  var receivedSpace: (() -> Void)?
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
        if key.id == owner.captureID {
          owner.receivedSpace?()
          return noErr
        }
        if let id = owner.routes[key.id] { owner.invoke?(id) }
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }
  // Registered hotkeys can bypass local NSEvent monitors. Hold only this
  // combination while recording, and drop late callbacks by their serial ID.
  func captureSpace() -> Bool {
    let c = Chord.optionSpace
    guard handler != nil, !c.reserved else { return false }
    serial &+= 1
    var ref: EventHotKeyRef?
    guard
      RegisterEventHotKey(
        c.code, c.mods, EventHotKeyID(signature: 0x4b46_4f52, id: serial),
        GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref) == noErr, let ref
    else { return false }
    refs.append(ref)
    captureID = serial
    return true
  }
  func clear() {
    captureID = nil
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
  @Published var selected: UUID? = Store.home
  @Published var automatic = UserDefaults.standard.bool(forKey: "automatic") {
    didSet { UserDefaults.standard.set(automatic, forKey: "automatic") }
  }
  @Published var includeSuggestions = !UserDefaults.standard.bool(forKey: "hideSuggestions") {
    didSet { UserDefaults.standard.set(!includeSuggestions, forKey: "hideSuggestions") }
  }
  @Published var includeMenus = UserDefaults.standard.bool(forKey: "includeMenus") {
    didSet { UserDefaults.standard.set(includeMenus, forKey: "includeMenus") }
  }
  @Published var trusted = false
  @Published var scanning = false
  @Published var detected: [Detected] = []
  var observers: [NSObjectProtocol] = []
  var generation = 0
  var pending: Timer?
  let scanQueue = DispatchQueue(label: "KeyFork.discovery", qos: .utility)
  @Published var errors: [UUID: String] = [:]
  @Published var paused = UserDefaults.standard.bool(forKey: "paused")
  @Published var confirm = false
  @Published var recording = false
  @Published var hint = ""
  let hot = HotKeys()
  let picker = PickerController()
  var local: Any?
  init() {
    let loaded = UserDefaults.standard.data(forKey: "groups").flatMap {
      try? JSONDecoder().decode([Group].self, from: $0)
    }
    groups = loaded ?? []
    hot.receivedSpace = { [weak self] in
      guard let self, self.recording else { return }
      self.saveChord(.optionSpace)
    }
    hot.invoke = { [weak self] id in
      guard let self else { return }
      if let g = self.groups.first(where: { $0.id == id }) {
        self.picker.show(g)
      } else if let d = self.detected.first(where: { $0.group.id == id }) {
        self.showDetected(d)
      }
    }
    local = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, self.recording else { return e }
      if e.keyCode == 53 {
        self.stopRecording()
        return nil
      }
      if !e.isARepeat { self.saveChord(Chord(event: e)) }
      return nil
    }
    sync()
  }
  func saveChord(_ chord: Chord) {
    guard chord.supported else {
      hint = tr("请同时按下 ⌃、⌥ 或 ⌘ 和一个字母、数字或空格。", "Use ⌃, ⌥ or ⌘ plus a letter, number or Space.")
      return
    }
    guard !chord.reserved else {
      hint = tr("此组合已由系统保留，请换一个快捷键。", "System shortcut reserved. Choose another.")
      return
    }
    if let duplicate = groups.first(where: { $0.chord == chord && $0.id != selected }) {
      hint =
        tr("已绑定到「", "Already used by “") + duplicate.name + tr("」，请将应用添加到该组。", "”. Add apps there.")
      return
    }
    recording = false
    hint = ""
    edit {
      if $0.chord != chord { $0.enabled = false }
      $0.chord = chord
    }
  }
  func beginRecording() {
    hint = ""
    recording = true
    sync()
  }
  func interrupted() {
    stopRecording()
    hint = tr(
      "录制已中断。如果其他应用先响应，请点「手动选择」。",
      "Recording interrupted. Use Choose manually if another app intercepts the keys.")
  }
  func chooseChord() {
    let saved = current?.chord ?? .optionSpace
    stopRecording()
    let panel = NSAlert()
    panel.messageText = tr("手动选择快捷键", "Choose a shortcut")
    panel.informativeText = tr(
      "选中修饰键和主键，无需按下快捷键。", "Select modifiers and a key without pressing the shortcut.")
    let stack = NSStackView()
    stack.orientation = .horizontal
    stack.spacing = 8
    let modifiers: [(String, UInt32)] = [("⌃", 4096), ("⌥", 2048), ("⇧", 512), ("⌘", 256)]
    let buttons = modifiers.map { symbol, flag in
      let b = NSButton(title: symbol, target: nil, action: nil)
      b.setButtonType(.pushOnPushOff)
      b.bezelStyle = .rounded
      b.state = saved.mods & flag != 0 ? .on : .off
      b.font = .systemFont(ofSize: 17)
      b.widthAnchor.constraint(equalToConstant: 45).isActive = true
      stack.addArrangedSubview(b)
      return b
    }
    let list = NSPopUpButton()
    let codes = Chord.names.keys.sorted { Chord.names[$0]! < Chord.names[$1]! }
    list.addItems(withTitles: codes.map { Chord.names[$0]! })
    if let i = codes.firstIndex(of: saved.code) { list.selectItem(at: i) }
    stack.addArrangedSubview(list)
    stack.frame = NSRect(x: 0, y: 0, width: 326, height: 36)
    panel.accessoryView = stack
    panel.addButton(withTitle: tr("保存", "Save"))
    panel.addButton(withTitle: tr("取消", "Cancel"))
    guard panel.runModal() == .alertFirstButtonReturn, list.indexOfSelectedItem >= 0 else { return }
    var mods: UInt32 = 0
    for i in buttons.indices where buttons[i].state == .on { mods |= modifiers[i].1 }
    saveChord(Chord(codes[list.indexOfSelectedItem], mods))
  }
  var current: Group? { groups.first { $0.id == selected } }
  func sync() {
    hot.clear()
    errors = [:]
    defer { UserDefaults.standard.set(try? JSONEncoder().encode(groups), forKey: "groups") }
    UserDefaults.standard.set(paused, forKey: "paused")
    if recording {
      if !hot.captureSpace() {
        hint = tr("⌥ Space 无法临时注册，可点「手动选择」设置。", "Could not capture ⌥ Space. Choose it manually.")
      }
      return
    }
    guard !paused else { return }
    if automatic {
      for d in detected where !groups.contains(where: { $0.chord == d.group.chord }) {
        if let msg = hot.bind(d.group) { errors[d.group.id] = msg }
      }
    }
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
    let g = Group(tr("自定义", "Custom") + " \(groups.count+1)")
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
