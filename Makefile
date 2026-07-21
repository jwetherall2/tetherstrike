.PHONY: build check quick-check xcode-test run regenerate-content release-app

build:
	swift build

quick-check:
	swift run -c release TetherstrikeCoreChecks

check:
	swift run -c release TetherstrikeCoreChecks --campaign

xcode-test:
	xcrun --find xcodebuild
	swift test

run:
	swift run Tetherstrike

regenerate-content:
	swift Scripts/generate-content.swift

release-app:
	Scripts/build-app-bundle.sh
