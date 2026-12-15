# SkyRelay for Mac and mobile

![SkyRelay landing page with the Mac desktop on a phone](preview.jpg)

Open [index.html](index.html) locally in a browser. The page runs directly from disk without a build, a backend, or a public deployment. To preview it through a local HTTP server, run `python3 -m http.server 8000 --bind 127.0.0.1 --directory landing` from the repository root.

## What the demo does

Tap Mic, Skydive and Voice in order to simulate voice input. Esc ×2 closes the simulated Skydive session and leaves the mic toggle independent. You can also move the pointer and type in Notes. Reset or close the dialog to discard the note. The page never requests microphone permissions or connects to a real Mac. It loads all fonts, scripts and images locally.

The download dialog links to the original [CrossDesk releases](https://github.com/kunkundi/crossdesk/releases) and [iOS app](https://apps.apple.com/app/id6828859211). The Mac and Android links pin v1.7.12. Check the filenames, release tag and displayed version together when updating them. For actual sessions, follow the [microphone guide](../docs/USER_GUIDE_EN.md#microphone-forwarding). Skydive compatibility needs a live device test.

## Assets

The SkyRelay paper plane is an original [SVG](assets/mark.svg). The phone and dock use local CSS and SVG. The Latin subsets of [Manrope](assets/manrope-OFL.txt) and [Instrument Serif](assets/instrument-OFL.txt) come from Fontsource under the SIL Open Font License.

<details>
<summary>Image generation prompts</summary>

The two landscapes were generated with the built-in OpenAI image generation tool and encoded as WebP.

### [Mac wallpaper](assets/alpine.webp)

> Use case: illustration-story. Create a luminous panoramic mountain landscape wallpaper, 2.5:1 ultra wide horizontal composition. This is original artwork only, full bleed, absolutely NO text, UI, devices, borders, frames or mockups. Richly tactile vintage midcentury alpine travel poster meets fine Japanese woodblock landscape in a modern editorial style, with subtle risograph ink stipple and fine screen print grain. High mountain wilderness in layers of deep saturated ink ultramarine, ultrablue, cobalt and misty periwinkle fading into coral peach and pale warm cream sunset sky. At 71% across and about 33% down a single bold, perfectly circular blazing deep orange sun, easily visible, roughly 26 percent of the image HEIGHT in diameter, just above far mountains. A few long, delicate, flat horizontal peach cloud wisps. A couple of tiny dark swallows in the warm sky. Painterly, craggy snow peaked rugged alpine ranges to the left and far right frame a descending infinite deep blue valley in the middle, flowing silhouettes and beautiful peach snow-lit facets and crisp shadows. Pine-covered foothills in the foreground, almost navy blue, very fine distinct pine tree silhouettes along the bottom edge and into the side edges. Strong graphic shapes, dramatic depth, harmonious luminous colours, incredible detail in the ink textured ridgelines, impeccably composed, iconic tranquil wallpaper. Do not add any cabins, people, lettering or logos.

### [Background landscape](assets/foothills.webp)

> Use case: illustration-story. A very wide 2.7:1 panoramic alpine landscape illustration for the foot of a poster on ivory paper. A minimalist high-key antique Japanese woodblock print, two-ink duotone cyan-blue and misty light periwinkle on clean near-white ivory paper with very subtle fine screen-print stippling. The top 60% is blank pure ivory sky. Hug the bottom edge with a misty undulating panorama of receding alpine mountain ridges with soft tonal values, detailed rocky peaks, and blue atmospheric perspective. A single broad LOW open valley at the center, the ridges rise gently a little at the left edge and higher on the far right, with wide stretches of atmospheric pale white between overlapping mountain layers. The distant mountains are very pale sketched blue, watercolor layered pine-covered hills are darker powder blue. Just at the lower left and lower right corners, small clusters of beautifully rendered blue conifer fir pine tree silhouettes in a slightly deeper cornflower blue anchor the bottom edge. Very light, airy, elegant and quiet. Clear artistic ink-on-paper texture and crisp mountain details. No dark colors, no black, no dramatic lighting, no outlines or border, no sky gradient, no clouds, no sun, no buildings, no text, no mockup. Leave the large empty sky completely unmarked. Image should go edge to edge.

</details>
