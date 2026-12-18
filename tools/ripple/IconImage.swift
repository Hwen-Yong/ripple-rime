import AppKit
import ImageIO

enum IconImage {
  enum Failure: LocalizedError {
    case unreadable, tooLarge, invalid
    var errorDescription: String? {
      switch self {
      case .unreadable: "无法读取图标，请选择有效的 PNG、PDF 或 ICNS 文件。"
      case .tooLarge: "图标文件不能超过 10 MB。"
      case .invalid: "图标没有可显示的内容，请重新选择。"
      }
    }
  }

  // Decode once and keep a self-contained copy. Never depend on the original path.
  static func load(_ url: URL, pixels: Int) throws -> CGImage {
    guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw Failure.unreadable }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    let limit = 10 * 1024 * 1024
    guard let data = try file.read(upToCount: limit + 1), !data.isEmpty else { throw Failure.unreadable }
    guard data.count <= limit else { throw Failure.tooLarge }
    if url.pathExtension.lowercased() == "pdf" {
      guard let provider = CGDataProvider(data: data as CFData), let doc = CGPDFDocument(provider),
            let page = doc.page(at: 1) else { throw Failure.unreadable }
      let box = page.getBoxRect(.cropBox)
      guard !box.isEmpty, box.width.isFinite, box.height.isFinite else { throw Failure.invalid }
      let scale = CGFloat(pixels) / max(box.width, box.height)
      let w = max(1, Int((box.width * scale).rounded()))
      let h = max(1, Int((box.height * scale).rounded()))
      guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { throw Failure.invalid }
      ctx.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(x: 0, y: 0, width: w, height: h),
                                                rotate: 0, preserveAspectRatio: true))
      ctx.drawPDFPage(page)
      guard let image = ctx.makeImage() else { throw Failure.invalid }
      return image
    }
    let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                    kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceThumbnailMaxPixelSize: pixels]
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw Failure.unreadable }
    return image
  }
}

extension IconImage {
  // Rime's menu icon is a 22 × 16 pt template. Normalize imported artwork to black + alpha.
  static func menuPDF(_ image: CGImage) throws -> Data {
    let w = 176, h = 128
    let scale = min(CGFloat(w) / CGFloat(image.width), CGFloat(h) / CGFloat(image.height))
    let width = CGFloat(image.width) * scale, height = CGFloat(image.height) * scale
    let rect = CGRect(x: (CGFloat(w) - width) / 2, y: (CGFloat(h) - height) / 2, width: width, height: height)
    guard let bitmap = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let bytes = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { throw Failure.invalid }
    bitmap.interpolationQuality = .high
    bitmap.draw(image, in: rect)
    var visible = false
    for i in stride(from: 0, to: w*h*4, by: 4) {
      visible = visible || bytes[i+3] > 8
      bytes[i] = 0
      bytes[i+1] = 0
      bytes[i+2] = 0
    }
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 22, height: 16)
    guard visible, let normalized = bitmap.makeImage(), let consumer = CGDataConsumer(data: data),
          let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw Failure.invalid }
    pdf.beginPDFPage(nil)
    pdf.draw(normalized, in: box)
    pdf.endPDFPage()
    pdf.closePDF()
    return data as Data
  }
}

extension IconImage {
  @MainActor static func symbolPDF(_ name: String) throws -> Data {
    let config = NSImage.SymbolConfiguration(pointSize: 128, weight: .medium)
    guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config),
          let image = symbol.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw Failure.invalid }
    return try menuPDF(image)
  }
}
