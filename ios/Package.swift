// swift-tools-version:5.9
// Lets the rules and their tests build with `swift test`. The app itself is built from TestPrepStudio.xcodeproj.
import PackageDescription

let package = Package(
    name: "PrepCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    targets: [
        .target(name: "PrepCore", path: "TestPrepStudio/Core"),
        .testTarget(name: "PrepCoreTests", dependencies: ["PrepCore"], path: "TestPrepStudioTests",
                    resources: [.copy("Fixtures")]),
    ]
)
