# quietbox-ios

English · [Türkçe](README.tr.md) · [Русский](README.ru.md)

quietbox for iPhone: a SwiftUI app over [quietbox-core](https://github.com/quietbox-dpi/quietbox-core), built with Xcode on a Mac or with [xtool](https://github.com/xtool-org/xtool) on Linux. The interface is in Turkish, English and Russian: it follows the iOS language, with English for any other, and can be changed in the app's page in iOS Settings.

## Download

CI builds two unsigned `.ipa` files. Sign them yourself before installing, for example with [AltStore](https://altstore.io) or [SideStore](https://sidestore.io). They are on the [releases page](https://github.com/quietbox-dpi/quietbox-ios/releases) once there is a release, and under each run of the [CI workflow](https://github.com/quietbox-dpi/quietbox-ios/actions/workflows/ci.yml) (needs a GitHub login):

- `quietbox-local-proxy.ipa`: works with a free Apple ID.
- `quietbox-paid.ipa`: has the system tunnel, needs a paid Apple Developer account.

To build only one, use **Run workflow** there and pick it. Pushing a tag like `v1.0.0` makes a release with both.

## Potatso

With a free Apple account, quietbox needs the free [Potatso](https://apps.apple.com/app/id1239860606) app. Potatso sends the traffic of all your apps to quietbox, on Wi-Fi and on mobile data. You only set it up once. With the paid build you can skip this, as it has its own tunnel.

**Install both apps**

1. Install AltStore or SideStore on your iPhone by following the guide on its site.
2. Download `quietbox-local-proxy.ipa`. In AltStore or SideStore, open **My Apps**, tap **+** and pick the file.
3. Install Potatso from the App Store.

**Connect them**

4. Open quietbox and let the setup finish. It turns quietbox on and opens **Connect apps**. You can also open that page from the home screen later.
5. Tap **Copy the Potatso YAML**.
6. In Potatso, open **Home › … › Import via Link/File**.
7. Paste into the link field, continue and import it.
8. Set the outbound mode to **Rule**.
9. Make sure **Kill Switch** is off in Potatso. If it is on, the connection loops and the internet stops working.
10. Turn Potatso on. The first time, iOS asks to add a VPN configuration, so allow it.

Now open a site that was blocked.

**From then on**

- To turn it on, start quietbox first, then Potatso. To turn it off, stop Potatso first.
- If nothing loads, check that quietbox is still on. Swiping it away in the app switcher stops it, and Potatso then has nowhere to send the traffic.
- If you change the port in quietbox, copy the YAML and import it again.
- Apps signed with a free Apple account stop opening after 7 days. Refresh quietbox in AltStore or SideStore before then.

## Control Center

On iOS 18 and later both builds have a Control Center item that turns the proxy or the tunnel on and off. Open quietbox, finish the setup and start it once, then edit Control Center, tap **Add a Control** and search for quietbox. The item is an app extension with its own App ID, so tell your signing tool to keep app extensions.

With the local proxy, the item starts the app in the background, which plays silence until you open it, even if location updates are chosen in **Settings**. If you turn the tunnel on or off in iOS Settings, the item can show the old state for a while.

## Build on a Mac

You need Xcode 26 or later (27.1 for iPhone Duo's full screen), [Rust](https://rustup.rs) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

    brew install xcodegen
    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    xcodegen
    open Quietbox.xcodeproj

Pick the scheme: `Quietbox` is the free build, `QuietboxPaid` the one with the tunnel. The simulator needs an Apple silicon Mac and no signing. For an iPhone, set `QB_BUNDLE_ID` in `project.yml` to an ID of your own, run `xcodegen` again and choose your team under Signing & Capabilities, for `QuietboxControl` too. For `QuietboxPaid`, choose it for `QuietboxTunnel` too and change the group in `Support/Paid.entitlements`.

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

The first launch runs the setup (later under **Settings** → **Setup**) and then starts the proxy. It listens on `127.0.0.1:6767` (SOCKS5 and HTTP CONNECT). iOS does not send anything there by itself, [Potatso](#potatso) does.

The YAML is a Clash configuration that sends everything, UDP included, to quietbox. The VPN does not send quietbox's own connections back to it, because they are tied to Wi-Fi or mobile data. Kill Switch ("include all networks") captures them anyway, so they loop. The UDP relay is on `::1`, because Potatso cannot send to one on `127.0.0.1`; this does not need a network with IPv6.

iOS suspends background apps, so the app plays silence to keep running. **Settings** can switch that to location updates, which leave the audio alone but use more battery; the location itself is never read. Swiping the app away stops the proxy.

## Paid Apple Developer account: system tunnel

    make ipa PAID=1

On Linux this uses `xtool.paid.yml`, which adds the `QuietboxTunnel` extension and the entitlements in `Support/Paid.entitlements`.

**xtool (1.26.0) cannot sign this for you.** It does not request the Network Extension capability, so `make run PAID=1` is refused. Sign the `.ipa` yourself:

1. On developer.apple.com, make two App IDs (`io.github.quietbox-dpi.ios` and the same with `.QuietboxTunnel`), both with Network Extensions and one shared App Group, and a third with `.QuietboxControl`, which needs neither.
2. Make a development profile for each.
3. Re-sign the app and the extensions with those profiles (for example with [zsign](https://github.com/zhlynn/zsign) or `codesign` on a Mac).

With other IDs, change `bundleID` in both `xtool*.yml` and the group in `Support/Paid.entitlements`.

The tunnel routes no packets. It runs the same proxy inside the extension and sets it as the system HTTP/HTTPS proxy, with your DNS server. Apps that ignore the system proxy get the DNS change only. If the tunnel cannot be set up, the app falls back to the local proxy.

## Limits

- The setup finds a strategy for TCP. For UDP it only looks for the TTL of the junk, by asking Discord and Roblox servers: SOCKS5 UDP always gets six junk datagrams before the first one to each IPv4 address. IPv6 is relayed unchanged. DNS sent through it is answered by your DNS server. QUIC (UDP 443) is relayed too; where the provider still blocks it, apps have to fall back to TCP themselves.

## Development

    make test       # Rust tests and the accent colour check, on the host
    ./scripts/build-ios-lib.sh check
    ./scripts/build-fonts.py    # after adding an icon to Material.swift; needs fonttools

The fonts in `Support/Fonts` are subsets of Roboto (OFL) and Material Symbols (Apache 2.0).
