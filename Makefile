# Override with a shell-quoted file list to check only changed Swift files.
SWIFT_FILES ?= .

.PHONY: setup lint format test test-docs test-linux test-macos test-ios test-ios-host test-swift test-tvos test-watchos test-all

setup:

	brew bundle install
	brew upgrade
	brew cleanup
	brew autoremove
	mint bootstrap
	lefthook install

lint: lint-workflows

	mint run --no-install realm/SwiftLint lint --config .swiftlint.yml --quiet --force-exclude $(SWIFT_FILES)

format:

	mint run --no-install nicklockwood/SwiftFormat $(SWIFT_FILES) --config .swiftformat --quiet
	mint run --no-install realm/SwiftLint lint --config .swiftlint.yml --fix --quiet --force-exclude $(SWIFT_FILES)

test-linux:
	docker run \
		--rm \
		-v "$(CURDIR):$(CURDIR)" \
		-w "$(CURDIR)" \
		swift:6.4 \
		bash -c 'swift test'

test-macos:
	set -o pipefail && \
	xcodebuild test \
		-scheme swift-snapshot-testing-Package \
		-destination platform="macOS" | mint run --no-install cpisciotta/xcbeautify -q

test-ios:
	set -o pipefail && \
	xcodebuild test \
		-scheme swift-snapshot-testing-Package \
		-destination platform="iOS Simulator,name=iPhone 18 Pro,OS=27.3" | mint run --no-install cpisciotta/xcbeautify -q

# Runs the key-window tests, which need a host application.
test-ios-host:
	cd Tests/HostApp && xcodegen generate --quiet
	set -o pipefail && \
	xcodebuild test \
		-project Tests/HostApp/HostApp.xcodeproj \
		-scheme HostAppTests \
		-destination platform="iOS Simulator,name=iPhone 18 Pro,OS=27.3" | mint run --no-install cpisciotta/xcbeautify -q

# Compiles the Swift samples of the documentation. On Linux, as in CI, only those without Apple's frameworks.
test-docs:
	Documentation/check-samples.py

test: test-swift

test-swift:
	set -o pipefail && \
	swift test | mint run --no-install cpisciotta/xcbeautify -q

test-tvos:
	set -o pipefail && \
	xcodebuild test \
		-scheme swift-snapshot-testing-Package \
		-destination platform="tvOS Simulator,name=Apple TV 4K (4th generation),OS=27.3" | mint run --no-install cpisciotta/xcbeautify -q

test-watchos:
	set -o pipefail && \
	xcodebuild test \
		-scheme swift-snapshot-testing-Package \
		-destination platform="watchOS Simulator,name=Apple Watch Series 12 (46mm),OS=27.3" | mint run --no-install cpisciotta/xcbeautify -q

test-all: test-swift test-macos test-ios test-ios-host test-tvos test-watchos test-linux

.PHONY: lint-workflows

lint-workflows:
	actionlint
