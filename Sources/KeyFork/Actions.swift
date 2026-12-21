import Cocoa
import Core

// Only inspect standard menu bar commands. Never persist document or recent-file menus.
enum Commands {
  static func attribute<T>(_ e: AXUIElement, _ key: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, key as CFString, &value) == .success else { return nil }
    return value as? T
  }
  static func children(_ e: AXUIElement) -> [AXUIElement] {
    attribute(e, kAXChildrenAttribute) ?? []
  }
  static func matching(_ app: NSRunningApplication, chord: Chord?, path: [String]? = nil) -> [(
    [String], AXUIElement
  )] {
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.35)
    guard let bar: AXUIElement = attribute(root, kAXMenuBarAttribute) else { return [] }
    var matches: [([String], AXUIElement)] = []
    for menu in children(bar).dropFirst() {
      guard let title: String = attribute(menu, kAXTitleAttribute),
        path == nil || title == path?.first, let list = children(menu).first
      else { continue }
      for item in children(list) {
        guard let name: String = attribute(item, kAXTitleAttribute), !name.isEmpty else { continue }
        if let path {
          if path == [title, name] { matches.append((path, item)) }
          continue
        }
        guard let chord, let flags: Int = attribute(item, kAXMenuItemCmdModifiersAttribute) else {
          continue
        }
        let key: String = attribute(item, kAXMenuItemCmdCharAttribute) ?? ""
        let vk: Int? = attribute(item, kAXMenuItemCmdVirtualKeyAttribute)
        guard
          vk.map({ $0 == Int(chord.code) })
            ?? (!key.isEmpty && key.uppercased() == Chord.names[chord.code])
        else { continue }
        var mods: UInt32 = flags & 8 == 0 ? 256 : 0
        if flags & 1 != 0 { mods |= 512 }
        if flags & 2 != 0 { mods |= 2048 }
        if flags & 4 != 0 { mods |= 4096 }
        if mods == chord.mods { matches.append(([title, name], item)) }
      }
    }
    return matches
  }
  static func execute(_ t: Target) {
    guard let url = t.url else {
      alert(tr("找不到应用，请重新添加。", "Application missing. Add it again."))
      return
    }
    if !t.menu.isEmpty && !AXIsProcessTrusted() {
      alert(tr("执行菜单命令需要辅助功能权限。", "Menu actions require Accessibility access."))
      return
    }
    NSWorkspace.shared.openApplication(at: url, configuration: .init()) { app, error in
      guard let app else {
        DispatchQueue.main.async { alert(error?.localizedDescription ?? "Launch failed") }
        return
      }
      guard !t.menu.isEmpty else { return }
      DispatchQueue.global().asyncAfter(deadline: .now() + 0.45) {
        let matches = matching(app, chord: nil, path: t.menu)
        guard matches.count == 1, app.isActive,
          AXUIElementPerformAction(matches[0].1, kAXPressAction as CFString) == .success
        else {
          DispatchQueue.main.async {
            alert(tr("菜单项不可用，请在应用就绪后重试。", "Menu unavailable. Retry when the app is ready."))
          }
          return
        }
      }
    }
  }
}

extension Store {
  func scan() {
    guard let g = current, let c = g.chord else { return }
    guard AXIsProcessTrusted() else {
      let a = NSAlert()
      a.messageText = tr("允许读取应用菜单", "Allow menu access")
      a.informativeText = tr(
        "仅此功能需要辅助功能权限。扫描会在本机匹配所选应用的菜单快捷键，无法枚举后台热键。",
        "Only menu actions need Accessibility access. Scanning matches menu shortcuts of the apps in this group locally. Background hotkeys cannot be listed."
      )
      a.addButton(withTitle: tr("打开系统设置", "Open System Settings"))
      a.addButton(withTitle: tr("取消", "Cancel"))
      if a.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.open(
          URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        )
      }
      return
    }
    var ids = Set<String>()
    let targets = g.items.filter { ids.insert($0.bundle).inserted }
    hint = tr("正在检查菜单…", "Checking menus…")
    DispatchQueue.global(qos: .userInitiated).async {
      var found = [Target]()
      var count = 0
      for item in targets {
        guard
          let app = NSRunningApplication.runningApplications(withBundleIdentifier: item.bundle)
            .first
        else { continue }
        count += 1
        for (path, _) in Commands.matching(app, chord: c) {
          found.append(Target(item.bundle, item.name, menu: path))
        }
      }
      let result = found
      let checked = count
      DispatchQueue.main.async {
        guard self.selected == g.id, self.current?.chord == c else { return }
        self.hint = ""
        let a = NSAlert()
        a.messageText = tr("菜单匹配", "Menu matches") + " · " + c.title
        a.informativeText = tr(
          "已检查 \(checked) 个运行中的应用。只匹配一级菜单命令，无法识别所有全局热键。",
          "Checked \(checked) running apps. Only direct menu commands are matched. Global hotkeys may be invisible."
        )
        if result.isEmpty {
          a.runModal()
          return
        }
        let list = NSPopUpButton(frame: NSMakeRect(0, 0, 320, 28))
        for t in result {
          list.addItem(withTitle: t.name + " › " + t.menu.joined(separator: " › "))
        }
        a.accessoryView = list
        a.addButton(withTitle: tr("添加命令", "Add action"))
        a.addButton(withTitle: tr("取消", "Cancel"))
        if a.runModal() == .alertFirstButtonReturn, list.indexOfSelectedItem >= 0 {
          self.add(result[list.indexOfSelectedItem])
        }
      }
    }
  }
}
