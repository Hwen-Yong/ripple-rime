// 白霜拼音设置，兼容从 Rime 迁移的雾凇方案。

import SwiftUI

struct IcePage: View {
  @Environment(SettingsStore.self) private var store

  var body: some View {
    Form {
      SchemaSection()
      if let main = store.mainIceSchema {
        let mainSwitches = store.switches(of: main)
        let activeAlgebra = Set(store.strings(store.schema(main), "speller/algebra"))
        if !store.auxCapableSchemas.isEmpty {
          auxCodeSection(mainSwitches: mainSwitches)
        }
        GrammarModelSection()
        Section {
          ForEach(mainSwitches.filter { $0.name != "chaifen" }) { item in
            Picker(item.title, selection: Binding(get: { item.reset ?? 0 }, set: { store.setSwitchDefault(item.name, $0) })) {
              Text(item.options[0]).tag(0)
              Text(item.options[1]).tag(1)
            }
            .pickerStyle(.segmented)
          }
        } header: {
          Text("新输入框的默认状态")
        } footer: {
          Note("每切到一个新的输入框时从这个状态开始。打字时可以临时切换：Control-Shift-3 中英标点，Control-Shift-4 简繁，或按 F4 打开方案选单。")
        }
        Section {
          ForEach(SettingsStore.fuzzyRules) { rule in
            Toggle(rule.title, isOn: Binding(get: { rule.rules.allSatisfy(activeAlgebra.contains) }, set: { store.setFuzzy(rule, $0) }))
          }
        } header: {
          Text("模糊音")
        } footer: {
          Note("分不清这些音时打开，两种拼法都能打出字。开得越多，重码越多。对\(schemaNames)生效。")
        }
      }
    }
    .formStyle(.grouped)
  }

  @ViewBuilder
  private func auxCodeSection(mainSwitches: [SchemaSwitch]) -> some View {
    let chaifenSwitch = mainSwitches.first { $0.name == "chaifen" }
    let hasChaifen = chaifenSwitch != nil
    let scheme = store.auxCodeScheme
    Section {
      Toggle("启用辅助码筛选（反引号 `）", isOn: Binding(
        get: { store.auxCodeEnabled },
        set: { store.setAuxCodeEnabled($0) }
      ))
      Picker("辅助码方案", selection: Binding(
        get: { store.auxCodeScheme },
        set: { store.setAuxCodeScheme($0) }
      )) {
        ForEach(AuxCodeScheme.allCases) { item in
          Text(item.title).tag(item)
        }
      }
      .disabled(!store.auxCodeEnabled)
      if hasChaifen {
        Toggle("候选栏显示拆字提示", isOn: Binding(
          get: { scheme.supportsChaifenHint && (chaifenSwitch?.reset ?? 0) == 1 },
          set: { store.setSwitchDefault("chaifen", $0 ? 1 : 0) }
        ))
        .disabled(!store.auxCodeEnabled || !scheme.supportsChaifenHint)
      }
    } header: {
      Text("辅助码")
    } footer: {
      Note(auxFooter(scheme: scheme, hasChaifen: hasChaifen))
    }
  }

  private func auxFooter(scheme: AuxCodeScheme, hasChaifen: Bool) -> String {
    var text = "当前使用\(scheme.title)：输入拼音后按反引号 ` 加辅码可筛选单字或整句（如 \(scheme.example)），连按两次 `` 进入逐字辅筛。对\(auxSchemaNames)生效。"
    if hasChaifen && !scheme.supportsChaifenHint {
      text += "候选栏拆字提示仅适用于墨奇辅助码。"
    }
    return text
  }

  private var auxSchemaNames: String {
    let names = Dictionary(store.schemas.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    return store.auxCapableSchemas.map { "「\(names[$0] ?? $0)」" }.joined(separator: "、")
  }

  private var schemaNames: String {
    let names = Dictionary(store.schemas.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    return store.iceSchemas.map { "「\(names[$0] ?? $0)」" }.joined(separator: "、")
  }
}
