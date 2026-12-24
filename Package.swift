// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AsterGroupCore",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AsterGroupCore", targets: ["AsterGroupCore"])
    ],
    targets: [
        .target(name: "AsterGroupCore")
    ]
)
