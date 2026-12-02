// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DrAudioDSP",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "DrAudioDSP",
            targets: ["DrAudioDSP"]
        )
    ],
    targets: [
        .target(
            name: "DrAudioDSP",
            path: "DrAudioDSP",
            sources: ["src"],
            publicHeadersPath: "include",
            cxxSettings: [
                .headerSearchPath("include"),
                .unsafeFlags(["-std=c++20"])
            ]
        )
    ]
)
