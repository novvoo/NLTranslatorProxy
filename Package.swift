// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NLTranslatorProxy",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "NLTranslatorProxy",
            path: "Sources/NLTranslatorProxy"
        )
    ]
)
