# DigitalRainSaver

[![CI](https://github.com/jamieshorten/DigitalRainSaver/actions/workflows/ci.yml/badge.svg)](https://github.com/jamieshorten/DigitalRainSaver/actions/workflows/ci.yml)

A Matrix "digital rain" screen saver for macOS, rendered natively with Metal.

![The classic version of the rain](docs/screenshot.png)

## Credit, and what this is

**All of the creative and technical work behind this effect is [Rezmason](https://github.com/Rezmason)'s.**
This project is a conversion of his [matrix](https://github.com/Rezmason/matrix) web project
([live demo](https://rezmason.github.io/matrix)) — its simulation, shaders, glyph research,
fonts, color grading, presets and options — from WebGL to a macOS screen saver.

**The conversion is AI-generated.** The Swift and Metal code in this repository was written by
an AI coding assistant (Anthropic's Claude, via Claude Code) by translating Rezmason's JavaScript
and GLSL, at the direction of the repository owner. It has been checked by rendering every
version and effect and comparing them by eye against the original, and it has automated tests,
which were also written by the AI. It has not been reviewed line by line by a person, and it is
not affiliated with or endorsed by Rezmason. If something looks wrong here, assume the mistake
is in the conversion, not in the original.

If you enjoy this, go and star [the original](https://github.com/Rezmason/matrix), and read its
README: it explains how the effect works and why it looks the way it does.

The original is MIT licensed, and so is this conversion; see [LICENSE](LICENSE). The glyph and
texture images in `Resources/Assets` are copied unmodified from the original (at commit
`5ba9049`), along with its license.

### Further credits, from the original's colophon

- The Matrix glyphs were cleaned up by Rezmason from an archived promotional site for an official
  Matrix product; the *Resurrections* glyphs were recovered and synthesized by him from trailers,
  an ad and a behind-the-scenes video.
- The Coptic glyphs in the "Paradise" version derive from George Douros's font *Symbola*.
- The Gothic glyphs in the "Nightmare" version derive from Dr. jur. Robert Pfeffer's font *Silubur*.
- The glyphs in the "Palimpsest" and "Twilight" versions derive from Teague Chrystie's font *Huberfish*.
- The glyphs are stored as multi-channel distance fields made with Viktor Chlumský's
  [msdfgen](https://github.com/Chlumsky/msdfgen).
- GitHub user 57r31 produced the proof of concept behind the mirror effect.

*The Matrix* is a trademark of Warner Bros. This is a fan project with no connection to them.

## What you get

- **Digital Rain.saver** — the screen saver.
- **Digital Rain Preview.app** — the same rain in a window beside its settings, for trying
  things out without installing anything. **Preview on All Displays** (⇧⌘F, or the button
  on the rain) shows it as the screen saver will, covering every display, until you press a key.

Both include a settings panel covering the original's options, with a live preview:

![The options sheet](docs/options.png)

![The classic version with the CRT effect on](docs/crt.png)

- **Style** (the original's "versions"): Classic, 3D, Megacity, Neomatrixology, Operator,
  Nightmare, Paradise, Resurrections, Trinity, Morpheus, Bugs, Palimpsest and Twilight. Choosing
  one sets every option to that style's values, which you can then adjust. It asks first if that
  would lose changes you have made.
- **Glyphs**: font, column count (or one glyph size for every display, see below), mirroring,
  rotation, aspect ratio, edge crop, surface textures.
- **Motion**: animation, fall and glyph change speeds, raindrop length, fade speed, slant,
  frame rate, intro, looping (experimental, as it is unfinished in the original).
- **Color**: the color mode (the original's "effect") is a palette (an editable gradient),
  pride / trans pride / custom stripes, an image, a mirror or the debug view; plus background,
  cursor and glint colors.
- **Glow**: glow (bloom) strength, quality and threshold; brightness, contrast and dithering.
- **Effects**: 3D rain with its approach speed, density, spacing and isometric view; the arc
  (polar) layout; thunder; ripples.
- **Display**: resolution scale, 16-bit color, and the **CRT monitor** effect (an addition, see
  below): screen curve, scanlines, phosphor stripes, color fringing, vignette and flicker, with
  an overall strength.

Some options have plainer names here than in the original. Where they differ:

| Here | Original |
| --- | --- |
| Style | `version` |
| Color mode | `effect` |
| Glyph change speed, Frames between changes | `cycleSpeed`, `cycleFrameSkip` |
| Fade speed | `brightnessDecay` |
| Separate cursor color, Show glints | `isolateCursor`, `isolateGlint` |
| Glow strength, quality, threshold | `bloomStrength`, `bloomSize`, `highPassThreshold` |
| Fixed brightness and its cutoff | `brightnessOverride`, `brightnessThreshold` |
| 3D rain, Approach speed | `volumetric`, `forwardSpeed` |
| Arc across the screen | `isPolar` |
| 16-bit color | `useHalfFloat` |

## Installing a release

Signed and notarized builds, when there are any, are on the
[Releases page](https://github.com/jamieshorten/DigitalRainSaver/releases). Open the disk
image and double-click **Digital Rain.saver**; macOS offers to install it. Then choose
**Digital Rain** in System Settings › Screen Saver.

[docs/RELEASING.md](docs/RELEASING.md) describes how releases are made.

## Building and installing

You need a Mac running macOS 14 or later and full Xcode (the Command Line Tools alone can't
compile Metal shaders). Recent Xcode versions download the Metal compiler separately; if the
build says the Metal Toolchain is missing, run `xcodebuild -downloadComponent MetalToolchain`.

```sh
make install   # builds the saver and copies it to ~/Library/Screen Savers
make run       # builds and opens the preview app
make test      # runs the tests (about 15 seconds; uses the GPU)
```

Then choose **Digital Rain** in System Settings › Screen Saver, and click **Options…** to
configure it. `make uninstall` removes it.

You can also open `DigitalRainSaver.xcodeproj` in Xcode and build either scheme. The project
file is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen);
after adding or removing source files, run `make project`.

Every pull request and every push to `main` is built and tested by GitHub Actions
(`.github/workflows/ci.yml`).

The build is signed ad hoc, for use on the Mac that built it. To give the saver to someone
else, sign it with a Developer ID and notarize it.

### Checking a change

The preview app can render a frame to a PNG without opening a window, which is a quick way to
compare against the original:

```sh
"build/Build/Products/Release/Digital Rain Preview.app/Contents/MacOS/Digital Rain Preview" \
  --snapshot out.png --version trinity --frames 300 --size 1600x1000 \
  --json '{"effect":"pride","numColumns":60}'
```

With `--benchmark` in place of `--snapshot out.png` it instead reports how long the GPU takes
to draw a frame at the given size, and how long the first frame takes to appear.

## Differences from the original

- **Options are set in a panel, not a URL.** Each control corresponds to one of the original's
  URL parameters or version settings. Version aliases (`1999`, `2003`, `2021`, `throwback`,
  `updated`) aren't listed separately.
- **Colors are stored as RGB.** The original accepts HSL or RGB; the color pickers here cover both.
- **The image effect uses a file you choose**, not a URL. With no file chosen it shows a
  generated color wash instead of the original's default picture.
- **The mirror effect's camera and click ripples only work in the preview app.** macOS doesn't
  let screen savers use the camera, and any click dismisses a screen saver.
- **Choosing another color mode only whitens colors you haven't changed.** In the original,
  picking an effect makes the cursor and glint white. Here that applies only while they still
  have the style's own values; a color you chose yourself is kept.
- **Glyph rotation is offered in quarter turns**, the only angles at which the glyphs look right.
- **Thunder respects accessibility settings.** It is left out while Reduce Motion or Dim
  Flashing Lights is on, and it never flashes more often than it does at normal animation speed.
- **Values are kept within safe ranges.** The original accepts any number in its URL; here a
  value that would break the picture is brought back into range.
- **Time winds back every four hours.** Shader time is a 32-bit float, so the original's motion
  grows coarse after a day or so. Here the clock is reset instead; the rain rearranges itself
  for a moment and carries on.
- **There is a CRT monitor effect, which the original does not have.** It is an optional last
  step (under Display) that shows the finished picture as if on a cathode ray tube, and it
  works with every version and effect. It is off by default.
- **Glyphs can be the same size on every display.** The original draws a set number of columns,
  so glyphs are larger on a larger screen. With "Same glyph size on every display" on, you
  choose a glyph width in millimetres instead, and each display gets as many columns as that
  takes: at 6 mm, about 50 on a 14-inch laptop and 100 on a 27-inch monitor. It relies on each
  display reporting its real size; one that doesn't is assumed to be an ordinary desktop monitor.
- **The simulation always runs at 60 steps per second**, so it behaves the same on 120 Hz displays.
- **Left out**: the renderer choice (WebGL / WebGPU), `suppressWarnings` and the other
  browser-specific switches, and Looking Glass holographic display support (the `holoplay`
  version and quilt pass).

## How it's organized

| Path | Contents |
| --- | --- |
| `Sources/Shared/RainConfig.swift` | Options, fonts and versions (from `js/config.js`) |
| `Sources/Shared/Shaders.metal` | All shaders (from `shaders/glsl/`) |
| `Sources/Shared/Renderer.swift` | The render pipeline (from `js/regl/`) |
| `Sources/Shared/RainMetalView.swift` | The view the rain is drawn in, and when it draws |
| `Sources/Shared/RainSettings.swift` | Saving and loading the options |
| `Sources/Shared/SettingsView.swift` | The settings panel |
| `Sources/Shared/CameraCapture.swift` | The camera, for the mirror effect |
| `Sources/Shared/Support.swift` | Logging and other small shared pieces |
| `Sources/Saver/` | The `ScreenSaverView` and its options sheet |
| `Sources/Preview/` | The preview app and snapshot tool |
| `Tests/` | The tests |
| `Resources/Assets/` | Glyph and texture images from the original |
