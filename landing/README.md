# SkyDrive landing page

[Open the live demo](https://skydrive0.web.app/) or open [index.html](index.html) locally. The page loads its artwork, fonts and scripts from the same directory and needs no backend.

[![SkyDrive showing the Mac desktop with the phone microphone off](preview.jpg)](https://skydrive0.web.app/)

## Try the remote

Tap the desktop to place the pointer. Switch from **Touch** to **Trackpad** and drag for smaller movements. **Keyboard** opens a scratch note. **More** lets you toggle Mac audio or end the simulated session. Try **Reconnect** to see the microphone start muted.

The demo never contacts a Mac, records audio or requests device access. Closing, resetting or ending the session clears the note. For the real apps, follow the [private setup guide](../docs/SKYDRIVE.md).

## Waitlist

[Join the waitlist](https://skydrive0.web.app/#waitlist) records an email and a Firestore server timestamp in the default database’s `skyDriveWaitlist` collection. Each signup uses a random UUID. Addresses never appear in document paths. Repeated signups can create separate entries. The form sends no messages and has no public lookup feature.

[waitlist.rules](waitlist.rules) is a fragment for the existing shared Firestore rules. Keep it inside the database documents block. Never deploy this fragment as a complete replacement. Review the latest live rules for overlapping grants before merging any change. Hosting deployments exclude the rules and never update Firestore.

For a smoke test, use a unique address at `example.invalid`, check that the form reports success, and verify the two fields with administrator access. Anonymous get, list, update and delete requests must return 403. Reject malformed addresses and extra fields. Delete only the test entry and confirm it is gone.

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
