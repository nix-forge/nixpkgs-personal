// swift-tools-version: 6.0

import PackageDescription

let target = "QuietIndicator"
let package = Package(
  name: target,
  platforms: Context.environment["MACOSX_DEPLOYMENT_TARGET"].map { [.macOS($0)] }
    ?? [.macOS("27.3")],
  products: [.executable(name: "quiet-indicator", targets: [target])],
  targets: [.executableTarget(name: target)]
)
