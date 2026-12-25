//
//  InputPage.swift
//  Ripple 设置
//
//  Keyboard shortcuts and typing keys: Chinese / English switch, paging, select-character,
//  switcher hotkeys, and punctuation key behavior.
//

import SwiftUI

struct InputPage: View {
  @Environment(SettingsStore.self) private var store

  var body: some View {
    Form {
      switchSection
      pagingSection
      Section {
        Picker("以词定字", selection: Binding(get: { store.selectCharacterKeys?.rawValue ?? "" },
                                         set: { store.setSelectCharacterKeys(PagingKeys(rawValue: $0)) })) {
          ForEach(PagingKeys.allCases) { Text($0.title).tag($0.rawValue) }
          Text("不使用").tag("")
        }
      } footer: {
        Note("打出一个词后按左边的键只上屏它的第一个字，右边的键只上屏最后一个字。")
      }
      Section {
        ForEach(SettingsStore.switcherHotkeys) { hotkey in
          Toggle(hotkey.title, isOn: Binding(get: { store.hotkeys.contains(hotkey.value) }, set: { store.setHotkey(hotkey.value, $0) }))
        }
      } header: {
        Text("方案选单")
      } footer: {
        Note("按这些键打开方案选单：切换输入方案、简繁、全半角等。")
      }
      punctuationSection
    }
    .formStyle(.grouped)
  }

  private var punctuationSection: some View {
    Section {
      Toggle("中文标点下 / 打成「、」", isOn: Binding(get: { store.slashIsIdea }, set: { store.setSlashIsIdea($0) }))
    } header: {
      Text("标点")
    } footer: {
      Note("打开后，中文标点状态下按 / 直接上屏顿号「、」，英文标点状态还是 /。微信输入法也是这样。")
    }
  }

  // MARK: Keys

  @ViewBuilder
  private var switchSection: some View {
    Section {
      ForEach(SwitchKey.allCases) { key in
        Picker(key.title, selection: Binding(get: { store.switchKey(key) }, set: { store.setSwitchKey(key, $0) })) {
          ForEach(key.actions) { Text($0.title).tag($0.value) }
        }
      }
      Toggle("Caps Lock 打开时输入大写字母", isOn: store.binding(store.defaults, "ascii_composer/good_old_caps_lock", default: true))
    } header: {
      Text("中英切换")
    } footer: {
      Note("单独按一下这些键时怎样切换。系统设置里勾选了「使用大写锁定键切换“ABC”输入法」时，Caps Lock 总是用来切换输入法。")
    }
  }

  @ViewBuilder
  private var pagingSection: some View {
    let conflict = store.selectCharacterKeys.map { store.isPaging($0) } ?? false
    Section {
      ForEach(PagingKeys.allCases) { keys in
        Toggle(keys.title, isOn: Binding(get: { store.isPaging(keys) }, set: { store.setPaging(keys, $0) }))
      }
      let scrollMode = store.bool(store.squirrel, "style/scroll_mode/enable") == true
      Toggle("Tab 和 Shift-Tab（卷轴模式）", isOn: store.binding(store.squirrel, "style/scroll_mode/tab_paging", default: true))
        .disabled(!scrollMode)
    } header: {
      Text("翻页")
    } footer: {
      if conflict {
        Label("翻页键和以词定字用了同一对键，以词定字会先起作用。", systemImage: "exclamationmark.triangle")
          .font(.callout)
          .foregroundStyle(.orange)
      } else {
        Note("左边的键上一页，右边的键下一页。Tab 翻页需要在「外观」里打开卷轴模式。")
      }
    }
  }
}
