// swift-tools-version: 6.0
import PackageDescription

// The game without its screens: the rules, the drawings and the sounds. It builds and tests on macOS and Linux,
// so `swift test` needs no simulator. The app in ../Glimmerdeep adds the screens, the store and the phone.
let package = Package(
  name: "GlimmerKit",
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: [
    .library(name: "GlimmerCore", targets: ["GlimmerCore"]),
    .library(name: "GlimmerArt", targets: ["GlimmerArt"]),
    .library(name: "GlimmerSound", targets: ["GlimmerSound"]),
  ],
  targets: [
    .target(name: "GlimmerCore", resources: [.process("Resources")]),
    .target(name: "GlimmerArt", dependencies: ["GlimmerCore"]),
    .target(name: "GlimmerSound"),
    .testTarget(name: "GlimmerCoreTests", dependencies: ["GlimmerCore"], resources: [.copy("Fixtures")]),
    .testTarget(name: "GlimmerArtTests", dependencies: ["GlimmerArt", "GlimmerCore"], resources: [.copy("Fixtures")]),
    .testTarget(name: "GlimmerSoundTests", dependencies: ["GlimmerSound"]),
  ]
)
