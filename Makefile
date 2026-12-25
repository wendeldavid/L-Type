ZIP_NAME=game.love
FOLDERS=libs assets animations shaders
LUA_FILES=$(wildcard *.lua)

# Must match the LÖVE version used to test the game
LOVE_VERSION=11.5
LOVE_WIN=love-$(LOVE_VERSION)-win64
LOVE_WIN_URL=https://github.com/love2d/love/releases/download/$(LOVE_VERSION)/$(LOVE_WIN).zip
# Hotfix 11.5a: o embed 11.5 original nao carregava o game.love
LOVE_ANDROID_APK=love-11.5-android-embed.apk
LOVE_ANDROID_URL=https://github.com/love2d/love-android/releases/download/11.5a/$(LOVE_ANDROID_APK)
UBER_APK_SIGNER=uber-apk-signer-1.3.0.jar
UBER_APK_SIGNER_URL=https://github.com/patrickfav/uber-apk-signer/releases/download/v1.3.0/$(UBER_APK_SIGNER)
CACHE_DIR=.cache
DIST_DIR=dist
WIN_DIR=$(DIST_DIR)/windows
ANDROID_DIR=$(DIST_DIR)/android
ANDROID_DECODE=$(CACHE_DIR)/android-decoded
ANDROID_UNSIGNED=$(CACHE_DIR)/L-Type-unsigned.apk
ANDROID_KEYSTORE=$(CACHE_DIR)/android-debug.keystore
ANDROID_PACKAGE=org.ltype.game
# Snap do apktool nao le o framework em ~/.local/share
APKTOOL_FRAME=$(CACHE_DIR)/apktool-framework

.PHONY: package clean deploy windows android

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

android: package
	@echo "Building Android APK..."
	@command -v apktool >/dev/null || { echo "apktool is required to build the Android APK"; exit 1; }
	@command -v java >/dev/null || { echo "java is required to sign the Android APK"; exit 1; }
	@command -v keytool >/dev/null || { echo "keytool is required to create the Android debug keystore"; exit 1; }
	@mkdir -p $(CACHE_DIR) $(ANDROID_DIR) $(APKTOOL_FRAME)
	@test -f $(CACHE_DIR)/$(LOVE_ANDROID_APK) || wget -q -O $(CACHE_DIR)/$(LOVE_ANDROID_APK) $(LOVE_ANDROID_URL)
	@test -f $(CACHE_DIR)/$(UBER_APK_SIGNER) || wget -q -O $(CACHE_DIR)/$(UBER_APK_SIGNER) $(UBER_APK_SIGNER_URL)
	@test -f $(ANDROID_KEYSTORE) || keytool -genkeypair -keystore $(ANDROID_KEYSTORE) -alias androiddebugkey -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=L-Type Debug"
	@rm -rf $(ANDROID_DECODE) $(ANDROID_UNSIGNED) $(CACHE_DIR)/android-signed
	@apktool d -f -p $(APKTOOL_FRAME) -o $(ANDROID_DECODE) $(CACHE_DIR)/$(LOVE_ANDROID_APK)
	@mkdir -p $(ANDROID_DECODE)/assets
	@rm -rf $(ANDROID_DECODE)/assets/dexopt
	@cp $(ZIP_NAME) $(ANDROID_DECODE)/assets/game.love
	@python3 -c 'import sys,xml.etree.ElementTree as ET; ns="http://schemas.android.com/apk/res/android"; ET.register_namespace("android", ns); path=sys.argv[1]; package=sys.argv[2]; old="org.love2d.android"; tree=ET.parse(path); root=tree.getroot(); root.set("package", package); [(el.set("{%s}name" % ns, el.get("{%s}name" % ns).replace(old, package))) for el in root.iter() if el.get("{%s}name" % ns, "").startswith(old + ".") and "GameActivity" not in el.get("{%s}name" % ns, "")]; [(el.set("{%s}authorities" % ns, el.get("{%s}authorities" % ns).replace(old, package))) for el in root.iter() if el.get("{%s}authorities" % ns)]; app=root.find("application"); app.set("{%s}label" % ns, "L-Type"); act=app.find("activity"); act.set("{%s}label" % ns, "L-Type"); act.set("{%s}screenOrientation" % ns, "sensorLandscape"); tree.write(path, encoding="utf-8", xml_declaration=True)' "$(ANDROID_DECODE)/AndroidManifest.xml" "$(ANDROID_PACKAGE)"
	@apktool b -p $(APKTOOL_FRAME) -o $(ANDROID_UNSIGNED) $(ANDROID_DECODE)
	@java -jar $(CACHE_DIR)/$(UBER_APK_SIGNER) -a $(ANDROID_UNSIGNED) --ks $(ANDROID_KEYSTORE) --ksAlias androiddebugkey --ksPass android --ksKeyPass android -o $(CACHE_DIR)/android-signed
	@cp $(CACHE_DIR)/android-signed/L-Type-aligned-signed.apk $(ANDROID_DIR)/L-Type.apk
	@echo "Done: $(ANDROID_DIR)/L-Type.apk"
