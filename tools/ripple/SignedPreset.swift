import Foundation
import CryptoKit

enum SignedPreset {
  static let names = ["默认": "default", "微风": "wind", "叶片": "leaf", "键盘": "keyboard"]

  enum Failure: LocalizedError {
    case invalid
    var errorDescription: String? { "图标包与当前引擎不匹配或签名无效，请重新安装同一版本的 Ripple。" }
  }

  static func run(_ path: String, _ arguments: [String]) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = arguments
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw Failure.invalid }
  }

  // Only the identical dictionaries and already-signed libraries are shared.
  // All other files, including the signature and notarization ticket, ship together.
  static func prepare(_ engine: URL, in folder: URL, choice: String, resources: URL) throws -> URL {
    guard let key = names[choice], engine.resolvingSymlinksInPath().path == engine.path else {
      throw Failure.invalid
    }
    let presets = resources.appending(component: "Presets")
    let archive = presets.appending(component: key + ".zip")
    let manifest = try PropertyListDecoder().decode([String: Data].self,
      from: Data(contentsOf: presets.appending(component: "Hashes.plist")))
    let digest = Data(SHA256.hash(data: try Data(contentsOf: archive)))
    guard manifest[key] == digest else { throw Failure.invalid }
    let verify = ["--verify", "--deep", "--strict"]
    try run("/usr/bin/codesign", verify + [engine.path])
    try run("/usr/bin/ditto", ["-x", "-k", archive.path, folder.path])
    let target = folder.appending(component: "RippleIME.app")
    for name in ["Frameworks", "SharedSupport"] {
      let shared = engine.appending(path: "Contents/" + name)
      guard shared.resolvingSymlinksInPath().path == shared.path else { throw Failure.invalid }
      try FileManager.default.copyItem(at: shared, to: target.appending(path: "Contents/" + name))
    }
    try run("/usr/bin/codesign", verify + [target.path])
    guard let info = NSDictionary(contentsOf: target.appending(path: "Contents/Info.plist")),
          info["CFBundleIdentifier"] as? String == "com.hwen.inputmethod.Ripple",
          info["RippleRelease"] as? Bool == true,
          try String(contentsOf: target.appending(path: "Contents/Resources/RippleIconChoice"),
                     encoding: .utf8) == choice else { throw Failure.invalid }
    return target
  }
}
