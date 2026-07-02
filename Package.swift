// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AsyncSSE",
    platforms: [
        .iOS(.v15), .macOS(.v12), .tvOS(.v15), .watchOS(.v8),
    ],
    products: [
        .library(name: "AsyncSSE", targets: ["AsyncSSE"]),
    ],
    targets: [
        .target(name: "AsyncSSE"),
        .testTarget(name: "AsyncSSETests", dependencies: ["AsyncSSE"]),
    ]
)
