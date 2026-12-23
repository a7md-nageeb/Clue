# Fluid transitions: plan

> **Update (2026-12-05):** Apple's own menus sat too far from the card, so iPhone went back to our menu: it opens 4 pt under the card (or the ⋯ button), laid out like Apple's: colours, then Share, Move to Top and Archive, then Delete in red, with a band between the groups. Android uses the same layout. The Mac keeps the system menu on right-click.

> **Decision (2026-12-05):** iPhone and Mac use Apple's own menus instead of the custom effect. Long press on a note card is a native context menu (the card lifts, the page blurs, the menu grows out of it in Liquid Glass). The ⋯ button and the chip colour filter are native `Menu`s, colours show as a native palette row, and sheets stay native. The fluid shader below is built for **Android only**; Android 8–12 keeps scale + blur.

**Built so far:**
- iPhone and Mac: note cards (home and archive) have a `.contextMenu`. The note page's ⋯ is a `Menu`. Chips have a context menu with a palette "Filter by colour" (on the Mac, the right-click menu as before). Swiping down on a chip still opens the custom popover, since SwiftUI can't open a menu from code. The old custom more menu is removed. Code: `apple/Clue/Design/NativeMenus.swift`.
- Android 13+: the more menu and the colour filter use the shader (`ui/FluidMotion.kt`). Developer Tools has a "Fluid transitions" section with the settings below and a live preview. Duration and Bounce are shared with the menu animation, and Slow motion multiplies the duration. Not yet: toasts and sheets.

Every popup in Clue (menus, the colour filter, toasts, sheets) separates from what opened it like a drop of liquid, then reveals its contents. It should feel soft and physical, not like Apple's Liquid Glass: no refraction, no lensing, no specular edges. Just shapes that stretch, pinch off and settle.

## 1. The effect

One transition, in three beats:

1. **Bud.** A blob of the container's surface swells out of the source: the ⋯ button, the pressed card, the chip or the search bar. The source squishes slightly toward it.
2. **Separate.** The blob travels toward its final place while a neck stays attached to the source. The neck thins and then snaps, with a little wobble on both sides.
3. **Reveal.** The blob settles into the container's final shape. Only then do its contents (text, dots, rows) fade in, from slightly blurred to sharp and from slightly smaller to full size.

Closing plays the same beats in reverse. The contents fade out, the container shrinks back into a blob, and the blob merges into the source and is absorbed.

## 2. How to render it

The research turned up two ways to make shapes melt together.

| Approach | How | Good | Bad |
|---|---|---|---|
| Blur + alpha threshold (the classic "gooey" effect) | Blur the shapes, then keep only pixels above a cut-off | Simple; SwiftUI `Canvas` has `.alphaThreshold` and `.blur` filters | Blurs whatever it touches, so text inside must stay out of it. Small shapes lose detail. Android needs API 31 for blur and 33 for the threshold. |
| **Signed distance fields with a smooth union** (recommended) | A small shader computes, per pixel, the distance to each rounded rectangle and blends them with a "smooth minimum" | Crisp edges at any size, one tunable "gooiness" number, cheap. The same maths on both platforms. | Needs a shader on each platform |

**Recommendation:** use the distance-field shader, and only for the container's silhouette, never the content. The silhouette becomes a mask for the container's existing background (the glass fill, the shadow and the rim), so menus keep their current look. The contents are a separate layer that reveals at the end, so text is never blurred or distorted.

- **iOS and Mac:** a Metal `[[stitchable]]` function used through SwiftUI's `Shader` API (iOS 17+, macOS 14+; the app targets 26). It is applied as the mask's `colorEffect`, with the source rect, the container rect, their corner radii and progress passed as arguments.
- **Android 13+ (API 33):** the same function in AGSL through `RuntimeShader`, drawn as a `ShaderBrush` mask with `BlendMode.DstIn`.
- **Android 8–12:** no runtime shaders. It keeps today's scale + blur transition, which already uses the same spring.

### The shape over time

Everything is driven by one spring value `p`, from 0 to 1.

- **Blob rect:** interpolates from the source rect to the container rect. Each axis has its own easing, so the blob grows sideways first and then downward, which looks more liquid.
- **Neck:** the blob and the source are smooth-unioned with `k = goo × (1 − separation(p))`. When `k` reaches 0, the two have pinched apart.
- **Source squish:** the source rect scales by `1 − pinch × bump(p)`, where `bump` peaks at the separation point.
- **Wobble:** the spring's own overshoot. Bounce > 0 makes the settled container breathe once.
- **Reveal:** contents use `reveal(p) = smoothstep(revealStart, 1, p)` for opacity, blur and a slight scale.

## 3. Where it applies

| Surface | Source | Notes |
|---|---|---|
| More menu (long press) | The pressed card | The card stays sharp in the blurred backdrop (already built) |
| More menu (⋯ on a note) | The ⋯ button | |
| Colour filter | The chip | Long press or swipe down |
| Toasts | The search bar (bottom) or the top edge | The toast buds off the search bar and floats up. Leaving, it sinks back in. |
| Sheets: Choose Icon, text size, delete | The bottom edge | The edge acts as the source: the sheet swells up out of it |
| Mac right-click menus, the menu bar dropdown | | System menus, unchanged |
| Page pushes | | Keep the current slide. Optionally, content reveals after the page arrives (phase 3). |

