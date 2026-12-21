// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "lag",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "lag", targets: ["Lag"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0")
    ],
    targets: [
        .executableTarget(name: "Lag", dependencies: [
            .product(name: "ArgumentParser", package: "swift-argument-parser")
        ]),
        .testTarget(name: "LagTests", dependencies: ["Lag"])
    ]
)
