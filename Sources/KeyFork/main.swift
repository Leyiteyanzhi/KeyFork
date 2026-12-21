import Cocoa
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  let store = Store()
  var window: NSWindow!
  var status: NSStatusItem!
  func applicationDidFinishLaunching(_ notification: Notification) {
    store.startDiscovery()
    let main = NSMenu()
    let appMenu = NSMenu()
    let edit = NSMenu(title: "Edit")
    let first = NSMenuItem()
    first.submenu = appMenu
    main.addItem(first)
    appMenu.addItem(
      withTitle: tr("关闭窗口", "Close Window"), action: #selector(NSWindow.performClose(_:)),
      keyEquivalent: "w")
    appMenu.addItem(
      withTitle: tr("退出 KeyFork", "Quit KeyFork"), action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
    for (label, key, action) in [
      ("Cut", "x", "cut:"), ("Copy", "c", "copy:"), ("Paste", "v", "paste:"),
      ("Select All", "a", "selectAll:"),
    ] {
      edit.addItem(withTitle: label, action: Selector(action), keyEquivalent: key)
    }
    NSApp.mainMenu = main
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    status.button?.image = NSImage(
      systemSymbolName: "arrow.triangle.branch", accessibilityDescription: "KeyFork")
    status.button?.toolTip = "KeyFork"
    let m = NSMenu()
    m.delegate = self
    status.menu = m
    window = NSWindow(
      contentRect: NSMakeRect(0, 0, 840, 630),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.title = "KeyFork"
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.contentViewController = NSHostingController(rootView: SettingsView(store: store))
    window.setContentSize(NSSize(width: 840, height: 630))
    window.center()
    window.setFrameAutosaveName("KeyForkSettings")
    if !ProcessInfo.processInfo.arguments.contains("--background") { show() }
  }
  func windowDidResignKey(_ notification: Notification) {
    if store.recording { store.interrupted() }
  }
  func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    func entry(_ text: String, _ action: Selector) -> NSMenuItem {
      let i = menu.addItem(withTitle: text, action: action, keyEquivalent: "")
      i.target = self
      return i
    }
    _ = entry(tr("打开 KeyFork", "Open KeyFork"), #selector(show))
    entry(tr("自动识别", "Auto-detect"), #selector(automatic)).state = store.automatic ? .on : .off
    _ = entry(
      store.paused ? tr("恢复所有快捷键", "Resume shortcuts") : tr("暂停所有快捷键", "Pause shortcuts"),
      #selector(pause))
    menu.addItem(.separator())
    for g in store.groups where !g.items.isEmpty {
      entry(g.name + "    " + (g.chord?.title ?? ""), #selector(launch(_:))).representedObject =
        g.id
    }
    menu.addItem(.separator())
    _ = entry(tr("退出 KeyFork", "Quit KeyFork"), #selector(quit))
  }
  @objc func show() {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  @objc func automatic() { store.toggleAuto() }
  func applicationDidBecomeActive(_ notification: Notification) {
    if store.trusted != AXIsProcessTrusted() || (store.automatic && !store.scanning) {
      store.scheduleRefresh()
    }
  }
  @objc func pause() {
    store.togglePause()
  }
  @objc func launch(_ item: NSMenuItem) {
    if let g = store.groups.first(where: { $0.id == item.representedObject as? UUID }) {
      store.picker.show(g)
    }
  }
  @objc func quit() { NSApp.terminate(nil) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
