// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Pennant",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/mgriebling/SwiftMath", exact: "1.8.1")  // LaTeX equations
    ],
    targets: [
        .executableTarget(name: "Pennant", dependencies: ["SwiftMath"]),
        .testTarget(name: "PennantTests", dependencies: ["Pennant"]),
    ]
)
