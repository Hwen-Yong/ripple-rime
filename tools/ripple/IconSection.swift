import SwiftUI
import UniformTypeIdentifiers

struct IconSection: View {
  @Environment(SettingsStore.self) private var store
  @State private var current = "默认"
  @State private var selected = "默认"
  @State private var pdf: Data?
  @State private var pending = false
  @State private var saving = false
  @State private var problem: String?
  private let choices = ["默认", "微风", "叶片", "键盘", "自定义"]
  private let symbols = ["微风": "wind", "叶片": "leaf.fill", "键盘": "keyboard.fill"]

  var body: some View {
    Section {
      HStack {
        Text("RIME 图标")
        Spacer()
        Picker("图标样式", selection: Binding(get: { selected }, set: choose)) {
          ForEach(choices, id: \.self) { Text($0).tag($0) }
        }.labelsHidden().fixedSize()
        Button("选择文件…") { choose("自定义") }
      }
      HStack(spacing: 8) {
        if let pdf, let icon = NSImage(data: pdf) {
          ForEach([false, true], id: \.self) { dark in
            Image(nsImage: icon).renderingMode(.template).resizable().scaledToFit()
              .frame(width: 22, height: 16).foregroundStyle(dark ? Color.white : Color.black)
              .frame(width: 58, height: 30)
              .background(dark ? Color(white: 0.18) : Color(white: 0.94), in: RoundedRectangle(cornerRadius: 7))
              .overlay(RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.18)))
              .accessibilityLabel(dark ? "深色预览" : "浅色预览")
          }
        }
        Text(pending ? "待应用" : "已使用 · " + current).foregroundStyle(.secondary).font(.callout)
        Spacer()
        if saving { ProgressView().controlSize(.small) }
        if pending { Button("取消") { readCurrent() } }
        Button("恢复默认") { choose("默认") }.disabled(selected == "默认")
        Button("应用图标") { apply() }.buttonStyle(.borderedProminent)
          .disabled(!pending || store.deployer.state == .deploying || store.hasUnsavedChanges)
      }
      if let problem { Text(problem).foregroundStyle(.red).font(.callout) }
    } header: {
      Text("菜单栏输入源")
    } footer: {
      Note("支持透明背景的 PNG、PDF 和 ICNS，最大 10 MB。应用时仅重启 Ripple 引擎。当前开发版未注册为系统输入源，可在这里预览。")
    }
    .disabled(saving)
    .onAppear { readCurrent() }
  }

  private func readCurrent() {
    do {
      let url = Ripple.engine.appending(path: MenuIcon.marker)
      let name = try? String(contentsOf: url, encoding: .utf8)
      current = name ?? "默认"
      selected = current
      pdf = try Data(contentsOf: Ripple.engine.appending(path: MenuIcon.iconPath))
      pending = false
      problem = nil
    } catch { problem = error.localizedDescription }
  }

  private func choose(_ choice: String) {
    do {
      let data: Data
      if choice == "默认" {
        guard let url = Bundle.main.url(forResource: "DefaultRime", withExtension: "pdf") else { throw IconImage.Failure.unreadable }
        data = try Data(contentsOf: url)
      } else if let symbol = symbols[choice] {
        data = try IconImage.symbolPDF(symbol)
      } else {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .pdf, .icns]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        data = try IconImage.menuPDF(IconImage.load(url, pixels: 256))
      }
      pdf = data
      selected = choice
      pending = selected != current || choice == "自定义"
      problem = nil
    } catch { problem = error.localizedDescription }
  }

  private func apply() {
    guard let pdf else { return }
    saving = true
    Task { @MainActor in
      defer { saving = false }
      do {
        try await MenuIcon.apply(pdf, choice: selected)
        readCurrent()
      } catch { problem = error.localizedDescription }
    }
  }
}
