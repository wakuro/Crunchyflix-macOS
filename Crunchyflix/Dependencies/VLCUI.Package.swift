// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VLCUI",
    platforms: [.macOS(.v14)],
    products: [.library(name: "VLCUI", targets: ["VLCUI"])],
    targets: [
        .binaryTarget(name: "VLCKit", path: "VLCKit.xcframework"),
        .target(name: "VLCUI", dependencies: ["VLCKit"]),
    ]
)
