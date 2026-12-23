APP_NAME := OneclickAI
APP_BUNDLE := Build/$(APP_NAME).app

.PHONY: build cli check-cli check-package integration benchmark-text benchmark-stream exercise-text device-check universal run test benchmark icon screenshots verify source-archive install clean

build: Build/OneclickAI.icns
	swift build -c release
	bash Scripts/package_app.sh

cli:
	swift build -c release --product oneclick

check-cli: cli
	python3 Scripts/check_cli.py "$$(swift build -c release --show-bin-path)/oneclick"

check-package: source-archive
	python3 Scripts/check_package.py

integration:
	python3 Scripts/check_loopback.py

benchmark-text:
	bash Scripts/benchmark_text.sh

benchmark-stream:
	bash Scripts/benchmark_stream.sh

EXERCISE_SECONDS ?= 10
exercise-text:
	mkdir -p .build
	swiftc -swift-version 6 -O -whole-module-optimization Sources/OneclickCore/*.swift Scripts/ExerciseText.swift -o .build/exercise-text
	.build/exercise-text $(EXERCISE_SECONDS)

device-check:
	ONECLICK_DEVICE_CHECK=1 swift test --disable-xctest --no-parallel --filter deviceModelHardwareCheck

universal: Build/OneclickAI.icns
	bash Scripts/package_app.sh --universal
	bash Scripts/verify_bundle.sh Build/Universal/$(APP_NAME).app

icon: Build/OneclickAI.icns

screenshots: icon
	ONECLICK_RENDER_DOCS=1 ONECLICK_DOC_LANGUAGE=en swift test --disable-xctest --no-parallel --filter renderDocumentationImages
	ONECLICK_RENDER_DOCS=1 ONECLICK_DOC_LANGUAGE=zh-Hans swift test --disable-xctest --no-parallel --filter renderDocumentationImages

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
	python3 Scripts/check_cli.py "$$(swift build -c release --show-bin-path)/oneclick"
	bash Scripts/verify_bundle.sh $(APP_BUNDLE)

source-archive:
	python3 Scripts/source_archive.py

install: build
	@test ! -e /Applications/$(APP_NAME).app || { echo "Move the existing app out of /Applications before installing."; exit 1; }
	ditto $(APP_BUNDLE) /Applications/$(APP_NAME).app

clean:
	rm -rf .build Build
