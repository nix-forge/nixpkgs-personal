// swift-tools-version: 6.0

import PackageDescription

let target = "OCRCapture"
let package = Package(
  name: target,
  platforms: Context.environment["MACOSX_DEPLOYMENT_TARGET"].map { [.macOS($0)] }
    ?? [.macOS("26.0")],
  products: [.executable(name: "ocr-capture", targets: [target])],
  targets: [.executableTarget(name: target)]
)
