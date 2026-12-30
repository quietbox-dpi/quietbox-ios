# quietbox-ios

English · [Türkçe](README.tr.md) · [Русский](README.ru.md)

quietbox for iPhone: a SwiftUI app over [quietbox-core](https://github.com/quietbox-dpi/quietbox-core), built with Xcode on a Mac or with [xtool](https://github.com/xtool-org/xtool) on Linux. The interface is in Turkish, English and Russian: it follows the iOS language, with English for any other, and can be changed in the app's page in iOS Settings.

## Download

CI builds two unsigned `.ipa` files. Sign them yourself before installing, for example with AltStore or Sideloadly. They are on the [releases page](https://github.com/quietbox-dpi/quietbox-ios/releases) once there is a release, and under each run of the [CI workflow](https://github.com/quietbox-dpi/quietbox-ios/actions/workflows/ci.yml) (needs a GitHub login):

- `quietbox-local-proxy.ipa`: works with a free Apple ID.
- `quietbox-paid.ipa`: has the system tunnel, needs a paid Apple Developer account.

To build only one, use **Run workflow** there and pick it. Pushing a tag like `v1.0.0` makes a release with both.

## Build on a Mac

You need Xcode 26 or later (27.1 for iPhone Duo's full screen), [Rust](https://rustup.rs) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

    brew install xcodegen
    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    xcodegen
    open Quietbox.xcodeproj

Pick the scheme: `Quietbox` is the free build, `QuietboxPaid` the one with the tunnel. The simulator needs an Apple silicon Mac and no signing. For an iPhone, set `QB_BUNDLE_ID` in `project.yml` to an ID of your own, run `xcodegen` again and choose your team under Signing & Capabilities. For `QuietboxPaid`, choose it for `QuietboxTunnel` too and change the group in `Support/Paid.entitlements`.

`make ipa` and `make ipa PAID=1` write the unsigned files to `build/`.

## Build on Linux

- Swift 6.4 in `~/.local/opt/swift-6.4.4`, xtool in `~/.local/bin`
- the iOS SDK: `xtool sdk install Xcode_27.1.xip`
- `rustup target add aarch64-apple-ios`
- `clang` and `llvm-ar` (for the TLS library's C code)

## Free Apple ID: local proxy

On Linux:

    xtool setup     # once
    make run        # build, sign and install on the connected iPhone
    make            # or just xtool/QuietboxApp.ipa, unsigned

The first launch runs the setup (later under **Settings** → **Setup**) and then starts the proxy. It listens on `127.0.0.1:6767` (SOCKS5 and HTTP CONNECT). iOS does not send anything there by itself:

- **Wi-Fi**: Settings → Wi-Fi → your network → HTTP Proxy → Manual, `127.0.0.1`, port `6767`. Turn it off again when you stop quietbox. Does not cover mobile data.
- **Potatso**: on the home screen open **Connect apps** and tap **Copy the Potatso YAML**, then paste it in Potatso under … → Import via Link/File. It is a Clash configuration that sends everything, UDP included, to quietbox. The VPN does not send quietbox's own connections back to it, because they are tied to Wi-Fi or mobile data. Keep Kill Switch ("include all networks") off, as it captures them anyway and they loop. The UDP relay is on `::1`, because Potatso cannot send to one on `127.0.0.1`; this does not need a network with IPv6.
- **Other apps** with SOCKS5 or HTTP CONNECT: `127.0.0.1:6767`. For UDP the app has to accept an IPv6 address in the SOCKS5 reply.

iOS suspends background apps, so the app plays silence to keep running. **Settings** can switch that to location updates, which leave the audio alone but use more battery; the location itself is never read. Swiping the app away stops the proxy.

## Paid Apple Developer account: system tunnel

    make ipa PAID=1

On Linux this uses `xtool.paid.yml`, which adds the `QuietboxTunnel` extension and the entitlements in `Support/Paid.entitlements`.

**xtool (1.26.0) cannot sign this for you.** It does not request the Network Extension capability, so `make run PAID=1` is refused. Sign the `.ipa` yourself:

1. On developer.apple.com, make two App IDs (`org.quietbox.ios` and the same with `.QuietboxTunnel`), both with Network Extensions and one shared App Group.
2. Make a development profile for each.
3. Re-sign the app and the extension with those profiles (for example with [zsign](https://github.com/zhlynn/zsign) or `codesign` on a Mac).

With other IDs, change `bundleID` in both `xtool*.yml` and the group in `Support/Paid.entitlements`.

The tunnel routes no packets. It runs the same proxy inside the extension and sets it as the system HTTP/HTTPS proxy, with your DNS server. Apps that ignore the system proxy get the DNS change only. If the tunnel cannot be set up, the app falls back to the local proxy.

## Limits

- The setup finds a strategy for TCP. For UDP it only looks for the TTL of the junk, by asking Discord and Roblox servers: SOCKS5 UDP always gets six junk datagrams before the first one to each IPv4 address. IPv6 is relayed unchanged. DNS sent through it is answered by your DNS server. QUIC (UDP 443) is relayed too; where the provider still blocks it, apps have to fall back to TCP themselves.

## Development

    make test       # Rust tests and the accent colour check, on the host
    ./scripts/build-ios-lib.sh check
    ./scripts/build-fonts.py    # after adding an icon to Material.swift; needs fonttools

The fonts in `Support/Fonts` are subsets of Roboto (OFL) and Material Symbols (Apache 2.0).
