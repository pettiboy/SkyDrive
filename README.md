# SkyDrive

**Control your Mac from your phone and use your phone as its microphone.**

Leave a document open on your Mac. Pick up your phone, put the cursor where you left off, and dictate the next paragraph into the same app. SkyDrive streams the desktop and its sound to your phone. When you turn on the mic, your voice travels back.

[Pair your devices](docs/SKYDRIVE.md#first-connection) · [Try the live demo](https://skydrive.somehow.dev/) · [Join the waitlist](https://skydrive.somehow.dev/#waitlist) · [Build from source](docs/SKYDRIVE.md#build-privately) · [Privacy](PRIVACY.md#english)

[![The SkyDrive demo shows dictation from a phone in London reaching a Mac in Bengaluru](landing/preview.jpg)](https://skydrive.somehow.dev/)

> **Early access.** The [web demo](https://skydrive.somehow.dev/#install-demo) is available now. A signed Android APK, unsigned iOS developer archive, matching source and checksums have been prepared locally. A real session needs the matching Mac host. Build it locally until a signed installer is available. Testing on physical devices is still pending.

## See the connection

[Watch the demo](https://skydrive.somehow.dev/#tour) follow a desktop from Bengaluru to London. Tap **Control** to open Notes on both screens. Choose **Voice** to see a spoken sentence travel back to the Mac. Pause at any step or use **Try the controls** to explore a simulated session. [Install the web demo](https://skydrive.somehow.dev/#install-demo) for offline use.

## Pair your phone with one scan

1. **Set up your Mac.** Allow Screen Recording. Enable Accessibility for taps and typing, or continue in view-only mode. Review the bundled microphone driver and install it if you want to send audio.
2. **Prepare your phone.** Allow microphone access or choose **Skip for now**. The microphone stays off either way. On the Mac, choose **Show pairing code**. On the phone, tap **Scan Mac QR** and confirm the Mac’s name.
3. **Approve the phone on your Mac.** Choose **Allow once** for this session or **Trust for future connections** to reconnect later. Decline any request you don’t recognize.

Each code works once and refreshes after two minutes. Before heading out, leave your Mac awake and online with SkyDrive running. Test **Reconnect** over mobile data. You can revoke a phone’s access under **Settings → Trusted phones** on the Mac.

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

The [private verification guide](docs/SKYDRIVE.md#private-verification) covers build checks and the device tests needed before distribution. The app identifiers, stored pairing keys, and protocol labels remain stable across the rename so existing installations can retain their settings.

## Credits and license

SkyDrive is a private fork of [CrossDesk](https://github.com/kunkundi/crossdesk). Its remote desktop engine and virtual microphone come from that project. The driver keeps the name **CrossDesk Microphone** in macOS.

[Upstream documentation and acknowledgements](README_CROSSDESK.md) · [GPL-3.0-only](LICENSE) · [Artwork and fonts](landing/README.md#assets)

CrossDesk copyright © 2026 JUNKUN DI.
