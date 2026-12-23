APP_NAME := OneclickAI
APP_BUNDLE := Build/$(APP_NAME).app

.PHONY: build universal run test benchmark icon screenshots verify source-archive install clean

build: Build/OneclickAI.icns
	swift build -c release
	bash Scripts/package_app.sh

universal: Build/OneclickAI.icns
	bash Scripts/package_app.sh --universal
	bash Scripts/verify_bundle.sh Build/Universal/$(APP_NAME).app

icon: Build/OneclickAI.icns

screenshots: icon
	ONECLICK_RENDER_DOCS=1 swift test --disable-xctest --no-parallel --filter renderDocumentationImages

Build/OneclickAI.icns: Scripts/render_icon.swift
	swift Scripts/render_icon.swift
	iconutil -c icns -o $@ Build/OneclickAI.iconset

run: build
	open $(APP_BUNDLE)

test:
	swift test --disable-xctest

benchmark:
	ONECLICK_BENCHMARK=1 swift test --disable-xctest -c release --no-parallel --filter benchmark

verify: test build
	bash Scripts/verify_bundle.sh $(APP_BUNDLE)

source-archive:
	python3 Scripts/source_archive.py

install: build
	@test ! -e /Applications/$(APP_NAME).app || { echo "Move the existing app out of /Applications before installing."; exit 1; }
	ditto $(APP_BUNDLE) /Applications/$(APP_NAME).app

clean:
	rm -rf .build Build
