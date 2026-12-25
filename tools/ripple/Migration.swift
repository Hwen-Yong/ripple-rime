import Foundation

/// Only called after an explicit import. Never opens the source with librime.
enum RimeMigration {
  struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }
  private static let fm = FileManager.default
  private static func checked(_ url: URL) throws {
    let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
    guard values.isSymbolicLink != true, values.isDirectory == true || values.isRegularFile == true else {
      throw Failure("无法安全复制链接或特殊文件：\(url.lastPathComponent)")
    }
  }

  private static func children(_ dir: URL) throws -> [URL] {
    try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
  }

  // LevelDB uses an exclusive POSIX record lock. A read lock on the existing
  // file prevents a writer opening the database while its files are copied.
  private static func lockDatabase(_ directory: URL) throws -> FileHandle? {
    let url = directory.appending(component: "LOCK")
    guard fm.fileExists(atPath: url.path) else { return nil }
    try checked(url)
    let handle = try FileHandle(forReadingFrom: url)
    var lock = flock(l_start: 0, l_len: 0, l_pid: 0, l_type: Int16(F_RDLCK), l_whence: Int16(SEEK_SET))
    guard fcntl(handle.fileDescriptor, F_SETLK, &lock) == 0 else {
      throw Failure("词库 \(directory.lastPathComponent) 正在使用。请先退出原输入法，或选择离线备份。")
    }
    return handle
  }

  private static func copy(_ source: URL, to target: URL, importing: Bool = false) throws {
    try checked(source)
    let directory = try source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
    let database = directory && source.pathExtension.lowercased() == "userdb"
    let lock = database ? try lockDatabase(source) : nil
    defer { try? lock?.close() }
    // Only the private staging copy can be overwritten. Replace LevelDB as a unit.
    if fm.fileExists(atPath: target.path) {
      try checked(target)
      let wasDirectory = try target.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
      if database || !directory || !wasDirectory { try fm.removeItem(at: target) }
    }
    if directory {
      try fm.createDirectory(at: target, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      let files = try children(source)
      if database && !files.contains(where: { $0.lastPathComponent == "CURRENT" }) {
        throw Failure("词库不完整：\(source.lastPathComponent)")
      }
      for file in files {
        // Opening and closing LOCK again would release the process's POSIX lock.
        if database && file.lastPathComponent == "LOCK" { continue }
        if importing && !database && !isResource(file) { continue }
        try copy(file, to: target.appending(component: file.lastPathComponent), importing: importing && !database)
      }
    } else {
      try fm.copyItem(at: source, to: target)
      guard fm.contentsEqual(atPath: source.path, andPath: target.path) else {
        throw Failure("复制校验失败：\(source.lastPathComponent)")
      }
    }
  }

  static func swap(_ data: URL, _ backup: URL) throws {
    guard renamex_np(data.path, backup.path, UInt32(RENAME_SWAP)) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }

  private static func isResource(_ url: URL) -> Bool {
    let name = url.lastPathComponent.lowercased()
    if name.hasPrefix(".") || ["build", "sync", "installation.yaml", "logs", "cache", "backups"].contains(name) { return false }
    if name.hasSuffix(".userdb") { return false }
    if url.hasDirectoryPath { return true }
    return ["yaml", "txt", "lua", "gram", "json", "ocd2", "bin", "ocd", "csv", "tsv"].contains(url.pathExtension.lowercased())
  }

  // Walk the bundle, not the profile. Never prune user-only files or learning data.
  private static func removeBundledCopies(in staged: URL, shared: URL) throws {
    func visit(_ folder: URL, _ destination: URL) throws {
      for item in try children(folder) {
        let name = item.lastPathComponent
        guard !name.hasPrefix("."), !name.hasSuffix(".custom.yaml"), !name.hasSuffix(".userdb"),
              !["custom_phrase.txt", "installation.yaml", "user.yaml", "sync", "build"].contains(name) else { continue }
        let local = destination.appending(component: name)
        guard fm.fileExists(atPath: local.path) else { continue }
        try checked(item)
        try checked(local)
        if item.hasDirectoryPath {
          guard try local.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { continue }
          try visit(item, local)
          if try children(local).isEmpty { try fm.removeItem(at: local) }
        } else if fm.contentsEqual(atPath: item.path, andPath: local.path) {
          try fm.removeItem(at: local)
        }
      }
    }
    try visit(shared, staged)
    // The packaged script adds a shared-data fallback to the upstream original.
    let original = shared.deletingLastPathComponent().appending(path: "Resources/OriginalCorrector.txt")
    let local = staged.appending(path: "lua/corrector.lua")
    if fm.fileExists(atPath: original.path), fm.contentsEqual(atPath: original.path, andPath: local.path) {
      try fm.removeItem(at: local)
    }
  }

  static func resetCache(_ cache: URL) throws {
    guard cache.lastPathComponent == "build" || cache.lastPathComponent == "RimeBuild",
          cache.resolvingSymlinksInPath().path == cache.path else { throw Failure("无效的编译缓存路径") }
    if fm.fileExists(atPath: cache.path) { try fm.removeItem(at: cache) }
    try fm.createDirectory(at: cache, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }

  static func migrate(from source: URL?, to data: URL, backups: URL, dictionaries: Bool,
                      shared: URL? = nil, cache: URL? = nil,
                      beforeSwap: () throws -> Void = {}) throws -> URL {
    let paths = [source, data, backups, shared, cache].compactMap { $0 }.map { $0.standardizedFileURL.path }
    for (index, path) in paths.enumerated() {
      guard URL(fileURLWithPath: path).resolvingSymlinksInPath().path == path else {
        throw Failure("请选择真实目录，不能使用符号链接。")
      }
      for other in paths.dropFirst(index + 1) {
        guard path != other, !path.hasPrefix(other + "/"), !other.hasPrefix(path + "/") else {
          throw Failure("来源、目标和备份目录不能相同或相互包含。")
        }
      }
    }
    let items = try (source.map(children) ?? []).filter { url in
      if url.pathExtension.lowercased() == "userdb" { return dictionaries }
      return isResource(url)
    }
    guard source == nil || items.contains(where: { url in
      let name = url.lastPathComponent.lowercased()
      return ["custom_phrase.txt", "default.yaml", "squirrel.yaml", "user.yaml", "rime.lua"].contains(name)
        || [".custom.yaml", ".schema.yaml", ".dict.yaml", ".userdb"].contains(where: name.hasSuffix)
    }) else {
      throw Failure("没有找到可导入的 Rime 配置或词库。请选择包含配置文件的目录。")
    }
    try fm.createDirectory(at: backups, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let staged = backups.appending(component: "Ripple-" + UUID().uuidString)
    do {
      try fm.createDirectory(at: staged, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
      for file in try children(data) where file.lastPathComponent != "build" {
        try copy(file, to: staged.appending(component: file.lastPathComponent))
      }
      for file in items {
        try copy(file, to: staged.appending(component: file.lastPathComponent), importing: true)
      }
      if let shared { try removeBundledCopies(in: staged, shared: shared) }
      try beforeSwap()
      if let cache { try resetCache(cache) }
      try swap(data, staged)
      return staged  // The old tree, including its build directory.
    } catch {
      try? fm.removeItem(at: staged)
      throw error
    }
  }
}
