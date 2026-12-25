//
//  GrammarModelInstaller.swift
//  Ripple 设置
//
//  Downloads or imports an octagram grammar model (wanxiang-lts-zh-hans.gram) into the Rime user
//  folder. Uses URLSession so macOS system proxies apply automatically, with progress reporting,
//  cancellation with resume data, and atomic replacement on completion.
//

import Foundation
import Observation

@MainActor @Observable
final class GrammarModelInstaller {
  enum Phase: Equatable {
    case idle
    case downloading(received: Int64, total: Int64)
    case installing
    case finished
    case failed(String)
    case cancelled
  }

  private(set) var phase: Phase = .idle
  private(set) var finishedAt: Date?
  var summary: String?
  private(set) var hasResumeData = false

  /// Minimum valid downloaded file size (guards against HTML error pages); overridable in tests.
  nonisolated(unsafe) static var minimumValidSize: Int64 = 1_000_000
  /// Where temporary download files are staged before moving into place.
  static let cacheDir = Ripple.downloads
  @ObservationIgnored private var session: URLSession?
  @ObservationIgnored private var task: URLSessionDownloadTask?
  @ObservationIgnored private var resumeData: Data?
  @ObservationIgnored private var resumeURL: URL?
  @ObservationIgnored private var cancelled = false

  var isRunning: Bool {
    switch phase {
    case .downloading, .installing: true
    default: false
    }
  }

  var canCancel: Bool {
    if case .downloading = phase { return task != nil }
    return false
  }

  func clearResumeData() {
    resumeData = nil
    resumeURL = nil
    hasResumeData = false
  }

  func reset() {
    guard !isRunning else { return }
    phase = .idle
    summary = nil
    finishedAt = nil
  }

  /// Downloads the model file to `destination`, resuming if compatible resume data is available.
  func download(from url: URL, to destination: URL) async -> Bool {
    guard !isRunning else { return false }
    cancelled = false
    summary = nil
    finishedAt = nil
    phase = .downloading(received: 0, total: 0)

    let savedResume = resumeURL == url ? resumeData : nil
    let minSize = Self.minimumValidSize
    let stagingDir = Self.cacheDir

    let outcome: Result<Int64, DownloadError> = await withCheckedContinuation { continuation in
      let delegate = DownloadDelegate(
        destination: destination,
        stagingDir: stagingDir,
        minimumValidSize: minSize,
        onProgress: { [weak self] received, total in
          DispatchQueue.main.async {
            MainActor.assumeIsolated {
              guard let self, case .downloading = self.phase else { return }
              self.phase = .downloading(received: received, total: total)
            }
          }
        },
        onInstalling: { [weak self] in
          DispatchQueue.main.async {
            MainActor.assumeIsolated {
              self?.phase = .installing
            }
          }
        },
        onFinish: { result in
          continuation.resume(returning: result)
        }
      )

      let config = URLSessionConfiguration.default
      config.waitsForConnectivity = false
      config.timeoutIntervalForRequest = 30
      config.timeoutIntervalForResource = 3600
      let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
      let downloadTask: URLSessionDownloadTask
      if let savedResume {
        downloadTask = session.downloadTask(withResumeData: savedResume)
      } else {
        downloadTask = session.downloadTask(with: url)
      }
      self.session = session
      self.task = downloadTask
      downloadTask.resume()
    }

    session?.finishTasksAndInvalidate()
    session = nil
    task = nil

    switch outcome {
    case .success(let bytes):
      clearResumeData()
      finishedAt = Date()
      summary = "已下载语法模型（\(Self.formatBytes(bytes))）"
      phase = .finished
      return true
    case .failure(let error):
      if let data = error.resumeData, !data.isEmpty {
        resumeData = data
        resumeURL = url
        hasResumeData = true
      }
      if cancelled || error.isCancelled {
        phase = .cancelled
      } else {
        phase = .failed(error.message)
      }
      return false
    }
  }

