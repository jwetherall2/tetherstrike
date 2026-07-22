UI_DERIVED_DATA_PATH ?= /tmp/tetherstrike-xcode-ui-$(shell id -u)

.PHONY: build check quick-check integration-check resource-check snapshot-check xcode-test ui-test run regenerate-content texture-atlases release-app release-dmg release-verify qualification-report notarize-release

build:
	swift build

quick-check:
	swift run -c release TetherstrikeCoreChecks

check:
	swift run -c release TetherstrikeCoreChecks --campaign
	swift run -c release TetherstrikeIntegrationChecks
	swift run -c release TetherstrikeResourceChecks
	swift run -c release TetherstrikeSnapshotChecks

integration-check:
	swift run -c release TetherstrikeIntegrationChecks

resource-check:
	swift run -c release TetherstrikeResourceChecks

snapshot-check:
	swift run -c release TetherstrikeSnapshotChecks

xcode-test:
	xcrun --find xcodebuild >/dev/null
	swift test
	$(MAKE) ui-test

ui-test:
	xcodebuild -quiet -project Tetherstrike.xcodeproj -scheme Tetherstrike-UI -destination 'platform=macOS,arch=arm64' -derivedDataPath '$(UI_DERIVED_DATA_PATH)' test

run:
	swift run Tetherstrike

regenerate-content:
	swift Scripts/generate-content.swift

texture-atlases:
	Scripts/build-texture-atlases.sh

release-app:
	Scripts/build-app-bundle.sh

release-dmg: release-app
	Scripts/build-dmg.sh
	Scripts/verify-release-artifacts.sh

release-verify:
	Scripts/verify-release-artifacts.sh

qualification-report:
	Scripts/collect-qualification-report.sh

notarize-release: release-dmg
	Scripts/notarize-release.sh
