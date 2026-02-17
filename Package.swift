// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "StoryEngine",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "StoryEngine", targets: ["StoryEngine"])
    ],
    targets: [
        .executableTarget(
            name: "StoryEngine",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
