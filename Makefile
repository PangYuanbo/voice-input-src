APP_NAME    := VoiceInput
BUNDLE_ID   := com.yetone.voiceinput
CONFIG      := release
BUILD_DIR   := .build
APP_BUNDLE  := $(APP_NAME).app
APP_OUT     := $(BUILD_DIR)/$(APP_BUNDLE)
BIN_PATH    := $(BUILD_DIR)/arm64-apple-macosx/$(CONFIG)/$(APP_NAME)
INSTALL_DIR := /Applications

.PHONY: all build app run install clean sign

all: app

build:
	swift build -c $(CONFIG) --arch arm64

app: build
	@echo "==> Packaging $(APP_BUNDLE)"
	@rm -rf $(APP_OUT)
	@mkdir -p $(APP_OUT)/Contents/MacOS
	@mkdir -p $(APP_OUT)/Contents/Resources
	@cp Info.plist $(APP_OUT)/Contents/Info.plist
	@cp $(BIN_PATH) $(APP_OUT)/Contents/MacOS/$(APP_NAME)
	@chmod +x $(APP_OUT)/Contents/MacOS/$(APP_NAME)
	@$(MAKE) sign

sign:
	@echo "==> Ad-hoc signing $(APP_OUT)"
	@codesign --force --deep --sign - --options runtime \
		--entitlements Entitlements.plist \
		$(APP_OUT) 2>/dev/null || \
	codesign --force --deep --sign - $(APP_OUT)

run: app
	@echo "==> Running $(APP_BUNDLE)"
	@open $(APP_OUT)

install: app
	@echo "==> Installing to $(INSTALL_DIR)/$(APP_BUNDLE)"
	@rm -rf $(INSTALL_DIR)/$(APP_BUNDLE)
	@cp -R $(APP_OUT) $(INSTALL_DIR)/

clean:
	swift package clean
	rm -rf $(BUILD_DIR)
