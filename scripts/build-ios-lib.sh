#!/bin/sh
# Builds libquietbox_ffi.a for iPhone and stages it for SwiftPM and Xcode. `build-ios-lib.sh check` only type-checks.
set -eu
cd "$(dirname "$0")/.."
target=aarch64-apple-ios
if [ "${PLATFORM_NAME:-}" = iphonesimulator ]; then target=aarch64-apple-ios-sim; fi # set by Xcode
sdk="${IOS_SDK:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk}"

rustup target list --installed | grep -qx "$target" || { echo "missing Rust target: rustup target add $target" >&2; exit 1; }
export IPHONEOS_DEPLOYMENT_TARGET=15.0
if [ "$(uname)" = Darwin ]; then
    # Homebrew's rustup keeps cargo off the PATH. The SDK and clang are found through xcrun.
    cargo=$(rustup which cargo)
    export PATH="${cargo%/*}:$PATH"
else
    [ -d "$sdk" ] || { echo "missing iOS SDK at $sdk: run 'xtool sdk install', or set IOS_SDK" >&2; exit 1; }
    for tool in clang llvm-ar; do
        command -v "$tool" >/dev/null || { echo "missing tool: $tool (needed to compile aws-lc for iOS)" >&2; exit 1; }
    done

    export SDKROOT="$sdk" # otherwise cc asks xcrun, which Linux does not have
    export CC_aarch64_apple_ios=clang AR_aarch64_apple_ios=llvm-ar
    export CFLAGS_aarch64_apple_ios="--target=arm64-apple-ios15.0 -isysroot $sdk"
fi

if [ "${1:-build}" = check ]; then
    exec cargo check --manifest-path quietbox-ffi/Cargo.toml --target "$target"
fi
cargo build --release --manifest-path quietbox-ffi/Cargo.toml --target "$target"
mkdir -p Sources/QuietboxFFI/include Sources/QuietboxFFI/lib
cp quietbox-ffi/include/quietbox_ffi.h quietbox-ffi/include/module.modulemap Sources/QuietboxFFI/include/
cp "quietbox-ffi/target/$target/release/libquietbox_ffi.a" Sources/QuietboxFFI/lib/
