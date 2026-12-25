# L-Type

L-Type is an R-Type clone developed in Lua using the [Love2D](https://love2d.org/) framework.

## Libraries used (folder `libs/`)

- **anim8**: Sprite animation library for Love2D. [anim8](https://github.com/kikito/anim8)
- **hump**: Utility collection for Love2D games (gamestate, timer, vector, camera, etc). [hump](https://github.com/vrld/hump)
- **Simple-Tiled-Implementation (STI)**: Tiled map loader and renderer for Love2D. [STI](https://github.com/karai17/Simple-Tiled-Implementation)
- **windfield**: Physics module for Love2D, simplifies Box2D usage. [windfield](https://github.com/SSYGEN/windfield)

All libraries are included in the project's `libs/` folder.

## How to run

1. Install Love2D on your system.
2. Run the project with:
	```bash
	love .
	```

## How to package

To create a `.love` file, run `make`. This will package `game.love` locally.

To build a Windows executable, run `make windows`. The output is `dist/windows/L-Type.exe` and `dist/L-Type-windows.zip`.

To build an Android APK, run `make android`. This needs `apktool`, Java, and `keytool`. The output is `dist/android/L-Type.apk`, signed with a debug key for sideload. Install it with `adb install dist/android/L-Type.apk`, or copy the APK to the device and allow installs from unknown sources.

## Copy to R36S

If you develop on linux, and want to install this game on R36S partition, just run `make deploy`

## Copy to Nintendo Switch homebrew

This port is possible due to [nx-port](https://github.com/retronx-team/love-nx).

To run this game in Switch, first need to install the nx-port. Visit the release page and download the `.nro`, then copy to `switch` folder inside SD card. Then build this repo and copy the `game.love` in the same folder.
