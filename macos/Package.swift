// swift-tools-version: 6.2
import Foundation
import PackageDescription

let rust = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../target/release").standardizedFileURL.path
let bridge: [LinkerSetting] = [
    .unsafeFlags(["-L", rust, "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
    .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", rust], .when(configuration: .debug)),
]

let package = Package(
    name: "Glassblade",
    platforms: [.macOS(.v26)],
    targets: [
        .systemLibrary(name: "CGlassblade"),
        .executableTarget(name: "Glassblade", dependencies: ["CGlassblade"], linkerSettings: bridge),
        .testTarget(name: "GlassbladeTests", dependencies: ["Glassblade"]),
    ]
)
