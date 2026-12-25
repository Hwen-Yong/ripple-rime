//
//  GrammarModelSection.swift
//  Ripple 设置
//
//  Optional octagram grammar model (wanxiang-lts-zh-hans.gram): download, local import, toggle,
//  and removal on the White Frost settings page.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct GrammarModelSection: View {
  @Environment(SettingsStore.self) private var store
  @State private var confirmsRemove = false

  var body: some View {
    let installer = store.grammarInstaller
    Section {
      if store.grammarModelInstalled {
        Toggle("启用整句语法模型", isOn: Binding(
          get: { store.grammarModelEnabled },
          set: { store.setGrammarModelEnabled($0) }
        ))
        .disabled(installer.isRunning)
      } else if store.grammarModelMissingFile {
        HStack(spacing: 8) {
          Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
          Text("已启用语法模型，但本地缺少 \(SettingsStore.grammarModelFilename)。")
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
          Button("关闭配置") { store.setGrammarModelEnabled(false) }
            .disabled(installer.isRunning)
        }
      }

      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 2) {
            Text(statusTitle)
            if let detail = statusDetail {
              Text(detail)
                .font(.callout)
                .foregroundStyle(isFailure ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          Spacer()
          actionButtons
        }

        if case .downloading(let received, let total) = installer.phase {
          if total > 0 {
            ProgressView(value: min(1, Double(received) / Double(total)))
          } else {
            ProgressView().progressViewStyle(.linear)
          }
        }
      }
      .padding(.vertical, 2)
    } header: {
      Text("整句语法模型")
    } footer: {
      Note("可选加载万象 LMDG 简体语法模型（\(SettingsStore.grammarModelFilename)，约 384 MB），结合 librime-octagram 显著提升长句和上下文选词准确度；不启用时使用白霜内置轻量词频。对\(schemaNames)生效。")
    }
    .confirmationDialog("要删除本地语法模型吗？", isPresented: $confirmsRemove, titleVisibility: .visible) {
      Button("删除并释放空间", role: .destructive) {
        Task { await store.removeGrammarModel() }
      }
      Button("取消", role: .cancel) {}
    } message: {
      let size = store.grammarModelSize.map { "（\(GrammarModelInstaller.formatBytes($0))）" } ?? ""
      Text("会关闭语法模型配置并删除 \(SettingsStore.grammarModelFilename)\(size)，之后随时可以重新下载或导入。")
    }
  }

  @ViewBuilder
  private var actionButtons: some View {
    let installer = store.grammarInstaller
    if installer.canCancel {
      Button("取消") { installer.cancel() }
    } else if installer.isRunning {
      ProgressView().controlSize(.small)
    } else if store.grammarModelInstalled {
      Button("从本地导入…") { pickLocalModel() }
      Button("更新模型") { Task { await store.downloadAndEnableGrammarModel() } }
      Button("删除", role: .destructive) { confirmsRemove = true }
    } else {
      Button("从本地导入…") { pickLocalModel() }
      Button(downloadButtonTitle) { Task { await store.downloadAndEnableGrammarModel() } }
        .buttonStyle(.borderedProminent)
    }
  }

  private var downloadButtonTitle: String {
    let installer = store.grammarInstaller
    if installer.hasResumeData { return "继续下载" }
    if case .failed = installer.phase { return "重试" }
    return "下载并启用"
  }

  private var isFailure: Bool {
    if case .failed = store.grammarInstaller.phase { return true }
    return false
  }

  private var statusTitle: String {
    switch store.grammarInstaller.phase {
    case .downloading(let received, let total):
      if total > 0 {
        let percent = Int((Double(received) / Double(total) * 100).rounded())
        return "正在下载模型… \(percent)%"
      }
      return "正在连接下载…"
    case .installing:
      return "正在写入模型文件…"
    case .finished:
      return store.grammarInstaller.summary ?? "语法模型已就绪"
    case .failed:
      return "模型未能就绪"
    case .cancelled:
      return store.grammarInstaller.hasResumeData ? "已暂停下载" : "已取消下载"
    case .idle:
      if let size = store.grammarModelSize {
        return "已安装：\(SettingsStore.grammarModelFilename)（\(GrammarModelInstaller.formatBytes(size))）"
      }
      return "尚未下载语法模型"
    }
  }

  private var statusDetail: String? {
    switch store.grammarInstaller.phase {
    case .downloading(let received, let total):
      if total > 0 {
        return "\(GrammarModelInstaller.formatBytes(received)) / \(GrammarModelInstaller.formatBytes(total))"
      }
      return "从 GitHub 下载 \(SettingsStore.grammarModelFilename)（约 384 MB），自动跟随系统代理"
    case .installing:
      return "校验并复制到配置目录，请稍候"
    case .failed(let message):
      return message
    case .cancelled:
      return store.grammarInstaller.hasResumeData ? "点「继续下载」可从断点继续，或选择本地 .gram 文件导入。" : nil
    case .finished:
      return deployStatus
    case .idle:
      if store.grammarModelInstalled {
        return store.grammarModelEnabled ? "已开启，长句与上下文预测生效中。" : "已关闭，随时可打开上方开关重新启用。"
      }
      return "可点击自动下载（约 384 MB），或导入已下载的 .gram 文件。"
    }
  }

  private var deployStatus: String? {
    guard let finished = store.grammarInstaller.finishedAt else { return nil }
    switch store.deployer.state {
    case .deploying: return "正在重新部署以加载语法模型…"
    case .succeeded(let date) where date >= finished: return "已生效，可以打字体验整句预测。"
    case .failed(let date) where date >= finished: return "部署失败，详情见右上角的部署状态。"
    case .noAnswer: return "输入法没有回应：在菜单栏切换一次输入法即可生效。"
    default: return store.deploysAfterSaving ? "等待部署…" : nil
    }
  }

  private var schemaNames: String {
    let names = Dictionary(store.schemas.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    return store.iceSchemas.map { "「\(names[$0] ?? $0)」" }.joined(separator: "、")
  }

  private func pickLocalModel() {
    let panel = NSOpenPanel()
    panel.title = "选择语法模型文件（.gram）"
    panel.prompt = "导入"
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    if let gramType = UTType(filenameExtension: "gram") {
      panel.allowedContentTypes = [gramType, .data]
    }
    guard panel.runModal() == .OK, let url = panel.url else { return }
    Task { await store.importGrammarModel(from: url) }
  }
}
