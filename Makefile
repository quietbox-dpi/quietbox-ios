export PATH := $(HOME)/.local/opt/swift-6.4.4/usr/bin:$(HOME)/.local/bin:$(PATH)

# PAID=1 builds with the tunnel extension. xtool only reads xtool.yml, so it is swapped in and back.
ifdef PAID
USE_CONFIG = cp xtool.yml xtool.free.bak && trap 'mv xtool.free.bak xtool.yml' EXIT INT TERM && cp xtool.paid.yml xtool.yml &&
else
USE_CONFIG =
endif

ipa: lib
	$(USE_CONFIG) xtool dev build --configuration release --ipa

# build, sign and install on the connected iPhone (run `xtool setup` once first)
run: lib
ifdef PAID
	@echo "xtool cannot sign the Network Extension entitlement; see README.md (Paid build)" >&2; exit 1
else
	xtool dev run --configuration release
endif

lib:
	./scripts/build-ios-lib.sh

test:
	cargo test --manifest-path quietbox-ffi/Cargo.toml
	mkdir -p .build
	swiftc Sources/QuietboxApp/Accent.swift scripts/accent-check/main.swift -o .build/accent-check
	.build/accent-check

.PHONY: ipa run lib test
