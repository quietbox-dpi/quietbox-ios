# quietbox-ios

- `quietbox-ffi/`: C ABI over quietbox-core and quietbox-common; the header there is the source of truth. Do not patch those two repos from here.
- `Sources/QuietboxApp`, `QuietboxTunnel`, `QuietboxShared`: SwiftUI app, packet tunnel extension, what both use.
- No `.xcodeproj`. `xtool.yml` is the free build, `xtool.paid.yml` the paid one.
- Check with `make test`, `make ipa` and `make ipa PAID=1`.
- UI text is Turkish only; technical terms and strategy and app names stay as they are. The stored profile name is `Automatic`, shown as `Otomatik`.
- Keep the tunnel extension small: iOS kills it over its memory limit.
- Conventional Commits.
