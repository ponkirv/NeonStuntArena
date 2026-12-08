// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "StuntCore",
    products: [
        .library(name: "StuntCore", targets: ["StuntCore"]),
    ],
    targets: [
        .target(
            name: "StuntCore",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "StuntCoreTests",
            dependencies: ["StuntCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
