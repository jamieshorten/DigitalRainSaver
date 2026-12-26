# Requires full Xcode (not just the Command Line Tools). If `xcodebuild` complains, either run
# `sudo xcode-select -s /Applications/Xcode.app` or prefix commands with
# `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

XCODEBUILD = xcodebuild -project DigitalRainSaver.xcodeproj -derivedDataPath build -quiet
PRODUCTS = build/Build/Products/Release
SAVER = Digital Rain.saver
INSTALL_DIR = $(HOME)/Library/Screen Savers

.PHONY: saver preview run test install uninstall project clean hooks icon

saver:
	$(XCODEBUILD) -scheme DigitalRain -configuration Release build

preview:
	$(XCODEBUILD) -scheme DigitalRainPreview -configuration Release build

run: preview
	open "$(PRODUCTS)/Digital Rain Preview.app"

test:
	$(XCODEBUILD) -scheme DigitalRainTests -destination 'platform=macOS' test

install: saver
	mkdir -p "$(INSTALL_DIR)"
	rm -rf "$(INSTALL_DIR)/$(SAVER)"
	cp -R "$(PRODUCTS)/$(SAVER)" "$(INSTALL_DIR)/"
	-killall legacyScreenSaver 2>/dev/null
	@echo "Installed. Choose Digital Rain in System Settings > Screen Saver."

uninstall:
	rm -rf "$(INSTALL_DIR)/$(SAVER)"

# Regenerate the Xcode project from project.yml (needs XcodeGen: brew install xcodegen)
project:
	xcodegen generate

clean:
	rm -rf build

# Checks commit messages as you write them (see CONTRIBUTING.md)
hooks:
	git config core.hooksPath .githooks
	@echo "Commit messages will now be checked."

# Redraws the preview app's icon from the rain itself. Change the options below (or the
# frame count, for a different moment) to get a different icon.
icon: preview
	"$(PRODUCTS)/Digital Rain Preview.app/Contents/MacOS/Digital Rain Preview" \
		--snapshot build/icon-rain.png --frames 420 --size 824x824 \
		--json '{"numColumns":11,"bloomStrength":0.9,"resolution":1}'
	swift scripts/make-icon.swift build/icon-rain.png Resources/Preview.xcassets/AppIcon.appiconset
