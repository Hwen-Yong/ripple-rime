//
//  SchemaSection.swift
//  Ripple 设置
//
//  Compact, drag-reorderable list of enabled input schemas with in-row variant switching
//  and macOS-style +/- controls to add unadded schemas from a categorized picker or remove them.
//

import SwiftUI

struct SchemaSection: View {
  @Environment(SettingsStore.self) private var store
  @State private var selectedSchemaID: String?
  @State private var targetedSchemaID: String?
  @State private var showingAddPopover = false
  @State private var popoverCategory: SchemaCategory?
  @State private var popoverSchemaID: String?

  var body: some View {
    let grouped = store.schemasByCategory
    let enabledIDs = store.enabledSchemas
    let enabledSet = Set(enabledIDs)
    let enabledCategories = Set(enabledIDs.map(SchemaCategory.of))
    let infoByID = Dictionary(
      grouped.values.flatMap { $0 }.map { ($0.id, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    let unaddedByCategory = buildUnadded(from: grouped, excluding: enabledCategories)
    let unaddedCategories = SchemaCategory.allCases.filter { !(unaddedByCategory[$0] ?? []).isEmpty }

    Section {
      ForEach(Array(enabledIDs.enumerated()), id: \.element) { index, schemaID in
        let category = SchemaCategory.of(schemaID)
        let info = infoByID[schemaID] ?? SchemaInfo(
          id: schemaID,
          name: schemaID == "rime_frost" ? "白霜拼音" : (schemaID == "rime_ice" ? "雾凇拼音" : schemaID),
          dependencies: [],
          bundled: false,
          missing: true
        )
        let selectableOptions = (grouped[category] ?? [info]).filter {
          $0.id == schemaID || !enabledSet.contains($0.id)
        }
        let isSelected = selectedSchemaID == schemaID
        let isTargeted = targetedSchemaID == schemaID

        schemaRow(
          schemaID: schemaID,
          category: category,
          info: info,
          selectableOptions: selectableOptions,
          isDefault: index == 0,
          isSelected: isSelected
        )
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .background(
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(rowFill(isSelected: isSelected, isTargeted: isTargeted))
        )
        .overlay(
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .stroke(rowStroke(isSelected: isSelected, isTargeted: isTargeted), lineWidth: isTargeted ? 1.5 : 1)
        )
        .onTapGesture {
          selectedSchemaID = schemaID
        }
        .draggable(schemaID)
        .dropDestination(for: String.self) { items, _ in
          guard let sourceID = items.first, sourceID != schemaID else { return false }
          moveSchema(sourceID, to: schemaID)
          return true
        } isTargeted: { targeted in
          if targeted {
            targetedSchemaID = schemaID
          } else if targetedSchemaID == schemaID {
            targetedSchemaID = nil
          }
        }
      }

      HStack(spacing: 0) {
        Button {
          preparePopover(categories: unaddedCategories, unaddedByCategory: unaddedByCategory)
          showingAddPopover = true
        } label: {
          Image(systemName: "plus")
            .frame(width: 24, height: 20)
        }
        .disabled(unaddedCategories.isEmpty)
        .help(unaddedCategories.isEmpty ? "已添加全部分类方案" : "添加输入方案")
        .popover(isPresented: $showingAddPopover, arrowEdge: .bottom) {
          addSchemaPopover(categories: unaddedCategories, unaddedByCategory: unaddedByCategory)
        }

        Divider().frame(height: 14)

        Button {
          removeSelectedSchema()
        } label: {
          Image(systemName: "minus")
            .frame(width: 24, height: 20)
        }
        .disabled(selectedSchemaID == nil || enabledIDs.count <= 1)
        .help(removeHelpText(count: enabledIDs.count))

        Spacer()
      }
      .buttonStyle(.borderless)
      .padding(.top, 2)
    } header: {
      Text("输入方案")
    } footer: {
      Note(schemaFooter)
    }
    .onChange(of: store.revision) { _, _ in
      if let selected = selectedSchemaID, !store.enabledSchemas.contains(selected) {
        selectedSchemaID = nil
      }
    }
  }

  // MARK: - Row view

  @ViewBuilder
  private func schemaRow(
    schemaID: String,
    category: SchemaCategory,
    info: SchemaInfo,
    selectableOptions: [SchemaInfo],
    isDefault: Bool,
    isSelected: Bool
  ) -> some View {
    HStack(spacing: 10) {
      Image(systemName: "line.3.horizontal")
        .font(.caption.weight(.medium))
        .foregroundStyle(.tertiary)
        .help("拖动调整顺序")

      HStack(spacing: 6) {
        Text(category.title)
          .fontWeight(.medium)
        if isDefault {
          Text("默认")
            .font(.caption2.weight(.medium))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.accentColor.opacity(0.14)))
        }
        if info.missing {
          Text("未安装")
            .font(.caption2.weight(.medium))
            .foregroundStyle(.orange)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(.orange.opacity(0.15)))
        }
      }

      Spacer(minLength: 8)

      if selectableOptions.count > 1 {
        Picker(category.title, selection: Binding(
          get: { schemaID },
          set: { replaceSchema(schemaID, with: $0) }
        )) {
          ForEach(selectableOptions) { item in
            Text(item.name).tag(item.id)
          }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: 190)
      } else {
        Text(info.name)
          .foregroundStyle(isSelected ? .primary : .secondary)
          .lineLimit(1)
      }
    }
  }

