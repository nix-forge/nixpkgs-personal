import Foundation
import ImageIO

/// The selection behind Shift-Command-4, including Space to pick a window.
///
/// `screencapture` can only write to a named file, so the image spends a moment
/// in a private directory. The fixed name lets each run clear away what a killed
/// one left behind.
@MainActor final class ScreenSelection {
  struct Failure: Error { let status: Int32 }
  struct UnreadableImage: Error {}

  private let process = Process()
  private let directory = FileManager.default.temporaryDirectory
    .appending(path: "dev.ianmh.OCRCapture", directoryHint: .isDirectory)

  /// Returns nil if the user cancels.
  func image() async throws -> CGImage? {
    removeDirectory()
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { removeDirectory() }

    let file = directory.appending(path: "selection.png")
    let status = try await select(into: file)
    guard status == 0 else { throw Failure(status: status) }
    // Escape also exits with 0, but writes no file.
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    let data = try Data(contentsOf: file)
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw UnreadableImage() }
    return image
  }

  func cancel() {
    if process.isRunning { process.terminate() }
    removeDirectory()
  }

  private func select(into file: URL) async throws -> Int32 {
    process.executableURL = URL(filePath: "/usr/sbin/screencapture")
    // The starting style, window shadow and type would otherwise follow the
    // user's settings.
    process.arguments = ["-i", "-J", "selection", "-o", "-t", "png", file.path]
    return try await withCheckedThrowingContinuation { continuation in
      process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
      do { try process.run() } catch { continuation.resume(throwing: error) }
    }
  }

  private func removeDirectory() {
    try? FileManager.default.removeItem(at: directory)
  }
}
