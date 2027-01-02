// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Audly",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HeadphoneLink"),
        .target(name: "HeadphoneControl", dependencies: ["HeadphoneLink"]),
        .target(name: "AppUpdate"),
        .target(name: "AudlyPanel", dependencies: ["HeadphoneControl", "AppUpdate"]),
        .executableTarget(name: "Audly", dependencies: ["AudlyPanel", "AppUpdate"]),
        .target(name: "SimulatedHeadphones", dependencies: ["HeadphoneControl"]),
        .executableTarget(name: "AudlyCheck", dependencies: ["AudlyPanel", "AppUpdate", "SimulatedHeadphones"]),
        .testTarget(name: "HeadphoneLinkTests", dependencies: ["HeadphoneLink"]),
        .testTarget(name: "HeadphoneControlTests", dependencies: ["HeadphoneControl", "SimulatedHeadphones"]),
        .testTarget(name: "AppUpdateTests", dependencies: ["AppUpdate"]),
        .testTarget(name: "AudlyPanelTests", dependencies: ["AudlyPanel", "SimulatedHeadphones"]),
    ],
    swiftLanguageModes: [.v5]
)
