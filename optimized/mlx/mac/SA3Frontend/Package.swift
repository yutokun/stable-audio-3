// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "SA3Frontend",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SA3Frontend", targets: ["SA3FrontendApp"])
    ],
    targets: [
        .executableTarget(
            name: "SA3FrontendApp",
            path: "Sources/SA3FrontendApp"
        )
    ]
)
