// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tutor",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Syntax highlighting for code blocks (highlight.js via JavaScriptCore).
        .package(url: "https://github.com/appstefan/HighlightSwift", from: "1.1.0"),
        // YAML for sending form answers to the tutor.
        .package(url: "https://github.com/jpsim/Yams", from: "6.0.0"),
    ],
    targets: [
        .executableTarget(name: "Tutor", dependencies: ["HighlightSwift", "Yams"], path: "Sources/Tutor")
    ]
)