  func cancel() {
    guard let task else { return }
    cancelled = true
    let url = task.originalRequest?.url
    task.cancel { [weak self] data in
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          if let data, !data.isEmpty {
            self?.resumeData = data
            self?.resumeURL = url
            self?.hasResumeData = true
          }
        }
      }
    }
  }

  /// Copies a user-selected local `.gram` file into `destination` atomically.
  func importFile(from source: URL, to destination: URL) async -> Bool {
    guard !isRunning else { return false }
    let ext = source.pathExtension.lowercased()
    if ext == "dlm" {
      phase = .failed("不支持 .dlm 模型文件（需 librime-evo-octagram），请选择兼容原版 librime-octagram 的 .gram 文件。")
      return false
    }
    guard ext == "gram" else {
      phase = .failed("请选择 .gram 格式的语法模型文件（如 wanxiang-lts-zh-hans.gram）。")
      return false
    }

    summary = nil
    finishedAt = nil
    phase = .installing

    let result: Result<Int64, ImportError> = await Task.detached(priority: .userInitiated) {
      let fm = FileManager.default
      let scoped = source.startAccessingSecurityScopedResource()
      defer { if scoped { source.stopAccessingSecurityScopedResource() } }
      guard fm.fileExists(atPath: source.path) else {
        return .failure(ImportError("找不到所选文件。"))
      }
      let size = ((try? fm.attributesOfItem(atPath: source.path))?[.size] as? Int64) ?? 0
      guard size > 0 else {
        return .failure(ImportError("所选模型文件为空。"))
      }
      if source.standardizedFileURL == destination.standardizedFileURL {
        return .success(size)
      }
      do {
        let dir = destination.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let staged = dir.appending(component: ".\(destination.lastPathComponent).\(UUID().uuidString).part")
        defer { try? fm.removeItem(at: staged) }
        try fm.copyItem(at: source, to: staged)
        if fm.fileExists(atPath: destination.path) {
          _ = try fm.replaceItemAt(destination, withItemAt: staged)
        } else {
          try fm.moveItem(at: staged, to: destination)
        }
        return .success(size)
      } catch {
        return .failure(ImportError("导入失败：\(error.localizedDescription)"))
      }
    }.value

    switch result {
    case .success(let bytes):
      clearResumeData()
      finishedAt = Date()
      summary = "已导入语法模型（\(Self.formatBytes(bytes))）"
      phase = .finished
      return true
    case .failure(let error):
      phase = .failed(error.message)
      return false
    }
  }

  nonisolated static func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
}

private struct ImportError: Error {
  let message: String
  init(_ message: String) { self.message = message }
}

private struct DownloadError: Error {
  let message: String
  let isCancelled: Bool
  let resumeData: Data?
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
  let destination: URL
  let stagingDir: URL
  let minimumValidSize: Int64
  let onProgress: @Sendable (Int64, Int64) -> Void
  let onInstalling: @Sendable () -> Void
  let onFinish: @Sendable (Result<Int64, DownloadError>) -> Void

  private let lock = NSLock()
  private var finished = false
  private var lastReportTime: TimeInterval = 0

  init(destination: URL, stagingDir: URL, minimumValidSize: Int64,
       onProgress: @escaping @Sendable (Int64, Int64) -> Void,
       onInstalling: @escaping @Sendable () -> Void,
       onFinish: @escaping @Sendable (Result<Int64, DownloadError>) -> Void) {
    self.destination = destination
    self.stagingDir = stagingDir
    self.minimumValidSize = minimumValidSize
    self.onProgress = onProgress
    self.onInstalling = onInstalling
    self.onFinish = onFinish
  }

  private func complete(_ result: Result<Int64, DownloadError>) {
    lock.lock()
    let shouldSend = !finished
    finished = true
    lock.unlock()
    if shouldSend {
      onFinish(result)
    }
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                  didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
    let now = Date.timeIntervalSinceReferenceDate
    lock.lock()
    let shouldReport = (now - lastReportTime) >= 0.08 || (totalBytesExpectedToWrite > 0 && totalBytesWritten >= totalBytesExpectedToWrite)
    if shouldReport { lastReportTime = now }
    lock.unlock()
    if shouldReport {
      onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
    if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
      complete(.failure(DownloadError(message: "下载失败（HTTP \(http.statusCode)），请稍后再试。", isCancelled: false, resumeData: nil)))
      return
    }
    let fm = FileManager.default
    let size = ((try? fm.attributesOfItem(atPath: location.path))?[.size] as? Int64) ?? 0
    guard size >= minimumValidSize else {
      complete(.failure(DownloadError(message: "下载的文件体积异常（\(GrammarModelInstaller.formatBytes(size))），可能未获取到完整模型。", isCancelled: false, resumeData: nil)))
      return
    }

    onInstalling()
    do {
      let dir = destination.deletingLastPathComponent()
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      let staged = dir.appending(component: ".\(destination.lastPathComponent).\(UUID().uuidString).part")
      defer { try? fm.removeItem(at: staged) }
      try fm.moveItem(at: location, to: staged)
      if fm.fileExists(atPath: destination.path) {
        _ = try fm.replaceItemAt(destination, withItemAt: staged)
      } else {
        try fm.moveItem(at: staged, to: destination)
      }
      complete(.success(size))
    } catch {
      complete(.failure(DownloadError(message: "写入模型文件失败：\(error.localizedDescription)", isCancelled: false, resumeData: nil)))
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let error else {
      // didFinishDownloadingTo should have already completed.
      complete(.failure(DownloadError(message: "下载未返回文件，请重试。", isCancelled: false, resumeData: nil)))
      return
    }
    let nsError = error as NSError
    let resumeData = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
    let isCancelled = nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    let message: String
    if isCancelled {
      message = "已取消"
    } else if nsError.domain == NSURLErrorDomain {
      message = "无法下载模型，请检查网络或代理设置后重试。（\(nsError.localizedDescription)）"
    } else {
      message = "下载失败：\(nsError.localizedDescription)"
    }
    complete(.failure(DownloadError(message: message, isCancelled: isCancelled, resumeData: resumeData)))
  }
}
