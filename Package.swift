// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quietbox",
    platforms: [.iOS(.v15)],
    products: [.library(name: "Quietbox", targets: ["Quietbox"])],
    targets: [
        .target(name: "CQuietbox"),
        .target(
            name: "Quietbox",
            dependencies: ["CQuietbox"],
            linkerSettings: [.unsafeFlags([
                "\(Context.packageDirectory)/rust/target/aarch64-apple-ios/release/libquietbox_ios.a",
                // SwiftPM records the deployment target as the SDK; iPhone Duo needs 27.1 here to use the full screen
                "-Xlinker", "-platform_version", "-Xlinker", "ios", "-Xlinker", "15.0", "-Xlinker", "27.1",
            ])]
        ),
    ]
)
