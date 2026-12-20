PROJECT := XDRBoost.xcodeproj
SCHEME := XDRBoost
BUILD_DIR := build
APP := $(BUILD_DIR)/Build/Products/Release/XDRBoost.app
INSTALL_APP := /Applications/XDRBoost.app
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

.PHONY: all project build metadata install run clean

all: build

project:
	xcodegen generate

metadata: build
	rm -rf Resources/Metadata.appintents
	cp -R $(APP)/Contents/PlugIns/XDRBoostWidget.appex/Contents/Resources/Metadata.appintents Resources/Metadata.appintents

build: $(PROJECT)
	xcodebuild \
		-project $(PROJECT) \
		-scheme $(SCHEME) \
		-configuration Release \
		-derivedDataPath $(BUILD_DIR) \
		-allowProvisioningUpdates \
		build

install: build
	-pkill -x XDRBoost 2>/dev/null || true
	rm -rf $(INSTALL_APP)
	cp -R $(APP) $(INSTALL_APP)
	$(LSREGISTER) -f $(INSTALL_APP)
	pluginkit -a $(INSTALL_APP)/Contents/PlugIns/XDRBoostWidget.appex
	open $(INSTALL_APP)

run: build
	open $(APP)

clean:
	rm -rf $(BUILD_DIR)
