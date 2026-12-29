// swift-tools-version: 6.0
import PackageDescription

// The game without its screens: the rules and the drawings. It builds and tests on macOS and Linux,
// so `swift test` needs no simulator. The app in ../Glimmerdeep adds the screens, the store and the phone.
let package = Package(
  name: "GlimmerKit",
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: [
    .library(name: "GlimmerCore", targets: ["GlimmerCore"]),
    .library(name: "GlimmerArt", targets: ["GlimmerArt"]),
  ],
  targets: [
    .target(name: "GlimmerCore", resources: [.process("Resources")]),
    .target(name: "GlimmerArt", dependencies: ["GlimmerCore"], resources: [.process("Resources")]),
    .testTarget(name: "GlimmerCoreTests", dependencies: ["GlimmerCore"], resources: [.copy("Fixtures")]),
    .testTarget(name: "GlimmerArtTests", dependencies: ["GlimmerArt", "GlimmerCore"], resources: [.copy("Fixtures")]),
  ]
)
