import AppKit
import Core
import SwiftUI

final class ChooserPanel: NSPanel {
  override var canBecomeKey: Bool { true }
}
final class PickerController: NSObject, ObservableObject, NSWindowDelegate {
  @Published var index = 0
  var panel: ChooserPanel?
  var monitor: Any?
  var group: Core.Group?
  func show(_ g: Core.Group, sources: [String: String] = [:]) {
    guard !g.items.isEmpty else { return }
    if panel != nil { close() }
    group = g
    index = 0
    let screen =
      NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
    let area = screen.visibleFrame
    let size = NSSize(
      width: min(area.width - 24, 420),
      height: min(area.height - 24, 104 + CGFloat(g.items.count) * 58))
    let frame = NSRect(
      x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width,
      height: size.height
    ).integral
    let p = ChooserPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    p.isFloatingPanel = true
    p.level = .popUpMenu
    p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    p.isReleasedWhenClosed = false
    p.delegate = self
    p.contentView = NSHostingView(
      rootView: ChoiceView(owner: self, group: g, sources: sources).frame(
        width: frame.width, height: frame.height))
    panel = p
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, self.panel?.isKeyWindow == true else { return e }
      if let n = Chord.number(e.keyCode) {
        self.select(n)
        return nil
      }
      switch e.keyCode {
      case 53: self.close()
      case 125, 48:
        self.index = g.next(
          self.index, e.keyCode == 48 && e.modifierFlags.contains(.shift) ? -1 : 1)
      case 126: self.index = g.next(self.index, -1)
      case 36, 76: self.select(self.index)
      default:
        if e.modifierFlags.contains(.command) {
          self.close()
          return e
        }
      }
      return nil
    }
    p.makeKeyAndOrderFront(nil)
  }
  func windowDidResignKey(_ notification: Notification) { if panel != nil { close() } }
  func close() {
    if let monitor {
      NSEvent.removeMonitor(monitor)
      self.monitor = nil
    }
    let p = panel
    panel = nil
    p?.delegate = nil
    p?.orderOut(nil)
    p?.contentView = nil
    group = nil
  }
  func select(_ i: Int) {
    guard let items = group?.items, items.indices.contains(i) else {
      NSSound.beep()
      return
    }
    close()
    Commands.execute(items[i])
  }
}

struct AppIcon: View {
  let item: Target
  var body: some View {
    Image(nsImage: item.icon).resizable().interpolation(.high).scaledToFit().accessibilityHidden(
      true)
  }
}
struct ChoiceView: View {
  @ObservedObject var owner: PickerController
  let group: Core.Group
  let sources: [String: String]
  @Environment(\.accessibilityReduceTransparency) var reduce
  @ViewBuilder var surface: some View {
    if #available(macOS 26, *), !reduce {
      Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 26))
    } else {
      RoundedRectangle(cornerRadius: 26).fill(.regularMaterial)
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "arrow.triangle.branch").foregroundStyle(.secondary)
        Text(group.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
        Spacer()
        Text(group.chord?.title ?? "").font(.system(size: 14, weight: .medium)).foregroundStyle(
          .secondary)
      }.padding(.horizontal, 14).frame(height: 49)
      ScrollViewReader { scroll in
        ScrollView {
          VStack(spacing: 2) {
            ForEach(Array(group.items.enumerated()), id: \.element.id) { i, t in
              let active = owner.index == i
              Button {
                owner.select(i)
              } label: {
                HStack(spacing: 12) {
                  AppIcon(item: t).frame(width: 38, height: 38)
                  VStack(alignment: .leading, spacing: 2) {
                    Text(t.title).font(.system(size: 16, weight: .medium)).lineLimit(1)
                    if let source = sources[t.bundle] {
                      Text(source).font(.caption).opacity(0.85)
                    } else if !t.menu.isEmpty {
                      Text(t.name).font(.caption).opacity(0.83)
                    }
                  }
                  Spacer()
                  Text(String(i + 1)).font(.system(size: 14, weight: .semibold, design: .rounded))
                    .frame(width: 26, height: 25).background(
                      .primary.opacity(active ? 0.21 : 0.075), in: RoundedRectangle(cornerRadius: 7)
                    )
                }.padding(.horizontal, 13).frame(height: 56).contentShape(Rectangle())
                  .foregroundStyle(active ? Color.white : Color.primary)
                  .background(
                    active ? Color(nsColor: .selectedContentBackgroundColor) : .clear,
                    in: RoundedRectangle(cornerRadius: 15))
              }.buttonStyle(.plain).id(i).accessibilityLabel("\(i+1) \(t.title)")
                .accessibilityAddTraits(active ? .isSelected : [])
                .onContinuousHover { phase in if case .active = phase { owner.index = i } }
            }
          }
        }.scrollBounceBehavior(.basedOnSize).onChange(of: owner.index) { _, n in scroll.scrollTo(n)
        }
      }
      HStack(spacing: 16) {
        Text(tr("↑↓  选择", "↑↓  Navigate"))
        Text(tr("↩  打开", "↩  Open"))
        Spacer()
        Text(tr("esc  取消", "esc  Cancel"))
      }
      .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(.horizontal, 14)
      .frame(height: 43)
    }.padding(.horizontal, 11).padding(.vertical, 6).background { surface }
  }
}
