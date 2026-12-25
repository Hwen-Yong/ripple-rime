import Foundation
import CryptoKit

@main
enum InstallerTest {
  static func main() throws {
    let home = URL(fileURLWithPath: CommandLine.arguments[1])
    let resources = URL(fileURLWithPath: CommandLine.arguments[2])
    let installer = OfflineInstaller(home: home, resources: resources)
    let fm = FileManager.default
    let idle: (String) -> Void = { _ in }
    func install() throws {
      try installer.install(checkIdle: idle, register: { precondition($0 == installer.engine) })
    }
    try fm.createDirectory(at: home, withIntermediateDirectories: true)
    try fm.createDirectory(at: installer.engine, withIntermediateDirectories: true)
    do { try install(); fatalError("collision") } catch is InstallationError {}
    try fm.removeItem(at: installer.engine)
    do {
      try installer.install(checkIdle: idle, register: { _ in throw POSIXError(.EIO) })
      fatalError("registration failure ignored")
    } catch let e as POSIXError where e.code == .EIO {}
    for url in [installer.settings, installer.engine, installer.data] {
      precondition(!fm.fileExists(atPath: url.path))
    }
    try install()
    let assets = installer.settings.appending(path: "Contents/Resources")
    let appIcon = "Contents/Resources/Ripple.icns"
    let original = try Data(contentsOf: installer.engine.appending(path: appIcon))
    var seen = Set<String>()
    for choice in ["微风", "叶片", "键盘", "默认", "键盘"] {
      let temp = home.appending(component: UUID().uuidString)
      try fm.createDirectory(at: temp, withIntermediateDirectories: false)
      defer { try? fm.removeItem(at: temp) }
      let target = try SignedPreset.prepare(installer.engine, in: temp, choice: choice, resources: assets)
      let icon = try Data(contentsOf: target.appending(path: appIcon))
      let pdf = try Data(contentsOf: assets.appending(path: "Presets/" + SignedPreset.names[choice]! + ".pdf"))
      let hash = SHA256.hash(data: pdf).prefix(10).map { String(format: "%02x", $0) }.joined()
      let file = "RippleMenu-" + hash + ".pdf"
      let displayed = try Data(contentsOf: target.appending(path: "Contents/Resources/" + file))
      let info = NSDictionary(contentsOf: target.appending(path: "Contents/Info.plist"))!
      let component = info["ComponentInputModeDict"] as! NSDictionary
      let modes = component["tsInputModeListKey"] as! [String: [String: Any]]
      precondition(icon == original && displayed == pdf && info["CFBundleIconFile"] as? String == "Ripple.icns")
      precondition(Set(modes.keys) == ["com.hwen.inputmethod.Ripple.Hans", "com.hwen.inputmethod.Ripple.Hant"])
      for mode in modes.values {
        for key in ["tsInputModeMenuIconFileKey", "tsInputModeAlternateMenuIconFileKey", "tsInputModePaletteIconFileKey"] {
          precondition(mode[key] as? String == file)
        }
      }
      seen.insert(file)
      precondition(renamex_np(target.path, installer.engine.path, UInt32(RENAME_SWAP)) == 0)
      try installer.validate(installer.engine, id: "com.hwen.inputmethod.Ripple")
    }
    precondition(seen.count == 4)
    print("PASS: 4 signed icons, Hans/Hant, restore, unchanged application artwork")
    let config = installer.data.appending(component: "default.custom.yaml")
    let customized = try Data(contentsOf: config) + Data("\n# keep\n".utf8)
    try customized.write(to: config)
    let db = installer.data.appending(component: "test.userdb")
    try fm.createDirectory(at: db, withIntermediateDirectories: false)
    try install()
    let saved = try String(contentsOf: installer.engine.appending(path: "Contents/Resources/RippleIconChoice"), encoding: .utf8)
    precondition(saved == "键盘")
    let result = try Data(contentsOf: config)
    precondition(result == customized && fm.fileExists(atPath: db.path))
    print("Installer isolation, collision, rollback and upgrade passed")
  }
}
