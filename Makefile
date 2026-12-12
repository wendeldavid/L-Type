ZIP_NAME=game.love
FOLDERS=libs assets animations shaders
LUA_FILES=$(wildcard *.lua)

# Must match the LÖVE version used to test the game
LOVE_VERSION=11.5
LOVE_WIN=love-$(LOVE_VERSION)-win64
LOVE_WIN_URL=https://github.com/love2d/love/releases/download/$(LOVE_VERSION)/$(LOVE_WIN).zip
CACHE_DIR=.cache
DIST_DIR=dist
WIN_DIR=$(DIST_DIR)/windows

.PHONY: package clean deploy windows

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
