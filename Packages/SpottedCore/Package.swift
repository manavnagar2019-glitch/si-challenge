// swift-tools-version: 5.9
import PackageDescription

// Platform-neutral report logic shared by the Spotted app (iPhone and Mac).
// Run its tests on a Mac with: cd Packages/SpottedCore && swift test
let package = Package(
    name: "SpottedCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SpottedCore", targets: ["SpottedCore"])
    ],
    targets: [
        .target(name: "SpottedCore"),
        .testTarget(name: "SpottedCoreTests", dependencies: ["SpottedCore"])
    ]
)
