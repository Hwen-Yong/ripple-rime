import AppKit

@main
enum MakePresets {
  @MainActor static func main() throws {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1])
    for (key, symbol) in [("wind", "wind"), ("leaf", "leaf.fill"), ("keyboard", "keyboard.fill")] {
      try IconImage.symbolPDF(symbol).write(to: folder.appending(component: key + ".pdf"))
    }
  }
}
