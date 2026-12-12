// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "UmbraKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "UmbraKit", targets: ["UmbraKit"])
    ],
    targets: [
        .target(name: "UmbraKit", path: "Sources/UmbraKit"),
        .testTarget(name: "UmbraKitTests", dependencies: ["UmbraKit"], path: "Tests/UmbraKitTests")
    ]
)