## 4. Developer Tools: "Fluid transitions" section

| Setting | Range | Default | What it does |
|---|---|---|---|
| Fluid transitions | on / off | on | Off falls back to today's scale + blur |
| Goo | 0–60 | 24 | How far shapes reach toward each other before merging (the smooth-union `k`, in points) |
| Neck length | 0.1–0.9 | 0.45 | When the neck snaps, as a fraction of the journey |
| Source squish | 0–0.3 | 0.08 | How much the source shrinks toward the blob |
| Stretch | 0–0.5 | 0.2 | How much wider than tall the blob gets while travelling |
| Duration | 0.2–1.2 s | 0.5 s | Spring length (shared with the current menu duration) |
| Bounce | 0–0.5 | 0.2 | The spring's overshoot, which gives the settled wobble |
| Reveal start | 0.3–1.0 | 0.7 | When the contents start to appear |
| Reveal blur | 0–16 | 6 | How blurred the contents are at the start of the reveal |
| Slow motion | 1×, 3×, 10× | 1× | Plays every transition slower, for tuning |
| Per surface | Menus, colour filter, toasts, sheets | all on | Turn the effect off for one kind of popup |

The preview card in Developer Tools gets a source button and replays on every change.

The existing "Start size" and "Blur" sliders still drive the fallback and are listed under it. "Page blur" and "Long press" stay as they are.

## 5. Build order

1. **Shared maths:** the shape-over-time functions (blob rect, `k`, squish, reveal) written once per platform, with the same defaults and tests on sample values.
2. **Shaders:** the Metal and AGSL smooth-union mask, plus a debug overlay that draws the two rects.
3. **One surface:** the more menu from a card. Tune the defaults in Developer Tools on iPhone and an Android 13+ phone.
4. **The rest:** the colour filter, toasts and sheets.
5. **Fallbacks and accessibility:** Android 8–12 keeps scale + blur. With Reduce Motion on (iOS and macOS accessibility setting, or Android's "Remove animations"), everything becomes a plain fade.
6. **Performance:** a 120 Hz check on an older iPhone and a mid-range Android. The shader only runs while a transition is playing.

## 6. Platform gaps (checked against the code)

The plan doesn't yet work equally on every platform. Four things need deciding:

1. **iOS and Mac popups are Liquid Glass.** Menus, the colour filter and toasts use `.glassEffect` (`clueGlass` in `Components.swift`). The system draws that glass itself, so it can't be reliably masked by our own shape: a custom mask or shader tends to flatten it or drop the effect.
   - **Fix:** while it moves, the blob is drawn with a matching frosted fill (`.ultraThinMaterial` plus the tint and rim). It cross-fades to the real glass once it settles. The swap needs tuning so it isn't visible.
   - **Alternative:** drop Liquid Glass from these popups for our own frosted panel, which can be masked. Then they'd look the same as on Android.
2. **iOS and Mac sheets are system sheets.** Choose Icon, text size, guest import and sign out use `.sheet`, which can't take a custom transition.
   - **Option A:** keep native sheets (native drag-to-dismiss and sizes) and use the effect only for menus, the colour filter and toasts.
   - **Option B:** rebuild them as custom overlays like Android's, rebuilding the drag and sizes by hand.
3. **Android 8–12 has no runtime shaders.** The app supports Android 8 and up (`minSdk 26`), and the shader needs Android 13. Older phones get today's scale + blur, so the effect looks different there.
4. **Android's glass is a Haze blur.** Masking it needs the menu drawn in an offscreen layer. It should work, but has to be checked on a real phone for flicker and cost.

Everything else (the maths, the spring, the content reveal, the Developer Tools settings) works the same on both.

## 7. Sources

- Blur + threshold technique: [CSS-Tricks, the gooey effect](https://css-tricks.com/?p=195076), [SVG metaballs](https://dev.to/antogarand/svg-metaballs-35pj)
- SwiftUI `Canvas` metaballs and morphing: [blob transitions gist](https://gist.github.com/auramagi/dde01a25df9d77ce81b0e8f93a935450), [shape morphing with Metal](https://ikyle.me/blog/2026/creating-cool-ui-shape-morphing-directly-with-metal), [Design+Code Liquid Action Button](https://designcode.io/swiftui-ios16-liquid-action-button)
- SwiftUI shaders: [Shader](https://developer.apple.com/documentation/swiftui/shader.md), [layerEffect](https://developer.apple.com/documentation/swiftui/view/layereffect(_:maxsampleoffset:isenabled:).md)
- Compose: [metaball edge effect](https://proandroiddev.com/jetpack-compose-metaball-edge-effect-final-part-ac8a4cc7a425), [AGSL RenderEffects](https://medium.com/androiddevelopers/making-jellyfish-move-in-compose-animating-imagevectors-and-applying-agsl-rendereffects-3666596a8888), [Gooey for Compose](https://github.com/D000L/Gooey)
- Visual reference: [Framer morph dropdown](https://www.framer.com/community/marketplace/components/morph-dropdown/)
