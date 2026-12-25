import AppKit
import Carbon

// Only install a signed Ripple build. Never select, disable or remove an input source.
@main
struct RippleRegistration {
  static let fm = FileManager.default
  static let id = "com.hwen.inputmethod.Ripple"
  static let name = "RippleIME.app"
  static let root = URL(fileURLWithPath: fm.currentDirectoryPath).appending(path: "build/ripple")
  static let userFolder = fm.homeDirectoryForCurrentUser.appending(path: "Library/Input Methods")

  static func verify(_ app: URL) throws {
    guard app.resolvingSymlinksInPath().path == app.path,
          let bundle = Bundle(url: app), bundle.bundleIdentifier == id,
          bundle.object(forInfoDictionaryKey: "TISInputSourceID") as? String == id,
          bundle.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String == "Ripple_Connection",
          bundle.executableURL?.lastPathComponent == "RippleIME"
    else { throw CocoaError(.fileReadCorruptFile) }
    let check = Process()
    check.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    check.arguments = ["--verify", "--strict", "--deep", app.path]
    try check.run()
    check.waitUntilExit()
    guard check.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
  }

  static func install(from source: URL, into folder: URL) throws {
    let target = folder.appending(component: name)
    guard folder.resolvingSymlinksInPath().path == folder.path else { throw CocoaError(.fileWriteNoPermission) }
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    if source.resolvingSymlinksInPath().path == target.path {
      try verify(target)
      return
    }
    try verify(source)
    // An exclusive rename leaves pre-existing installations and symlinks alone.
    guard renamex_np(source.path, target.path, UInt32(RENAME_EXCL)) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    do {
      try fm.createSymbolicLink(at: source, withDestinationURL: target)
    } catch {
      try fm.moveItem(at: target, to: source)
      throw error
    }
  }

  static func main() {
    do {
      let built = root.appending(component: name)
      let target = userFolder.appending(component: name)
      if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "replace" {
        let stage = URL(fileURLWithPath: CommandLine.arguments[2])
        guard built.resolvingSymlinksInPath().path == target.path,
              stage.deletingLastPathComponent().deletingLastPathComponent().path == root.path,
              stage.lastPathComponent == name else { throw CocoaError(.fileWriteNoPermission) }
        try verify(stage)
        try verify(target)
        guard renamex_np(stage.path, target.path, UInt32(RENAME_SWAP)) == 0 else {
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return
      }
      switch CommandLine.arguments.last {
      case "test":
        let tmp = root.appending(component: "register-test-" + UUID().uuidString)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: tmp) }
        let folder = tmp.appending(path: "Library/Input Methods")
        let copy = tmp.appending(component: name)
        try fm.copyItem(at: built.resolvingSymlinksInPath(), to: copy)
        try install(from: copy, into: folder)
        try install(from: copy, into: folder)
        let another = tmp.appending(path: "other/RippleIME.app")
        try fm.createDirectory(at: another.deletingLastPathComponent(), withIntermediateDirectories: false)
        try fm.copyItem(at: copy.resolvingSymlinksInPath(), to: another)
        do {
          try install(from: another, into: folder)
          fatalError("unexpected overwrite")
        } catch let error as POSIXError where error.code == .EEXIST {}
        print("Ripple installation and collision checks passed")
        return
      case "install":
        guard NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty else {
          throw POSIXError(.EBUSY)
        }
        try install(from: built, into: userFolder)
      case "refresh": break
      default: exit(64)
      }
      guard built.resolvingSymlinksInPath().path == target.path else { throw CocoaError(.fileReadInvalidFileName) }
      try verify(target)
      let status = TISRegisterInputSource(target as CFURL)
      print("TISRegisterInputSource", target.path, status)
      if status != noErr { exit(1) }
    } catch {
      fputs("Ripple: \(error)\n", stderr)
      exit(1)
    }
  }
}
