// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Splint",
  platforms: [
    .iOS("26.2"),
    .macOS("26.2"),
    .tvOS("26.2"),
    .watchOS("26.2"),
    .visionOS("26.2"),
  ],
  products: [
    .library(name: "Splint", targets: ["Splint"]),
    .library(name: "SplintTesting", targets: ["SplintTesting"]),
  ],
  targets: [
    .target(name: "Splint"),
    .target(name: "SplintTesting", dependencies: ["Splint"]),
    .testTarget(name: "SplintTests", dependencies: ["Splint", "SplintTesting"]),
    .testTarget(name: "SplintTestingTests", dependencies: ["Splint", "SplintTesting"]),
  ]
)
