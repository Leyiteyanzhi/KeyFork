import Core
import SwiftUI

struct SettingsView: View {
  @ObservedObject var store: Store
  var body: some View {
    NavigationSplitView {
      VStack(spacing: 0) {
        List(selection: $store.selected) {
          Label(tr("自动识别", "Auto-detect"), systemImage: "sparkle.magnifyingglass").font(.headline)
            .padding(.vertical, 8).tag(Store.home)
          Section(tr("自定义快捷键", "Custom shortcuts")) {
            ForEach(store.groups) { g in
              HStack(spacing: 10) {
                Image(
                  systemName: store.errors[g.id] != nil
                    ? "exclamationmark.triangle" : "square.stack.3d.up"
                ).font(.title3)
                VStack(alignment: .leading, spacing: 3) {
                  Text(
                    g.name.isEmpty || g.name == "新建分组" || g.name == "New group"
                      ? (g.items.prefix(2).map { $0.name }.joined(separator: " · ").nilIfEmpty
                        ?? tr("未命名", "Untitled")) : g.name
                  ).fontWeight(.medium)
                    .lineLimit(1)
                  Text(g.chord?.title ?? tr("待设置", "Not set")).font(.caption).foregroundStyle(
                    .secondary)
                }
                Spacer()
                if g.enabled && !store.paused && store.errors[g.id] == nil {
                  Circle().fill(.green).frame(width: 7, height: 7)
                }
              }.padding(.vertical, 5).tag(g.id)
            }
          }
        }
        .onChange(of: store.selected) { _, _ in store.stopRecording() }
        HStack {
          Button {
            store.create()
          } label: {
            Label(tr("自定义快捷键", "Custom shortcut"), systemImage: "plus")
          }
          Spacer()
          Button {
            store.confirm = true
          } label: {
            Image(systemName: "trash")
          }.disabled(store.current == nil).help(tr("删除分组", "Delete group"))
        }.buttonStyle(.plain).padding(16)
      }
      .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 285)
    } detail: {
      if store.selected == Store.home {
        DiscoveryView(store: store)
      } else if let g = store.current {
        GroupEditor(store: store, g: g).id(g.id)
      } else {
        ContentUnavailableView {
          Label("KeyFork", systemImage: "arrow.triangle.branch")
        } description: {
          Text(tr("用一个快捷键打开多个应用。", "One shortcut for your favorite apps."))
        } actions: {
          Button(tr("自定义快捷键", "Custom shortcut")) { store.create() }
        }
      }
    }
    .navigationTitle("KeyFork")
    .frame(minWidth: 750, minHeight: 520)
    .alert(tr("删除这个分组？", "Delete this group?"), isPresented: $store.confirm) {
      Button(tr("删除", "Delete"), role: .destructive) {
        store.groups.removeAll { $0.id == store.selected }
        store.selected = Store.home
        store.sync()
      }
      Button(tr("取消", "Cancel"), role: .cancel) {}
    }
  }
}

