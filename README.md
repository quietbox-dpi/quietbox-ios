# quietbox-ios

SwiftUI app over [quietbox-core](https://github.com/quietbox-dpi/quietbox-core), cross-compiled on Linux with [xtool](https://github.com/xtool-org/xtool).

Needs Swift 6.4 in `~/.local/opt/swift-6.4.4`, xtool in `~/.local/bin`, the SDK from Xcode 27.1 (`xtool sdk install Xcode_27.1.xip`) and `rustup target add aarch64-apple-ios`.

    cargo test --manifest-path rust/Cargo.toml   # on the host
    make                                         # .ipa in xtool/
    make run                                     # sign and install on a connected iPhone

The .ipa from `make` is unsigned: install it with TrollStore, or re-sign it with a sideloading tool.

The proxy only runs while the app is in the foreground, and iOS does not send traffic through it by itself.
