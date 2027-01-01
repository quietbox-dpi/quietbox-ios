export PATH := $(HOME)/.local/opt/swift-6.4.4/usr/bin:$(HOME)/.local/bin:$(PATH)

# PAID=1 builds with the tunnel extension. xtool only reads xtool.yml, so it is swapped in and back.
ifdef PAID
USE_CONFIG = cp xtool.yml xtool.free.bak && trap 'mv xtool.free.bak xtool.yml' EXIT INT TERM && cp xtool.paid.yml xtool.yml &&
else
USE_CONFIG =
endif

ifeq ($(shell uname),Darwin)
# with Xcode; the project builds the Rust library itself
SCHEME = $(if $(PAID),QuietboxPaid,Quietbox)
IPA = quietbox-$(if $(PAID),paid,local-proxy).ipa

ipa:
	xcodegen
	xcodebuild -project Quietbox.xcodeproj -scheme $(SCHEME) -configuration Release -sdk iphoneos -derivedDataPath build/xcode \
		-quiet CODE_SIGNING_ALLOWED=NO $(if $(VERSION),MARKETING_VERSION=$(VERSION:v%=%)) build
	rm -rf build/Payload build/$(IPA)
	mkdir build/Payload
	cp -R build/xcode/Build/Products/Release-iphoneos/$(SCHEME).app build/Payload/
ifdef PAID
	# ad hoc, with no certificate: it only records which entitlements to sign with
	codesign -f -s - --entitlements Support/Paid.entitlements build/Payload/$(SCHEME).app/PlugIns/QuietboxTunnel.appex
	codesign -f -s - build/Payload/$(SCHEME).app/PlugIns/QuietboxControl.appex
	codesign -f -s - --entitlements Support/Paid.entitlements build/Payload/$(SCHEME).app
endif
	cd build && zip -qry $(IPA) Payload
else
ipa: lib
	$(USE_CONFIG) xtool dev build --configuration release --ipa
endif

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
	swiftc Sources/QuietboxApp/Version.swift scripts/version-check/main.swift -o .build/version-check
	.build/version-check

.PHONY: ipa run lib test
