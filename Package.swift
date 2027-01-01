// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quietbox",
    platforms: [.iOS(.v15)],
    // xtool builds only the products xtool.yml names: the tunnel is left out of free builds there
    products: [
        .library(name: "QuietboxApp", targets: ["QuietboxApp"]),
        .library(name: "QuietboxTunnel", targets: ["QuietboxTunnel"]),
        .library(name: "QuietboxControl", targets: ["QuietboxControl"]),
    ],
    targets: [
        // header, module map and .a are staged by scripts/build-ios-lib.sh
        .target(
            name: "QuietboxFFI",
            exclude: ["lib"],
            linkerSettings: [
                .linkedFramework("Security"),
                .unsafeFlags([
                    "\(Context.packageDirectory)/Sources/QuietboxFFI/lib/libquietbox_ffi.a",
                    // SwiftPM records the deployment target as the SDK; iPhone Duo needs 27.1 here to use the full screen
                    "-Xlinker", "-platform_version", "-Xlinker", "ios", "-Xlinker", "15.0", "-Xlinker", "27.1",
                ]),
            ]
        ),
        .target(name: "QuietboxShared", dependencies: ["QuietboxFFI"]),
        .target(
            name: "QuietboxApp",
            dependencies: ["QuietboxShared"],
            // nothing references ToggleIntent, which iOS finds by name: keep the linker from leaving it out
            linkerSettings: [.unsafeFlags(["-Xlinker", "-u", "-Xlinker", "_$s11QuietboxApp12ToggleIntentVMn"])]
        ),
        .target(
            name: "QuietboxTunnel",
            dependencies: ["QuietboxShared"],
            // nothing references the provider class, which iOS finds by name: keep the linker from leaving it out
            linkerSettings: [.unsafeFlags(["-Xlinker", "-ObjC"])]
        ),
        .target(
            name: "QuietboxControl",
            dependencies: ["QuietboxShared"],
            // xtool starts extensions at NSExtensionMain, which finds the widgets through main: keep that in
            linkerSettings: [.unsafeFlags(["-Xlinker", "-u", "-Xlinker", "_main"])]
        ),
    ],
    swiftLanguageModes: [.v5]
)
