APP_NAME := OneclickAI
APP_BUNDLE := Build/$(APP_NAME).app
CLI := Build/bin/oneclick
PREFIX ?= $(value HOME)/.local

# Expand defaults in this file, but keep dollar signs in paths supplied
# by callers. Pass the paths through the environment to preserve quotes.
path_value = $(if $(filter file,$(origin $(1))),$($(1)),$(value $(1)))

ifneq ($(shell uname -s),Darwin)
.DEFAULT_GOAL := cli
endif

define stage_cli
	mkdir -p Build/bin
	install -m 755 "$$(swift build -c release --show-bin-path)/oneclick" "$(CLI)"
endef

.PHONY: build cli check-cli check-package check-replays demo check-demo benchmarks-page portable test-portable verify-portable check-portable integration benchmark-text benchmark-stream benchmark-workbench benchmark-draft benchmark-preview exercise-text exercise-review device-check universal run test test-release benchmark icon screenshots screenshots-review screenshots-portable verify source-archive verify-source install install-cli clean

build: Build/OneclickAI.icns
	swift build -c release
	$(stage_cli)
	bash Scripts/package_app.sh

cli:
	swift build -c release --product oneclick
	$(stage_cli)

check-cli: cli
	python3 -X utf8 Scripts/check_cli.py "$(CLI)"

benchmarks-page:
	python3 -IB Demo/Benchmarks/build.py

demo: benchmarks-page
	python3 -IB Demo/build.py

check-demo:
	python3 -IB Demo/Benchmarks/build.py --check
	python3 -IB Demo/build.py --check

# The WebAssembly SDK is needed only to build a new reviewer.
# A downloaded reviewer can be checked with native Swift, Python and Node.
PORTABLE_HTML ?= Build/Portable/OneclickAI-$(shell cat VERSION)-offline.html
PORTABLE_CASES ?= 20000

portable:
	python3 -IB Portable/build.py

verify-portable screenshots-portable check-portable: export REVIEW_HTML = $(call path_value,PORTABLE_HTML)

verify-portable: | $(if $(filter portable,$(MAKECMDGOALS)),portable)
	python3 -IB Portable/build.py --verify "$$REVIEW_HTML"

screenshots-portable: | $(if $(filter portable,$(MAKECMDGOALS)),portable)
	python3 -IB Portable/build.py --screenshots "$$REVIEW_HTML"

test-portable:
	python3 -IB Portable/Tests/test_release.py
	node --check Portable/compare.js
	node --check Portable/engine.js
	node --check Portable/edit.js
	node --check Portable/Tests/page.js
	node --test Portable/Tests/parity.test.mjs

check-portable: verify-portable test-portable
	node --max-old-space-size=192 Portable/Tests/parity.mjs --source . --html "$$REVIEW_HTML" \
		--pin Portable/engine.sha256 --cases "$(PORTABLE_CASES)"

check-package: source-archive demo
	python3 Scripts/check_package.py

integration:
	python3 Scripts/check_loopback.py

benchmark-text:
	bash Scripts/benchmark_text.sh

benchmark-stream:
	bash Scripts/benchmark_stream.sh

benchmark-workbench:
	@python3 Scripts/benchmark_workbench.py

benchmark-draft:
	@python3 -B Scripts/benchmark_draft.py

benchmark-preview:
	@python3 -B Scripts/benchmark_draft.py --preview

EXERCISE_SECONDS ?= 10
.build/exercise-text: $(wildcard Sources/OneclickCore/*.swift) Scripts/ExerciseText.swift Makefile
	mkdir -p .build
	swiftc -swift-version 6 -O -whole-module-optimization $(filter %.swift,$^) -o $@

.build/exercise-review: $(wildcard Sources/OneclickReview/*.swift) Scripts/ExerciseReview.swift Makefile
	mkdir -p .build
	swiftc -swift-version 6 -O -whole-module-optimization $(filter %.swift,$^) -o $@

exercise-text: .build/exercise-text
	$< $(EXERCISE_SECONDS)

exercise-review: .build/exercise-review
	$< $(EXERCISE_SECONDS)

check-replays: .build/exercise-text .build/exercise-review
	.build/exercise-text --check
	.build/exercise-review --check

device-check:
	ONECLICK_DEVICE_CHECK=1 swift test --disable-xctest --no-parallel --filter deviceModelHardwareCheck

universal: Build/OneclickAI.icns
	bash Scripts/package_app.sh --universal
	bash Scripts/verify_bundle.sh Build/Universal/$(APP_NAME).app

icon: Build/OneclickAI.icns

screenshots-review: cli
	swift -swift-version 6 Scripts/render_review.swift

screenshots: icon screenshots-review
	ONECLICK_RENDER_DOCS=1 ONECLICK_DOC_LANGUAGE=en swift test --disable-xctest --no-parallel --filter renderDocumentationImages
	ONECLICK_RENDER_DOCS=1 ONECLICK_DOC_LANGUAGE=zh-Hans swift test --disable-xctest --no-parallel --filter renderDocumentationImages

Build/OneclickAI.icns: Scripts/render_icon.swift
	swift Scripts/render_icon.swift
	iconutil -c icns -o $@ Build/OneclickAI.iconset

run: build
	open "$(APP_BUNDLE)" --args --workbench

# Keep independent tests from competing for AppKit's main actor on CI.
# Provider scheduling, cancellation and stream concurrency still run inside tests.
test:
	swift test --disable-xctest --no-parallel

# Resource lookup and optimizer behavior can differ in the packaged configuration.
test-release:
	swift test --disable-xctest -c release --no-parallel

benchmark:
	ONECLICK_BENCHMARK=1 swift test --disable-xctest -c release --no-parallel --filter benchmark

verify: test build test-release
	python3 -X utf8 Scripts/check_cli.py "$(CLI)"
	bash Scripts/verify_bundle.sh $(APP_BUNDLE)

# If both checks were requested, validate the staged pair before either
# target replaces a previous build. Also avoid competing writes with make -j.
ifneq ($(filter verify-source,$(MAKECMDGOALS)),)
source-archive: verify-source
else
source-archive:
	python3 Scripts/source_archive.py
endif

verify-source:
	python3 Scripts/verify_source.py --build

install: build
	@test ! -e /Applications/$(APP_NAME).app || { echo "Move the existing app out of /Applications before installing."; exit 1; }
	ditto $(APP_BUNDLE) /Applications/$(APP_NAME).app

install-cli: export INSTALL_PREFIX = $(call path_value,PREFIX)
install-cli: cli
	@test ! -e "$$INSTALL_PREFIX/bin/oneclick" && test ! -L "$$INSTALL_PREFIX/bin/oneclick" || { echo "An existing oneclick is already in $$INSTALL_PREFIX/bin."; exit 1; }
	mkdir -p "$$INSTALL_PREFIX/bin"
	install -m 755 "$(CLI)" "$$INSTALL_PREFIX/bin/oneclick"

# Keep release archives and other user files under Build intact.
clean:
	rm -rf .build Examples/.build Build/OneclickAI.iconset Build/OneclickAI.icns $(APP_BUNDLE) Build/Universal/$(APP_NAME).app Build/Preview/$(APP_NAME).app
	rm -f "$(CLI)"
