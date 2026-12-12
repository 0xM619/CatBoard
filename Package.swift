// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CatBoard", platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "CatBoard"),
        .testTarget(name: "CatBoardTests", dependencies: ["CatBoard"])
    ], swiftLanguageModes: [.v5])
