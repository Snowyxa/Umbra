// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RecipeKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "RecipeKit", targets: ["RecipeKit"])
    ],
    targets: [
        .target(name: "RecipeKit", path: "Sources/RecipeKit"),
        .testTarget(name: "RecipeKitTests", dependencies: ["RecipeKit"], path: "Tests/RecipeKitTests")
    ]
)
