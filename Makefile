ZIP_NAME=game.love
FOLDERS=libs assets animations shaders
LUA_FILES=$(wildcard *.lua)

# Must match the LÖVE version used to test the game
LOVE_VERSION=11.5
LOVE_WIN=love-$(LOVE_VERSION)-win64
LOVE_WIN_URL=https://github.com/love2d/love/releases/download/$(LOVE_VERSION)/$(LOVE_WIN).zip
LOVE_MAC=love-$(LOVE_VERSION)-macos
LOVE_MAC_URL=https://github.com/love2d/love/releases/download/$(LOVE_VERSION)/$(LOVE_MAC).zip
CACHE_DIR=.cache
DIST_DIR=dist
WIN_DIR=$(DIST_DIR)/windows
MAC_DIR=$(DIST_DIR)/macos
MAC_APP=$(MAC_DIR)/L-Type.app

.PHONY: package clean deploy windows macos

package: clean
	zip -r $(ZIP_NAME) $(LUA_FILES) $(FOLDERS)

clean:
	@echo "Cleaning up..."
	@rm -f $(ZIP_NAME)
	@rm -rf $(DIST_DIR)

deploy: package
	@echo "Deploying in R36s Love2D folder..."
	@sudo mkdir -p /mnt/love

	@sudo mount /dev/sda3 /mnt/love

	@cp game.love /mnt/love/love2d
	@mv /mnt/love/love2d/game.love /mnt/love/love2d/L-Type.love

	@sudo umount /mnt/love

	@echo "=========================== IMPORTANT ==========================="
	@echo "Rememeber to unmount from Ubuntu"

windows: package
	@echo "Building Windows executable..."
	@mkdir -p $(CACHE_DIR)
	@test -f $(CACHE_DIR)/$(LOVE_WIN).zip || wget -q -O $(CACHE_DIR)/$(LOVE_WIN).zip $(LOVE_WIN_URL)
	@rm -rf $(CACHE_DIR)/$(LOVE_WIN) $(WIN_DIR)
	@unzip -q $(CACHE_DIR)/$(LOVE_WIN).zip -d $(CACHE_DIR)
	@mkdir -p $(WIN_DIR)
	@cat $(CACHE_DIR)/$(LOVE_WIN)/love.exe $(ZIP_NAME) > $(WIN_DIR)/L-Type.exe
	@cp $(CACHE_DIR)/$(LOVE_WIN)/*.dll $(CACHE_DIR)/$(LOVE_WIN)/license.txt $(WIN_DIR)/
	@rm -f $(DIST_DIR)/L-Type-windows.zip
	@cd $(DIST_DIR) && zip -qr L-Type-windows.zip windows
	@echo "Done: $(WIN_DIR)/L-Type.exe and $(DIST_DIR)/L-Type-windows.zip"

macos: package
	@echo "Building macOS application..."
	@mkdir -p $(CACHE_DIR)
	@test -f $(CACHE_DIR)/$(LOVE_MAC).zip || wget -q -O $(CACHE_DIR)/$(LOVE_MAC).zip $(LOVE_MAC_URL)
	@rm -rf $(CACHE_DIR)/$(LOVE_MAC) $(MAC_DIR)
	@mkdir -p $(CACHE_DIR)/$(LOVE_MAC) $(MAC_DIR)
	@unzip -q $(CACHE_DIR)/$(LOVE_MAC).zip -d $(CACHE_DIR)/$(LOVE_MAC)
	@cp -a $(CACHE_DIR)/$(LOVE_MAC)/love.app $(MAC_APP)
	@cp $(ZIP_NAME) $(MAC_APP)/Contents/Resources/$(ZIP_NAME)
	@chmod +x $(MAC_APP)/Contents/MacOS/love
	@python3 -c 'import plistlib,sys; p=sys.argv[1]; fh=open(p,"rb"); info=plistlib.load(fh); fh.close(); info["CFBundleIdentifier"]="org.ltype.game"; info["CFBundleName"]="L-Type"; info.pop("UTExportedTypeDeclarations",None); fh=open(p,"wb"); plistlib.dump(info,fh); fh.close()' "$(MAC_APP)/Contents/Info.plist"
	@rm -f $(DIST_DIR)/L-Type-macos.zip
	@cd $(MAC_DIR) && zip -qry ../L-Type-macos.zip L-Type.app
	@echo "Done: $(MAC_APP) and $(DIST_DIR)/L-Type-macos.zip"
