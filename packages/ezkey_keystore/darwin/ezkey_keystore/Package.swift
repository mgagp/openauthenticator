// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "ezkey_keystore",
  platforms: [
    .iOS("13.0"),
    .macOS("10.15"),
  ],
  products: [
    .library(name: "ezkey-keystore", targets: ["ezkey_keystore"])
  ],
  dependencies: [],
  targets: [
    .target(name: "ezkey_keystore", dependencies: [])
  ]
)
