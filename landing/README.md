# SkyDrive landing page

[Open the live demo](https://skydrive.somehow.dev/) or serve this folder over localhost. A local file preview supports the walkthrough. Use HTTPS or localhost for installation and offline testing.

[![Simulated voice returning from London to a Mac in Bengaluru](preview.jpg)](https://skydrive.somehow.dev/)

## Try the remote

The autoplay tour runs through screen streaming, touch control and a simulated Skydive request. The phone asks for a packing list and Skydive opens Notes on the Mac. Choosing a chapter jumps to it. Reduced motion starts paused. The timeline stops when the tour goes off screen, the tab is hidden or the controls dialog is open.

The web app caches only the demo shell, local fonts and artwork. Downloads and the signup form submission require a connection. Update the cache version in `sw.js` and review its asset list when changing the demo. The QR code opens the public download section. It never contains a Mac pairing credential.

Tap the desktop to place the pointer. Switch from **Touch** to **Trackpad** and drag for smaller movements. **Keyboard** opens a scratch note. **More** lets you toggle Mac audio or end the simulated session. Try **Reconnect** to see the microphone start muted.

The demo never contacts a Mac, records audio or requests device access. Closing, resetting or ending the session clears the note. For the real apps, follow the [setup guide](../docs/SKYDRIVE.md).

## Waitlist

[Join the waitlist](https://skydrive.somehow.dev/#waitlist) records an email and a Firestore server timestamp in the default database’s `skyDriveWaitlist` collection. Each signup uses a random UUID. Addresses never appear in document paths. Repeated signups can create separate entries. The form sends no messages and has no public lookup feature.

[waitlist.rules](waitlist.rules) is a fragment for the existing shared Firestore rules. Keep it inside the database documents block. Never deploy this fragment as a complete replacement. Review the latest live rules for overlapping grants before merging any change. Hosting deployments exclude the rules and never update Firestore.

For a smoke test, use a unique address at `example.invalid`, check that the form reports success, and verify the two fields with administrator access. Anonymous get, list, update and delete requests must return 403. Reject malformed addresses and extra fields. Delete only the test entry and confirm it is gone.

## Native downloads

The [Mac preview](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.13) is 1.7.13. The [mobile downloads](https://github.com/pettiboy/SkyDrive/releases/tag/v1.7.12) remain at 1.7.12. [downloads.sha256](downloads.sha256) includes the local Mac ZIP used to create the DMG. Only the DMG is distributed as a Mac binary for 1.7.13. The two platform buttons link directly to the Mac preview and Android APK. Keep native packages out of the Firebase web root. Verify them with `shasum -a 256 -c` from the release directory. The Spark plan [restricts executable downloads](https://firebase.google.com/docs/hosting/faq-and-troubleshooting).

Android version 1.7.12 (13) uses the release certificate with SHA-256 fingerprint `0924970d459a679033cc5da5a1b011d72887ba6b5849145c6334ce28bf9a6607`. Verify future APKs with Android SDK apksigner. Keep credentials outside the repository and staging folder. The iOS developer ZIP is unsigned. The Mac preview is ad hoc signed. Keep the signing warning visible until a notarized release replaces it.

### Build the Mac disk image

On macOS with Xcode command line tools and Python 3.10+, run this from the repository root. Supply the verified Mac staging ZIP. The output goes next to the ZIP. The script refuses to replace an existing DMG.

```sh
python3 scripts/build_skydrive_dmg.py /path/to/SkyDrive-1.7.13-mac-arm64-adhoc.zip
```

The builder verifies the ZIP against `landing/downloads.sha256`, loads two hash-pinned Python wheels in a temporary directory, and draws a Retina Finder background using the site's artwork. It creates a compressed, read-only HFS+ image, checks the Applications link and icon locations, compares every app file to the ZIP and verifies the existing app signature. No Finder automation, signing keys or paid services are needed. Each build has fresh volume metadata and a new digest. Publish the verified image and update both checksum lists together. Keep the staging ZIP local.

## Publish the site

The Firebase project named **personal-projects** has the ID `personal-projects-e8a07`. The Hosting target in this directory maps only to `skydrive0`. From the repository root, run the following commands when a release is approved.

```sh
cd landing
./prepare.sh
firebase deploy --project personal-projects-e8a07 --only hosting:skydrive0 --non-interactive
```

The preparation script rebuilds `landing/dist` from an explicit list of public files. Check the desktop and mobile layout, exercise the demo and refresh `preview.jpg` after visual changes. The same image appears in the project README and link previews.

## Assets

The SkyDrive paper plane is an original [SVG](assets/mark.svg). The phone and dock use local CSS and SVG. The Latin subsets of [Manrope](assets/manrope-OFL.txt) and [Instrument Serif](assets/instrument-OFL.txt) come from Fontsource under the SIL Open Font License.

<details>
<summary>Image generation prompts</summary>

The two landscapes were generated with the built-in OpenAI image generation tool and encoded as WebP.

### [Mac wallpaper](assets/alpine.webp)

> Use case: illustration-story. Create a luminous panoramic mountain landscape wallpaper, 2.5:1 ultra wide horizontal composition. This is original artwork only, full bleed, absolutely NO text, UI, devices, borders, frames or mockups. Richly tactile vintage midcentury alpine travel poster meets fine Japanese woodblock landscape in a modern editorial style, with subtle risograph ink stipple and fine screen print grain. High mountain wilderness in layers of deep saturated ink ultramarine, ultrablue, cobalt and misty periwinkle fading into coral peach and pale warm cream sunset sky. At 71% across and about 33% down a single bold, perfectly circular blazing deep orange sun, easily visible, roughly 26 percent of the image HEIGHT in diameter, just above far mountains. A few long, delicate, flat horizontal peach cloud wisps. A couple of tiny dark swallows in the warm sky. Painterly, craggy snow peaked rugged alpine ranges to the left and far right frame a descending infinite deep blue valley in the middle, flowing silhouettes and beautiful peach snow-lit facets and crisp shadows. Pine-covered foothills in the foreground, almost navy blue, very fine distinct pine tree silhouettes along the bottom edge and into the side edges. Strong graphic shapes, dramatic depth, harmonious luminous colours, incredible detail in the ink textured ridgelines, impeccably composed, iconic tranquil wallpaper. Do not add any cabins, people, lettering or logos.

### [Background landscape](assets/foothills.webp)

> Use case: illustration-story. A very wide 2.7:1 panoramic alpine landscape illustration for the foot of a poster on ivory paper. A minimalist high-key antique Japanese woodblock print, two-ink duotone cyan-blue and misty light periwinkle on clean near-white ivory paper with very subtle fine screen-print stippling. The top 60% is blank pure ivory sky. Hug the bottom edge with a misty undulating panorama of receding alpine mountain ridges with soft tonal values, detailed rocky peaks, and blue atmospheric perspective. A single broad LOW open valley at the center, the ridges rise gently a little at the left edge and higher on the far right, with wide stretches of atmospheric pale white between overlapping mountain layers. The distant mountains are very pale sketched blue, watercolor layered pine-covered hills are darker powder blue. Just at the lower left and lower right corners, small clusters of beautifully rendered blue conifer fir pine tree silhouettes in a slightly deeper cornflower blue anchor the bottom edge. Very light, airy, elegant and quiet. Clear artistic ink-on-paper texture and crisp mountain details. No dark colors, no black, no dramatic lighting, no outlines or border, no sky gradient, no clouds, no sun, no buildings, no text, no mockup. Leave the large empty sky completely unmarked. Image should go edge to edge.

</details>
