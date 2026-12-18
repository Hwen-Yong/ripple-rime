import AppKit

enum MenuIcon {
  static let iconPath = "Contents/Resources/rime.pdf"
  static let marker = "Contents/Resources/RippleIconChoice"
  static let identifier = "com.hwen.inputmethod.Ripple"

  enum Problem: LocalizedError {
    case invalidEngine, signature, busy, launch
    var errorDescription: String? {
      switch self {
      case .invalidEngine: "无法确认 Ripple 开发版的位置，请重新构建。"
      case .signature: "图标签名校验失败，未替换原应用。"
      case .busy: "Ripple 引擎正在忙，请稍后重试。"
      case .launch: "Ripple 引擎未能启动，请重新打开开发版。"
      }
    }
  }

  static func sign(_ app: URL, verify: Bool) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    task.arguments = (verify ? ["--verify", "--strict", "--deep"] : ["--force", "--sign", "-"]) + [app.path]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw Problem.signature }
  }

  // Only touch a new copy. Keep the old signed engine available until relaunch succeeds.
  static func prepare(_ engine: URL, in folder: URL, pdf: Data, choice: String) throws -> URL {
    let target = folder.appending(component: "RippleIME.app")
    guard engine.resolvingSymlinksInPath().path == engine.path,
          Bundle(url: engine)?.bundleIdentifier == identifier,
          let provider = CGDataProvider(data: pdf as CFData), let page = CGPDFDocument(provider)?.page(at: 1),
          page.getBoxRect(.mediaBox).size == CGSize(width: 22, height: 16) else { throw Problem.invalidEngine }
    try sign(engine, verify: true)
    try FileManager.default.copyItem(at: engine, to: target)
    let icon = target.appending(path: iconPath)
    let record = target.appending(path: marker)
    guard [icon, record].allSatisfy({ $0.resolvingSymlinksInPath().path == $0.path }) else { throw Problem.invalidEngine }
    try pdf.write(to: icon, options: .atomic)
    try Data(choice.utf8).write(to: record, options: .atomic)
    try sign(target, verify: false)
    try sign(target, verify: true)
    return target
  }

  @MainActor static func apply(_ pdf: Data, choice: String) async throws {
    let engine = Ripple.engine
    let folder = Ripple.root.appending(component: "icon-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    var clean = true
    defer { if clean { try? FileManager.default.removeItem(at: folder) } }
    let staged = try await Task.detached {
      try prepare(engine, in: folder, pdf: pdf, choice: choice)
    }.value
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    guard running.allSatisfy({ $0.bundleURL?.path == engine.path }) else { throw Problem.invalidEngine }
    for app in running {
      guard app.terminate() else { throw Problem.busy }
      for _ in 0..<100 where !app.isTerminated { try await Task.sleep(for: .milliseconds(50)) }
      guard app.isTerminated else { throw Problem.busy }
    }
    func swap() throws {
      guard renamex_np(engine.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
      }
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    var swapped = false
    do {
      try swap()
      swapped = true
      if !running.isEmpty {
        let app = try await NSWorkspace.shared.openApplication(at: engine, configuration: config)
        try await Task.sleep(for: .milliseconds(500))
        guard !app.isTerminated else { throw Problem.launch }
      }
    } catch {
      if swapped {
        clean = false
        try swap()
        clean = true
      }
      if !running.isEmpty { _ = try? await NSWorkspace.shared.openApplication(at: engine, configuration: config) }
      throw error
    }
  }
}