struct GroupEditor: View {
  @ObservedObject var store: Store
  let g: Core.Group
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        VStack(alignment: .leading, spacing: 6) {
          TextField(
            tr("分组名称", "Group name"),
            text: Binding(
              get: { store.current?.name ?? "" },
              set: { text in
                if let i = store.groups.firstIndex(where: { $0.id == g.id }) {
                  store.groups[i].name = String(text.prefix(48))
                  UserDefaults.standard.set(
                    try? JSONEncoder().encode(store.groups), forKey: "groups")
                }
              })
          ).font(.system(size: 27, weight: .bold)).textFieldStyle(.plain)
          Text(
            tr(
              "按下快捷键，再按数字打开对应的应用或菜单命令。",
              "Press the shortcut, then a number to open an app or run a command.")
          ).foregroundStyle(.secondary)
        }
        VStack(spacing: 12) {
          HStack {
            Label(tr("全局快捷键", "Global shortcut"), systemImage: "keyboard")
            Spacer()
            Button {
              if store.recording {
                store.stopRecording()
              } else {
                store.beginRecording()
              }
            } label: {
              Text(
                store.recording
                  ? tr("按下组合键…", "Press keys…") : g.chord?.title ?? tr("录制快捷键", "Record shortcut")
              ).font(.system(size: 15, weight: .medium)).frame(minWidth: 100)
            }.controlSize(.large)
            Button(tr("手动选择", "Choose manually")) { store.chooseChord() }
          }
          if store.recording {
            HStack {
              Button(tr("使用 ⌥ Space", "Use ⌥ Space")) { store.saveChord(.optionSpace) }
              Spacer()
              Button(tr("取消录制", "Cancel recording")) { store.stopRecording() }
            }
          }
          Divider()
          HStack {
            Label(tr("启用此分组", "Enable group"), systemImage: "power")
            Spacer()
            Toggle(
              isOn: Binding(get: { g.enabled }, set: { value in store.edit { $0.enabled = value } })
            ) {
              Text(tr("启用此分组", "Enable group"))
            }.labelsHidden().toggleStyle(.switch).disabled(
              g.items.isEmpty || g.chord == nil || store.recording)
          }
        }.padding(16).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
        if store.recording || !store.hint.isEmpty || store.errors[g.id] != nil || store.paused {
          Label(
            store.hint.isEmpty
              ? (store.recording
                ? tr("按 Esc 取消录制", "Esc cancels recording")
                : store.errors[g.id] ?? tr("所有分组已暂停", "All groups paused")) : store.hint,
            systemImage: "info.circle"
          ).foregroundStyle(.orange)
        }
        HStack {
          Text(tr("操作", "Actions")).font(.headline)
          Text("\(g.items.count) / 9").foregroundStyle(.secondary).font(.callout)
          Spacer()
          Button {
            store.choose()
          } label: {
            Label(tr("添加应用", "Add apps"), systemImage: "plus")
          }.disabled(g.items.count >= 9)
        }
        VStack(spacing: 0) {
          if g.items.isEmpty {
            Text(tr("请先添加应用，再启用此分组。", "Add an app before enabling this group.")).foregroundStyle(
              .secondary
            ).frame(maxWidth: .infinity).padding(30)
          }
          ForEach(Array(g.items.enumerated()), id: \.element.id) { i, item in
            if i > 0 { Divider().padding(.leading, 55) }
            HStack(spacing: 11) {
              Text(String(i + 1)).font(.system(size: 13, weight: .medium, design: .rounded)).frame(
                width: 23, height: 23
              ).background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
              AppIcon(item: item).frame(width: 34, height: 34)
              VStack(alignment: .leading) {
                Text(item.title).lineLimit(1).fontWeight(.medium)
                if !item.menu.isEmpty { Text(item.name).font(.caption).foregroundStyle(.secondary) }
              }
              Spacer()
              Button {
                store.edit { $0.items.swapAt(i, i - 1) }
              } label: {
                Image(systemName: "chevron.up")
              }.disabled(i == 0).help(tr("上移", "Move up"))
              Button {
                store.edit { $0.items.swapAt(i, i + 1) }
              } label: {
                Image(systemName: "chevron.down")
              }.disabled(i == g.items.count - 1).help(tr("下移", "Move down"))
              Button {
                store.edit { $0.items.remove(at: i) }
              } label: {
                Image(systemName: "minus.circle")
              }.help(tr("移除", "Remove"))
            }.buttonStyle(.borderless).padding(.horizontal, 15).frame(height: 55)
          }
        }.background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
        HStack {
          Button {
            store.scan()
          } label: {
            Label(tr("匹配应用菜单", "Match app menus"), systemImage: "magnifyingglass")
          }.disabled(g.chord == nil || g.items.isEmpty || store.recording)
          Spacer()
          Button {
            store.picker.show(g)
          } label: {
            Label(tr("预览选择器", "Preview picker"), systemImage: "play.fill")
          }.buttonStyle(.borderedProminent).controlSize(.large).disabled(
            g.items.isEmpty || store.recording)
        }
        Text(
          tr(
            "启用后，使用相同组合键的普通全局热键可能暂停响应。可从菜单栏随时暂停 KeyFork。",
            "Enabling can override other shared hotkeys. Pause KeyFork from the menu bar to release them."
          )
        ).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.padding(28)
    }
  }
}

extension String { fileprivate var nilIfEmpty: String? { isEmpty ? nil : self } }
