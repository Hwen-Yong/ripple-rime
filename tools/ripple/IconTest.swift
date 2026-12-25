import AppKit

@main
struct IconTest {
  @MainActor static func main() async throws {
    let fm = FileManager.default
    let base = Ripple.root
    let defaultURL = base.appending(path: "Ripple 设置.app/Contents/Resources/DefaultRime.pdf")
    let original = try Data(contentsOf: defaultURL)
    let tmp = base.appending(component: "test-icons-" + UUID().uuidString)
    try fm.createDirectory(at: tmp, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: tmp) }
    for symbol in ["wind", "leaf.fill", "keyboard.fill"] {
      let data = try IconImage.symbolPDF(symbol)
      guard NSImage(data: data)?.size == NSSize(width: 22, height: 16) else { fatalError(symbol) }
    }
    let source = try IconImage.load(defaultURL, pixels: 256)
    let png = tmp.appending(component: "test.png")
    try NSBitmapImageRep(cgImage: source).representation(using: .png, properties: [:])!.write(to: png)
    let data = try IconImage.menuPDF(IconImage.load(png, pixels: 256))
    _ = try IconImage.menuPDF(IconImage.load(Ripple.engine.appending(path: "Contents/Resources/Ripple.icns"), pixels: 256))
    try Data("invalid".utf8).write(to: png)
    guard (try? IconImage.load(png, pixels: 256)) == nil else { fatalError("invalid image") }
    let copy = try MenuIcon.prepare(Ripple.engine, in: tmp, pdf: data, choice: "自定义")
    let next = tmp.appending(component: "restore")
    try fm.createDirectory(at: next, withIntermediateDirectories: false)
    let restored = try MenuIcon.prepare(copy, in: next, pdf: original, choice: "默认")
    guard try Data(contentsOf: restored.appending(path: MenuIcon.iconPath)) == original,
          try Data(contentsOf: copy.appending(path: MenuIcon.iconPath)) == data else { fatalError("round trip") }
    for (app, expected) in [(copy, data), (restored, original)] {
      let name = MenuIcon.resourceName(expected)
      let file = app.appending(path: "Contents/Resources/" + name)
      let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: app.appending(path: "Contents/Info.plist")), format: nil) as! [String: Any]
      let component = info["ComponentInputModeDict"] as! [String: Any]
      let modes = component["tsInputModeListKey"] as! [String: [String: Any]]
      guard try Data(contentsOf: file) == expected, modes.count == 2 else { fatalError("icon data") }
      for mode in modes.values {
        for key in ["tsInputModeMenuIconFileKey", "tsInputModeAlternateMenuIconFileKey", "tsInputModePaletteIconFileKey"] {
          precondition(mode[key] as? String == name)
        }
      }
    }
    precondition(MenuIcon.resourceName(original) != MenuIcon.resourceName(data))
    print("PASS: 3 presets, PNG/PDF/ICNS, invalid input, signed replacement and restore")
  }
}
