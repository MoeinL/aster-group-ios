// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AsterGroup",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "AsterGroupCore", targets: ["AsterGroupCore"]),
        .executable(name: "AsterGroupApp", targets: ["AsterGroupApp"])
    ],
    targets: [
        .target(name: "AsterGroupCore"),
        .executableTarget(name: "AsterGroupApp", dependencies: ["AsterGroupCore"], path: "App")
    ]
)
