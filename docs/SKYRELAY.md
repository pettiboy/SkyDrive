# SkyRelay on your Mac and phone

Use your iPhone or Android phone to see your Mac, control the pointer and send live microphone audio. These steps are for the private SkyRelay builds. Public CrossDesk downloads have the original interface.

## Before you leave

1. Open SkyRelay on the Mac. Choose **Finish setup** if prompted. Allow Screen Recording for the picture and Accessibility for touch and keyboard control. Install **CrossDesk Microphone** from the permissions dialog and restart if requested.
2. Click **Sound settings** and select **CrossDesk Microphone** under Input. This changes the input for other apps that use the system default. Switch back to your normal mic when finished. If a Mac app lets you select its own input, you can choose the virtual mic there instead.
3. Leave SkyRelay running in ID mode. For a laptop, plug it in and keep the lid open. **Keep Mac awake** pauses idle system sleep until you turn it off or quit SkyRelay. It leaves screen locking and display sleep settings alone.
4. On your phone, review the network consent screen. ID mode uses CrossDesk’s default network service unless you configure another one. Enter the Mac’s nine-digit ID, leave **View only** off and tap **Connect**. Enter the connection password. Keep both details private. Use **Reconnect** on later visits.
5. Test once on mobile data while you’re still near the Mac. Check that you can reconnect after the screen locks. If your host requires someone to approve connections, plan for that before leaving.

## During a session

Drag the paper plane to move the controls. Tap it for the keyboard, settings, disconnect and the full session menu. The chevron folds the shortcuts away. Use **Advanced desktop** on the Mac to reach the original desktop features.

| Phone control | What it does |
| --- | --- |
| **Mic** | Requests permission and starts sharing. Wait for **Mic on**, speak and check the input meter in Sound settings. Tap again to stop. |
| **Skydive** | Sends Control + Space to the Mac. Check that Skydive opened. |
| **Voice** | Sends Command + D. Use it only when Skydive is active. Other apps can interpret this shortcut differently. |
| **Esc ×2** | Sends Escape twice. Use Skydive’s on-screen Stop if a text field has focus or the shortcut has no effect. This button leaves the mic setting alone. |

The shortcuts assume the [default Skydive bindings](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac). SkyRelay sends keystrokes and cannot tell which Mac app has focus. Live Skydive recognition through the virtual input still needs a physical-device test. Test with a harmless request before relying on it.

Mic sharing starts off. Switching to view-only mode, leaving the app or disconnecting stops it. If the bar is hidden, close the keyboard and session menus, check that the Mac picture is live and make sure View only is off. The full menu also has **Share microphone**. See [microphone troubleshooting](USER_GUIDE_EN.md#macos-virtual-microphone) if the meter stays flat.

## Build privately

Run `git submodule update --init --recursive` first. Use Xmake 3.1.1 or later. On macOS, put Python 3.12 with Meson, setuptools and wheel on PATH before starting the builds. Build one platform at a time or set a different XMAKE_GLOBALDIR per platform.

### Mac

From the repository root, follow the [Mac prerequisites](BUILD_EN.md#macos) and run these commands for Apple Silicon. For Intel, use pkg_x64.sh instead.

```sh
export MACOSX_DEPLOYMENT_TARGET=14.0
xmake f -c -m release --target_minver=14.0 --CROSSDESK_VERSION=1.7.12 --USE_CUDA=false -y
xmake b crossdesk
SKYRELAY_APP_ONLY=1 bash apps/desktop/scripts/macos/pkg_arm64.sh 1.7.12
```

The app-only build produces `build/SkyRelay.app` with local ad-hoc signing by default. The bundled audio driver, executable and some settings retain CrossDesk names. Quit CrossDesk before testing. The regular upstream installer targets CrossDesk, so use the app-only command above for SkyRelay.

### Android

Use the [Android toolchain](../apps/android/README.md) with JDK 17, SDK 36.1 and NDK 28.2.13676358. From `apps/android`, run `./gradlew :app:assembleDebug`. The arm64 test package is `app/build/outputs/apk/debug/app-debug.apk`.

If CMake links Homebrew’s macOS JPEG library into Android libyuv, put the following executable named `cmake` in a temporary folder at the front of PATH for this build. Adjust the Homebrew path for your machine.

```sh
#!/bin/sh
case "$PWD:$1" in
  *libyuv*:--*|*libyuv*:-E) ;;
  *libyuv*) exec /opt/homebrew/bin/cmake -DCMAKE_DISABLE_FIND_PACKAGE_JPEG=ON "$@" ;;
esac
exec /opt/homebrew/bin/cmake "$@"
```

### iPhone

Open [CrossDeskMobile.xcodeproj](../apps/ios/CrossDeskMobile.xcodeproj) in Xcode. Select your own team for a physical iPhone. See the [iOS build guide](../apps/ios/README.md) for native dependencies. For an Apple Silicon simulator, use the arm64 architecture to match the bundled libraries.

```sh
xcodebuild -project apps/ios/CrossDeskMobile.xcodeproj -scheme CrossDeskMobile \
  -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGN_IDENTITY=- build
```
