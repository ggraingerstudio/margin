SHELL          := /bin/bash
PROJECT        := Margin.xcodeproj
SCHEME         := Margin
CONFIGURATION  ?= Debug
DERIVED_DATA   := build/DerivedData
APP            := $(DERIVED_DATA)/Build/Products/$(CONFIGURATION)/Margin.app
PACKAGES       := MarginKit MarginStore MarginDesign MarginMCP

.PHONY: tester-zip screenshots help bootstrap project build build-appstore smoke-appstore release-appstore test journeys check test-xcode test-kit test-linux lint format run tokens clean

help: ## List the make targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-12s %s\n", $$1, $$2}'

bootstrap: ## Install XcodeGen if needed and generate Margin.xcodeproj
	@command -v xcodegen >/dev/null || brew install xcodegen
	@$(MAKE) project

project: ## Regenerate Margin.xcodeproj from project.yml
	xcodegen generate --quiet

build: project ## Build the app
	set -o pipefail; xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIGURATION) \
		-derivedDataPath $(DERIVED_DATA) -destination 'platform=macOS' build | $(XCPRETTY)

build-appstore: project ## Build the App Store flavor (sandboxed), signed to run on this Mac only
	set -o pipefail; xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration AppStore \
		-derivedDataPath $(DERIVED_DATA) -destination 'platform=macOS' CODE_SIGN_IDENTITY=- build | $(XCPRETTY)

smoke-appstore: build-appstore ## Check the sandboxed build: sandbox on, server answers, bridge connects
	scripts/smoke-appstore.sh "$(DERIVED_DATA)/Build/Products/AppStore/Margin.app"

release-appstore: ## Archive the App Store flavor and upload it to TestFlight (needs your team and API key)
	scripts/release-appstore.sh

screenshots: build ## Save the App Store screenshots, on sample data, to build/screenshots
	scripts/screenshots.sh "$(APP)"

tester-zip: project ## Build a free, ad-hoc signed zip for a few testers (no Apple account needed)
	scripts/tester-build.sh

test: ## Run every package's tests with SwiftPM
	@set -e; for p in $(PACKAGES); do echo "==> $$p"; swift test --package-path Packages/$$p; done

journeys: ## Run the user-journey tests (capture, search, AI apps, undo) end to end
	swift test --package-path Packages/MarginMCP --filter JourneyTests

check: lint test build ## Everything before a commit: lint, every test, then a build

test-kit: ## Run only MarginKit's tests (fast; also runs on Linux)
	swift test --package-path Packages/MarginKit

test-linux: ## Run MarginKit's tests in a Linux container (needs Docker)
	docker run --rm -v "$(CURDIR)/Packages/MarginKit:/src" -w /src swift:6.4 \
		bash -c 'swift test --scratch-path /tmp/build'

test-xcode: project ## Run every test target through the Margin scheme (what CI runs)
	set -o pipefail; xcodebuild test -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS' \
		-derivedDataPath $(DERIVED_DATA) -resultBundlePath build/TestResults.xcresult | $(XCPRETTY)

lint: ## Check formatting and lint (SwiftFormat + SwiftLint), as CI does
	swiftformat --lint .
	swiftlint lint --strict

format: ## Apply SwiftFormat and SwiftLint autocorrections
	swiftformat .
	swiftlint lint --fix

run: build ## Build and launch Margin
	@pkill -x Margin 2>/dev/null || true
	open "$(APP)"

tokens: ## Regenerate Tokens.generated.swift from design/tokens.json
	swift scripts/sync-tokens.swift

clean: ## Remove build products and the generated project
	rm -rf build $(PROJECT)
	@for p in $(PACKAGES); do rm -rf Packages/$$p/.build; done

# Pipe xcodebuild through xcbeautify when it is installed.
XCPRETTY := $(shell command -v xcbeautify >/dev/null 2>&1 && echo xcbeautify || echo cat)
