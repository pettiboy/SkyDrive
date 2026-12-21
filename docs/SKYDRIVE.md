# SkyDrive on Mac, Android and iOS

Use [SkyDrive 1.7.16 for Mac](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.16) and [1.7.15 for mobile](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.15) for one-tap reconnection and phone microphone controls.

The Mac preview targets Apple silicon and macOS 14 or later. Tests ran on macOS 26 only. Some linked libraries were compiled for macOS 26, so compatibility with earlier versions is unverified. It is ad hoc signed and unnotarized. The optional microphone installer is unsigned. macOS may block either one. Open the [DMG](https://github.com/pettiboy/SkyDrive/releases/download/v1.7.16/SkyDrive-1.7.16-mac-arm64-adhoc.dmg), drag SkyDrive to Applications, then open it from Applications. If Apple cannot verify the app, choose **Done** and review [Apple’s guidance](https://support.apple.com/en-us/102445). Only approve an exception for a copy you trust. Stop if macOS reports malware or damage. The Android APK is release-signed for ARM64 devices running Android 8 or later. The iOS developer ZIP requires signing and provisioning before installation.

## First connection

1. Open SkyDrive on the Mac. Allow **Screen Recording** to share the display. If macOS asks you to quit and reopen, do that before pairing. **Accessibility** enables the pointer and keyboard. Choose **Continue with view only** to skip control.
   - In either permission list, turn on **SkyDrive** if it’s already there. If it’s missing, drag the **SkyDrive** row from the setup guide into the list or click **+** and choose SkyDrive from Applications. Leave **Skydive** unchanged.
   - On macOS 15 or later, **Show pairing code** also checks whether SkyDrive can connect directly on the local network. Use **Check now** to test earlier. The check does not send data to another device. Pairing can continue over the internet.
   - macOS normally prompts only on the first local connection attempt. If it reports a block, choose **Review** and check **System Settings → Privacy & Security → Local Network → SkyDrive**. Return to SkyDrive to check again. If the network is unavailable, reconnect to Wi-Fi or Ethernet and choose **Try again**. The app reports whether a local connection is available at the time of the check.
   - **Mac microphone** requests permission to use Mac input. It is optional and separate from receiving a phone microphone. The request itself does not capture audio.
   - To revisit these controls, open **Settings → Permissions and audio → Review**. A previous build may appear as SkyRelay in Privacy & Security. Both use `io.github.pettiboy.skyrelay`. Leave Skydive’s separate permissions alone.
2. Review **Phone microphone**. If needed, choose **Install driver** to open the included CrossDesk Microphone installer. It needs Mac administrator approval. You can skip audio and keep sharing the desktop.
3. If the driver is installed but missing from the audio device list, choose **Review**. Restarting Mac audio interrupts all audio and could end an active call. Choose **Later** to keep working. Restart the whole Mac only if the installer asks. SkyDrive never starts a restart on its own.
4. On Android or iPhone, review the privacy notice. SkyDrive uses CrossDesk’s network for discovery and signaling. Traffic may use a relay. Allow microphone access in setup or explicitly skip it. **Granting permission leaves the mic off.**
5. Choose **Show pairing code** on the Mac. On the phone, tap **Scan Mac QR**, allow camera access and scan the Mac display. Confirm the Mac name. SkyDrive processes the QR on the phone. Keep the code private.
6. Check the phone’s identity on the Mac. Choose **Pair phone → Pair and connect** to save it. **Allow once** lasts for one session and needs another scan next time. Decline unfamiliar requests. A pairing code works once and refreshes after two minutes.

## Return to your Mac

A single previously trusted phone can keep its saved pairing when you update. Earlier **Allow once** sessions require one new scan and approval.

- **After quitting the phone app**, open SkyDrive and tap **Connect** under the saved Mac. Keep the Mac awake, online and running SkyDrive. Test over mobile data before leaving. SkyDrive does not unlock your Mac.
- **Switch apps or lock your phone** to leave a session in the background. The phone mic turns off. Android uses a foreground service and offers return and disconnect controls through its notification. iOS may suspend the app. If a paired session loses its connection in the background, SkyDrive can retry on return. If the system ends the app, tap **Connect** again.
- **End session** stops sharing and keeps your pairing. To change phones, choose **Settings → Paired phone → Manage → Unpair** and confirm on the Mac. The next phone needs its own scan and approval. If an older Mac installation has several phones, connections pause until you unpair all but one. Unpair all to start over.

## During a session

- Tap **Unmute** on your phone to speak. Tap **Mute** to stop. Use **Cancel** if the mic is still connecting. Backgrounding the phone app stops microphone sharing. If permission was skipped, allow it and tap **Unmute** again.
- When the Mac receives the first audio frames, SkyDrive selects **CrossDesk Microphone** as the Mac default for all apps. Apps with a separate input menu may need you to choose it there. Check the level meter on the Mac for incoming sound.
- Muting keeps the virtual input silent so the Mac’s built-in microphone does not take over. **Restore input** switches back early. Disconnecting restores your previous input unless you already changed it yourself.
- Open **More** (•••) for the keyboard, touch and trackpad modes, Mac playback and disconnect. View-only sessions omit pointer and keyboard controls.
- **Open Skydive on connect** uses the [documented ChatGPT shortcut](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac) after approval. The Mac checks for ChatGPT and macOS 26 or later. Availability depends on your account and shortcut settings. If it does not appear, choose Skydive in ChatGPT. SkyDrive does not start listening in Skydive or confirm its input.

## Recovery and access

- **No code or expired code** — Check that the default network is available, the Mac clock is correct and screen access is enabled. Show a fresh code and scan it again.
- **Camera or microphone denied** — Open the SkyDrive app settings on the phone and allow the specific permission. Return and try again. The Mac’s **Settings** also provides a permission review.
- **No audio** — Check the driver state on the Mac. If you skipped installation, finish it and reconnect. Check the Mac meter while speaking, then check the input in your voice app.
- **Lost phone** — Unpair the phone on your Mac. This ends an active session and revokes future access. **Forget** on the phone clears only the local connection.
- **Phone reset or secure storage lost** — If unlocking the phone and choosing **Try again** fails, unpair it on the Mac and forget the saved Mac in phone settings. Pair again with a fresh code.

## Private verification

Run these checks after building the Mac and Android dependencies. Use JDK 17 with JAVA_HOME set and the existing OpenSSL development package. The pairing test creates temporary identities and QR data. It exercises the shared phone proof, signed approval, encrypted reconnect credential, permission tampering, expiry, revocation, Android QR decoding and iOS parsing.

```sh
bash scripts/test_skydrive.sh
python3 -B -m unittest discover -s apps/ios/tests -p '*_test.py'
python3 apps/android/test/run_native.py
```

Before a stable release, verify on dedicated hardware with an approved test account. Test camera scanning, permission denial and recovery, one-time approval, trusted return over cellular, switching apps, locking while in picture-in-picture, force-quitting and tapping Connect, second-phone rejection, revocation, view-only control blocking, live audio and input restoration, sleep and reconnect, and Skydive launch and voice input. Exercise driver installation and restart only during an approved maintenance window. Sign both mobile releases and sign and notarize the Mac distribution with the appropriate identities. Review the inherited license and source delivery requirements before distributing.

## Source for Mac and Android downloads

For network distribution under [GPLv3 sections 1 and 6(d)](../LICENSE), provide recipients equivalent access to the matching source at no extra charge. For the [1.7.16 Mac preview](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.16), use `SkyDrive-1.7.16-source.tar.gz` with the same library sources as 1.7.15. For the [1.7.15 preview](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.15), use `SkyDrive-1.7.15-source.tar.gz` with the unchanged [library sources](https://github.com/pettiboy/SkyDrive/releases/download/v1.7.12/SkyDrive-1.7.12-libraries.zip). For the [1.7.12 preview](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.12), download both `SkyDrive-1.7.12-source.tar.gz` and `SkyDrive-1.7.12-libraries.zip`. Verify them against `SHA256SUMS` and follow the included `BUILD.md`. GitHub’s automatic source archives omit dependency inputs.

Build from a clean, recorded commit and capture the exact dependency revisions. For this fork, prepare the following material for each release.

- **Shared code** — The modified CrossDesk code, headers and resources used by each build, including the shared libraries in `libs/`, the root `xmake.lua`, relevant third-party build recipes and patches in `deps/thirdparty/`, and the actual MiniRTC source at the recorded submodule revision. A Git archive of the parent alone omits submodule contents.
- **Mac** — The desktop sources, Slint UI, Xmake definitions, resources and packaging scripts under `apps/desktop/`. Include the virtual microphone code in `src/platform/macos/virtual_microphone/`, its plist, the driver build and installer scripts, and the matching Slint dependencies and patches.
- **Android** — The app and its resources, Gradle project and wrapper, native bridge and Xmake recipe, build and notice scripts and license inputs under `apps/android/`. Match the native library and bundled dependencies to the release APK.
- **Rebuild and notices** — Include the build and installation instructions, applicable license texts and notices, and the required dependency sources and relinking material. Check any applicable installation information obligations. Exclude private signing keys, credentials and unrelated project data.

Verify the source package by rebuilding both targets in a clean checkout. Record binary and source checksums together. An APK marked `isModified: true` needs its local changes accounted for or a fresh clean build. The recorded parent revision alone is insufficient.

## Build privately

Run `git submodule update --init --recursive` first. Use Xmake 3.1.1 or later. On macOS, put Python 3.12 with Meson, setuptools and wheel on PATH before starting the builds. Build one platform at a time or set a different XMAKE_GLOBALDIR per platform.

### Mac

From the repository root, follow the [Mac prerequisites](BUILD_EN.md#macos) and run these commands for Apple Silicon. For Intel, use pkg_x64.sh instead.

```sh
export MACOSX_DEPLOYMENT_TARGET=14.0
xmake f -c -m release --target_minver=14.0 --CROSSDESK_VERSION=1.7.16 --USE_CUDA=false -y
xmake b crossdesk
SKYDRIVE_APP_ONLY=1 bash apps/desktop/scripts/macos/pkg_arm64.sh 1.7.16
```

The app-only build creates a new `build/skydrive.XXXXXXXX/SkyDrive.app` each time with ad-hoc signing by default. The build leaves running copies alone. The bundled audio driver, executable and some settings retain CrossDesk names. The regular upstream installer targets CrossDesk, so use the app-only command above for SkyDrive.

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

### iPhone and iPad

Open [CrossDeskMobile.xcodeproj](../apps/ios/CrossDeskMobile.xcodeproj) in Xcode. Select your own team for a physical iPhone. See the [iOS build guide](../apps/ios/README.md) for native dependencies. For an Apple Silicon simulator, use the arm64 architecture to match the bundled libraries.

```sh
xcodebuild -project apps/ios/CrossDeskMobile.xcodeproj -scheme CrossDeskMobile \
  -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGN_IDENTITY=- build
```


For an unsigned device build, use the same Xcode project and scheme with `-configuration Release -sdk iphoneos -destination 'generic/platform=iOS' ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build`. This produces a device binary for validation only. Physical devices require signing and provisioning.
