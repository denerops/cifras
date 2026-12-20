// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacCifras",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        .library(name: "MacCifrasCore", targets: ["MacCifrasCore"]),
        .executable(name: "MacCifras", targets: ["MacCifras"]),
        .executable(name: "MacCifrasSmoke", targets: ["MacCifrasSmoke"]),
        .executable(name: "CifraDump", targets: ["CifraDump"]),
    ],
    targets: [
        .target(
            name: "MacCifrasCore",
            path: "MacCifras",
            exclude: [
                "Resources",
                "ChordSamples",
            ],
            resources: [
                .copy("ChordSamples"),
            ]
        ),
        .executableTarget(
            name: "MacCifras",
            dependencies: ["MacCifrasCore"],
            path: "MacCifrasApp",
            exclude: [
                "Resources",
            ]
        ),
        .executableTarget(
            name: "MacCifrasSmoke",
            dependencies: ["MacCifrasCore"],
            path: "SmokeTests"
        ),
        .executableTarget(
            name: "CifraDump",
            dependencies: ["MacCifrasCore"],
            path: "CifraDump"
        ),
        .testTarget(
            name: "MacCifrasTests",
            dependencies: ["MacCifrasCore"],
            path: "MacCifrasTests",
            resources: [
                .process("Fixtures"),
            ]
        ),
    ]
)