  // MARK: - Add schema popover

  @ViewBuilder
  private func addSchemaPopover(
    categories: [SchemaCategory],
    unaddedByCategory: [SchemaCategory: [SchemaInfo]]
  ) -> some View {
    let activeCategory = (popoverCategory.flatMap { categories.contains($0) ? $0 : nil }) ?? categories.first
    let options = activeCategory.flatMap { unaddedByCategory[$0] } ?? []
    let activeSchemaID = (popoverSchemaID.flatMap { id in options.contains(where: { $0.id == id }) ? id : nil }) ?? options.first?.id

    VStack(spacing: 0) {
      HStack {
        Text("添加输入方案")
          .font(.headline)
        Spacer()
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)

      Divider()

      if categories.isEmpty {
        Text("所有分类方案均已添加")
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        HStack(spacing: 0) {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
              ForEach(categories) { cat in
                let selected = cat == activeCategory
                let count = unaddedByCategory[cat]?.count ?? 0
                HStack(spacing: 4) {
                  Text(cat.title)
                    .lineLimit(1)
                  Spacer(minLength: 4)
                  Text("\(count)")
                    .font(.caption)
                    .foregroundStyle(selected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(selected ? .white : .primary)
                .background(
                  RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.accentColor : .clear)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                  popoverCategory = cat
                  popoverSchemaID = unaddedByCategory[cat]?.first?.id
                }
              }
            }
            .padding(6)
          }
          .frame(width: 112)

          Divider()

          ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
              ForEach(options) { item in
                let selected = item.id == activeSchemaID
                HStack(spacing: 6) {
                  Text(item.name)
                    .lineLimit(1)
                  Spacer(minLength: 4)
                  if item.bundled {
                    Text("内置")
                      .font(.caption2)
                      .foregroundStyle(selected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                  }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(selected ? .white : .primary)
                .background(
                  RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.accentColor : .clear)
                )
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                  addSchema(item.id)
                }
                .onTapGesture {
                  popoverSchemaID = item.id
                }
              }
            }
            .padding(6)
          }
          .frame(maxWidth: .infinity)
        }
      }

      Divider()

      HStack {
        Spacer()
        Button("取消") {
          showingAddPopover = false
        }
        .keyboardShortcut(.cancelAction)
        Button("添加") {
          if let id = activeSchemaID {
            addSchema(id)
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(activeSchemaID == nil)
        .keyboardShortcut(.defaultAction)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
    }
    .frame(width: 360, height: 270)
  }

  // MARK: - Actions & helpers

  private func buildUnadded(
    from grouped: [SchemaCategory: [SchemaInfo]],
    excluding enabledCategories: Set<SchemaCategory>
  ) -> [SchemaCategory: [SchemaInfo]] {
    var result = [SchemaCategory: [SchemaInfo]]()
    for (cat, list) in grouped where !enabledCategories.contains(cat) && !list.isEmpty {
      result[cat] = list
    }
    return result
  }

  private func preparePopover(
    categories: [SchemaCategory],
    unaddedByCategory: [SchemaCategory: [SchemaInfo]]
  ) {
    let preferred = popoverCategory.flatMap { categories.contains($0) ? $0 : nil } ?? categories.first
    popoverCategory = preferred
    popoverSchemaID = preferred.flatMap { unaddedByCategory[$0]?.first?.id }
  }

  private func addSchema(_ id: String) {
    let category = SchemaCategory.of(id)
    var enabled = store.enabledSchemas
    if let existingIndex = enabled.firstIndex(where: { SchemaCategory.of($0) == category }) {
      enabled.removeAll { SchemaCategory.of($0) == category }
      enabled.insert(id, at: min(existingIndex, enabled.count))
    } else {
      enabled.append(id)
    }
    store.setEnabledSchemas(enabled)
    selectedSchemaID = id
    showingAddPopover = false
  }

  private func removeSelectedSchema() {
    guard let id = selectedSchemaID else { return }
    var enabled = store.enabledSchemas
    guard enabled.count > 1, let index = enabled.firstIndex(of: id) else { return }
    enabled.remove(at: index)
    store.setEnabledSchemas(enabled)
    selectedSchemaID = enabled.isEmpty ? nil : enabled[min(index, enabled.count - 1)]
  }

  private func replaceSchema(_ oldID: String, with newID: String) {
    guard oldID != newID else { return }
    var enabled = store.enabledSchemas
    guard let index = enabled.firstIndex(of: oldID), !enabled.contains(newID) else { return }
    enabled[index] = newID
    store.setEnabledSchemas(enabled)
    if selectedSchemaID == oldID {
      selectedSchemaID = newID
    }
  }

  private func moveSchema(_ sourceID: String, to targetID: String) {
    var enabled = store.enabledSchemas
    guard let fromIndex = enabled.firstIndex(of: sourceID),
          let toIndex = enabled.firstIndex(of: targetID),
          fromIndex != toIndex else { return }
    withAnimation(.easeInOut(duration: 0.15)) {
      let item = enabled.remove(at: fromIndex)
      enabled.insert(item, at: toIndex)
      store.setEnabledSchemas(enabled)
    }
  }

  private func rowFill(isSelected: Bool, isTargeted: Bool) -> Color {
    if isTargeted { return Color.accentColor.opacity(0.14) }
    if isSelected { return Color.accentColor.opacity(0.10) }
    return .clear
  }

  private func rowStroke(isSelected: Bool, isTargeted: Bool) -> Color {
    if isTargeted { return Color.accentColor.opacity(0.6) }
    if isSelected { return Color.accentColor.opacity(0.35) }
    return .clear
  }

  private func removeHelpText(count: Int) -> String {
    if count <= 1 { return "至少保留一个输入方案" }
    if selectedSchemaID == nil { return "先点击上方方案以选中" }
    return "移除选中的方案"
  }

  private var schemaFooter: String {
    var text = ""
    if !store.missingSchemas.isEmpty {
      text = "标着「未安装」的方案找不到方案文件，当前无法使用"
      text += store.typesOnlyEnglish ? "；现在启用的方案都用不了，只能打英文。" : "。"
    }
    return text + "点击「+」添加方案，选中某一行后点击「−」移除；拖动左侧 ≡ 调整顺序，排在最前的为默认方案。打字时按 F4 切换方案。"
  }
}
