// swift-tools-version: 6.0

import PackageDescription

let target = "ClassicMouseScroll"
let package = Package(
  name: target,
  platforms: Context.environment["MACOSX_DEPLOYMENT_TARGET"].map { [.macOS($0)] } ?? [.macOS(.v14)],
  products: [.executable(name: "classic-mouse-scroll", targets: [target])],
  targets: [.executableTarget(name: target)]
)
