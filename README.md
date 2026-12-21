# SkyDrive

**Control your Mac from your phone and use your phone as its microphone.**

Leave a document open on your Mac. Pick up your phone, put the cursor where you left off, and dictate the next paragraph into the same app. SkyDrive streams the desktop and its sound to your phone. When you turn on the mic, your voice travels back.

[Download both apps](https://skydrive.somehow.dev/#install) · [Pair your devices](docs/SKYDRIVE.md#first-connection) · [Try the live demo](https://skydrive.somehow.dev/) · [Join the waitlist](https://skydrive.somehow.dev/#waitlist) · [Build from source](docs/SKYDRIVE.md#build-privately) · [Privacy](PRIVACY.md#english)

[![SkyDrive shows Skydive making a packing list on a Mac in Bengaluru at the request of a phone user in London](landing/preview.jpg)](https://skydrive.somehow.dev/)

> **Early access.** [Download the Mac DMG](https://github.com/pettiboy/SkyDrive/releases/download/v1.7.16/SkyDrive-1.7.16-mac-arm64-adhoc.dmg) and [download the signed Android APK](https://github.com/pettiboy/SkyDrive/releases/download/v1.7.15/SkyDrive-1.7.15-android-arm64.apk). Open the DMG and drag SkyDrive to Applications. [Mac 1.7.16 release notes, source and checksums](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.16) are available on GitHub. The Apple silicon preview is ad hoc signed and unnotarized. Its microphone installer is unsigned. macOS may block either one. [Mobile 1.7.15 downloads](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.15) include an unsigned iOS developer build. End-to-end verification of this release on physical devices is pending.

## See the connection

[Watch the demo](https://skydrive.somehow.dev/#tour) follow a desktop from Bengaluru to London. Choose **Control** to see a tap reach Skydive on the Mac. Choose **Skydive** to watch a simulated voice request open Notes and create a packing list. Pause at any step or use **Try the controls** to explore a simulated session. [Install the web demo](https://skydrive.somehow.dev/#install-demo) for offline use.

## Pair your phone with one scan

1. **Set up your Mac.** Allow Screen Recording. Enable Accessibility for taps and typing, or continue in view-only mode. Review the bundled microphone driver and install it if you want to send audio.
2. **Prepare your phone.** Allow microphone access or choose **Skip for now**. The microphone stays off either way. On the Mac, choose **Show pairing code**. On the phone, tap **Scan Mac QR** and confirm the Mac’s name.
3. **Approve the phone on your Mac.** Choose **Pair phone → Pair and connect** for one-tap access, or **Allow once** for a single session. Decline any request you don’t recognize.

Each code works once and refreshes after two minutes. Leave your Mac awake and online with SkyDrive running. Test over mobile data before heading out.

Each Mac pairs with one phone. Reopen SkyDrive and tap **Connect** after quitting the phone app. To change phones, use **Settings → Paired phone → Manage → Unpair** on the Mac. [See how background sessions and existing pairings work](docs/SKYDRIVE.md#return-to-your-mac).

## In a session

| You want to… | What to do |
| --- | --- |
| Move the pointer | Tap directly on the desktop or switch to trackpad mode for smaller targets. |
| Type into a Mac app | Select a text field and open **Keyboard** on your phone. |
| Send your voice | Tap **Mic off**, speak, and check the level meter on the Mac. Choose **CrossDesk Microphone** in the receiving app. |
| Mute or leave | Tap **Mic live** to mute or use **More** to end the session. The next session starts muted. |

**Using Skydive?** SkyDrive can open it after you connect. The Mac checks for ChatGPT and macOS 26 or later. Availability depends on your account and shortcut settings. You still choose when to start listening in Skydive.

The first driver installation may require an audio restart. You can postpone it and keep working. See [audio setup and recovery](docs/SKYDRIVE.md#recovery-and-access) for permission issues, missing devices, and input selection.

## Project guide

| Component | Where to start |
| --- | --- |
| Mac host | [macOS 14+](docs/SKYDRIVE.md#mac) · [Desktop source](apps/desktop) |
| iPhone and iPad | [iOS and iPadOS 16+](docs/SKYDRIVE.md#iphone-and-ipad) · [SwiftUI source](apps/ios/CrossDeskMobile) |
| Android | [Android 8+ on ARM64](docs/SKYDRIVE.md#android) · [Android source](apps/android) |
| Pairing | [Shared verification code](libs/skydrive) · [Offline tests](scripts/test_skydrive.sh) |
| Landing page | [Static site](landing/index.html) · [Preview instructions](landing/README.md) |

The [verification guide](docs/SKYDRIVE.md#private-verification) covers build checks and the device tests needed before a stable release. The app identifiers, stored pairing keys, and protocol labels remain stable across the rename so existing installations can retain their settings.

## Credits and license

SkyDrive is a fork of [CrossDesk](https://github.com/kunkundi/crossdesk). Its remote desktop engine and virtual microphone come from that project. The driver keeps the name **CrossDesk Microphone** in macOS.

[Upstream documentation and acknowledgements](README_CROSSDESK.md) · [GPL-3.0-only](LICENSE) · [Artwork and fonts](landing/README.md#assets)

CrossDesk copyright © 2026 JUNKUN DI.
