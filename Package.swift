// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "wmsg",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "wmsg", targets: ["wmsg"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.0.0")
    ],
    targets: [
        .executableTarget(
            name: "wmsg",
            dependencies: [.product(name: "ArgumentParser", package: "swift-argument-parser")],
            path: "Sources/wmsg"
        )
    ]
)