// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "ConnectAndroidMac",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MTPKit", linkerSettings: [.linkedFramework("IOUSBHost"), .linkedFramework("IOKit")]),
        .target(name: "FinderSidebar", linkerSettings: [.linkedFramework("CoreServices")]),
        .target(name: "PhoneDisk", dependencies: ["MTPKit", "FinderSidebar"], linkerSettings: [.linkedFramework("Network")]),
        .executableTarget(name: "mtp-probe", dependencies: ["MTPKit", "PhoneDisk"]),
        // Info.plist, icon and translations are added by scripts/build-app.sh.
        .executableTarget(name: "ConnectAndroidMac", dependencies: ["MTPKit", "PhoneDisk"]),
        .testTarget(name: "MTPKitTests", dependencies: ["MTPKit"]),
        .testTarget(name: "PhoneDiskTests", dependencies: ["PhoneDisk"]),
        .testTarget(name: "ConnectAndroidMacTests", dependencies: ["ConnectAndroidMac"]),
    ]
)
