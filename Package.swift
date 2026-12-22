// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StayUp",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "StayUpCore", path: "Sources/Core"),
        .testTarget(name: "CoreTests", dependencies: ["StayUpCore"])
    ]
)
