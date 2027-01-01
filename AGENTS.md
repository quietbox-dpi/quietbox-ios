# quietbox-ios

- `quietbox-ffi/`: C ABI over quietbox-core; the header there is the source of truth. CI and releases use the newest core; locally run `cargo update core-engine quietbox-common` there.
- `Sources/QuietboxApp`, `QuietboxTunnel`, `QuietboxControl`, `QuietboxShared`: SwiftUI app, packet tunnel extension, Control Center item, what they share.
- `ToggleIntent` is declared in the app and in `QuietboxControl`. xtool cannot generate App Intents metadata, so `Support/AppIntents` holds it, written by hand: after changing the intent, change it there too.
- No `.xcodeproj` in git. On Linux `xtool.yml` is the free build and `xtool.paid.yml` the paid one. On a Mac XcodeGen makes the project from `project.yml` (schemes `Quietbox` and `QuietboxPaid`). Keep both in step.
- Check with `make test`, `make ipa` and `make ipa PAID=1`, on either system. CI builds the `.ipa` files with xtool on Linux; the Xcode workflow only validates `project.yml`, unless it is started by hand, which builds on a Mac. The iOS SDK it downloads comes from a private repo: never cache or upload it.
- The look is Material 3 Expressive, as in quietbox-android: use the components in `Material.swift`, the fonts and springs in `Theme.swift` and the entrances and shapes in `Motion.swift`, not SF Symbols or system controls. Anything that runs on a timeline stops when `\.animated` is false.
- UI text is in Turkish, English and Russian: `tr("Turkish", "English", "Russian")` in Swift, `tr!` in `quietbox-ffi/src/i18n.rs` in Rust, and `Support/*.lproj` for the permission texts. Technical terms and strategy and app names stay as they are. The stored profile name is `Automatic`, shown translated.
- Keep the tunnel extension small: iOS kills it over its memory limit.
- Pushing a tag such as `v0.4-testing` makes a release, and the app takes its version from it.
- Then fill in the release notes, which start with empty headings. The website and the "new version" window in the apps read them once they have items in Turkish and English, in [this form](https://github.com/quietbox-dpi/quietbox-dpi.github.io/blob/main/AGENTS.md#release-notes): `- **Setup is faster:** any explanation`, with a bold title that makes sense alone. Nothing has to be changed on the website.
- Conventional Commits.
