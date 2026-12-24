export PATH := $(HOME)/.local/opt/swift-6.4.4/usr/bin:$(HOME)/.local/bin:$(PATH)

ipa: rust
	xtool dev build --configuration release --ipa

# build, sign and install on the connected iPhone (run `xtool setup` once first)
run: rust
	xtool dev run --configuration release

rust:
	IPHONEOS_DEPLOYMENT_TARGET=15.0 cargo build --release --manifest-path rust/Cargo.toml --target aarch64-apple-ios

.PHONY: ipa run rust
