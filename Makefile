.PHONY: build check quick-check integration-check resource-check xcode-test run regenerate-content release-app

build:
	swift build

quick-check:
	swift run -c release TetherstrikeCoreChecks

check:
	swift run -c release TetherstrikeCoreChecks --campaign
	swift run -c release TetherstrikeIntegrationChecks
	swift run -c release TetherstrikeResourceChecks

integration-check:
	swift run -c release TetherstrikeIntegrationChecks

resource-check:
	swift run -c release TetherstrikeResourceChecks

xcode-test:
	xcrun --find xcodebuild
	swift test

run:
	swift run Tetherstrike

regenerate-content:
	swift Scripts/generate-content.swift

release-app:
	Scripts/build-app-bundle.sh
