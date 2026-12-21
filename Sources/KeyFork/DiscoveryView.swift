import Core
import SwiftUI

struct DiscoveryView: View {
  @ObservedObject var store: Store
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        HStack {
          VStack(alignment: .leading, spacing: 7) {
            Text(tr("自动识别", "Auto-detect")).font(.system(size: 27, weight: .bold))
            Text(
              tr(
                "开启后，按下匹配的快捷键，再用数字选择应用。", "Press a matched shortcut, then a number to open an app.")
            ).foregroundStyle(.secondary)
          }
          Spacer()
          Toggle(
            tr("自动识别", "Auto-detect"),
            isOn: Binding(get: { store.automatic }, set: { _ in store.toggleAuto() })
          ).labelsHidden().toggleStyle(.switch).controlSize(.large)
        }
        if store.paused {
          Button(tr("已暂停 · 恢复所有快捷键", "Paused · Resume shortcuts")) { store.togglePause() }
        }
        if store.automatic && !store.paused {
          HStack {
            Text(tr("可用选择器", "Pickers")).font(.headline)
            Spacer()
            if store.scanning { ProgressView().controlSize(.small) }
            Button {
              store.refresh()
            } label: {
              Label(tr("刷新", "Refresh"), systemImage: "arrow.clockwise")
            }.disabled(store.scanning)
          }
          if store.detected.isEmpty && !store.scanning {
            Text(
              tr(
                "暂未找到两个应用共用的快捷键。打开其他应用时会自动更新。",
                "No shared shortcut found. Results update when apps open or quit.")
            ).foregroundStyle(.secondary)
          }
          ForEach(store.detected, id: \.group.id) { d in
            MatchCard(store: store, d: d)
          }
        }
        VStack(alignment: .leading, spacing: 14) {
          Toggle(
            isOn: Binding(
              get: { store.includeSuggestions },
              set: {
                store.includeSuggestions = $0
                store.refresh()
              })
          ) {
            VStack(alignment: .leading, spacing: 4) {
              Text(tr("⌥ Space · AI 应用推荐", "⌥ Space · AI suggestions")).fontWeight(.medium)
              Text(
                tr(
                  "有两款以上支持的 AI 应用时，按此键可直接选择。推荐依据是已安装的应用，未确认其实际绑定。",
                  "With two supported assistants installed, use this shortcut to choose one. Suggestions are based on installation only."
                )
              ).font(.callout).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            }
          }
          Divider()
          Toggle(
            isOn: Binding(
              get: { store.includeMenus },
              set: {
                store.includeMenus = $0
                store.refresh()
              })
          ) {
            VStack(alignment: .leading, spacing: 4) {
              Text(tr("识别运行中应用的菜单快捷键", "Match running apps’ menu shortcuts")).fontWeight(.medium)
              Text(
                tr(
                  "需要辅助功能权限。仅匹配含 ⌃ 或 ⌥ 的部分组合键，选择后激活应用。",
                  "Requires Accessibility. Matches selected Control or Option combinations and activates the chosen app."
                )
              ).font(.callout).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            }
          }
          if store.includeMenus && !store.trusted {
            Button(tr("打开辅助功能设置", "Open Accessibility settings")) {
              NSWorkspace.shared.open(
                URL(
                  string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
              )
            }
          }
        }.toggleStyle(.switch).padding(16).background(
          .quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 17))
        Text(
          tr(
            "自动检查运行中应用公开的快捷键设置。系统未公开的绑定可能无法识别。已自定义的快捷键优先，关闭自动识别不会停用自定义项。",
            "KeyFork checks readable shortcut preferences. Hidden bindings may be missed. Custom shortcuts take priority and remain independent."
          )
        ).foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(28)
    }
  }
}

struct MatchCard: View {
  @ObservedObject var store: Store
  let d: Detected
  var body: some View {
    let saved = store.groups.first { $0.chord == d.group.chord }
    let g = saved ?? d.group
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(g.chord?.title ?? "").font(.system(size: 18, weight: .semibold))
        Text(saved == nil ? g.name : tr("已自定义", "Custom")).foregroundStyle(.secondary)
        Spacer()
        if let saved {
          Button(tr("编辑", "Edit")) { store.selected = saved.id }
        }
        Button(tr("预览", "Preview")) { store.showDetected(d) }.disabled(g.items.isEmpty).buttonStyle(
          .borderedProminent)
      }
      if let msg = store.errors[g.id] {
        Text(msg).foregroundStyle(.orange)
      } else if let saved, !saved.enabled {
        Text(tr("自定义项已停用", "Custom shortcut disabled")).foregroundStyle(.secondary)
      }
      Divider()
      ForEach(Array(g.items.enumerated()), id: \.element.id) { i, t in
        HStack(spacing: 10) {
          Text(String(i + 1)).foregroundStyle(.secondary).frame(width: 16)
          AppIcon(item: t).frame(width: 30, height: 30)
          Text(t.title).lineLimit(1)
          Spacer()
          if saved == nil {
            Text(d.sources[t.bundle] ?? "").font(.caption).foregroundStyle(.secondary)
          }
        }
      }
    }.padding(16).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 18))
  }
}
