// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SevenZipMac",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "SevenZipMac",
            path: "Sources/SevenZipMac"
        )
    ],
    swiftLanguageVersions: [.v5]
)