# DigitalRainSaver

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
version and effect and comparing them by eye against the original, but it has not been reviewed
line by line by a person, and it is not affiliated with or endorsed by Rezmason. If something
looks wrong here, assume the mistake is in the conversion, not in the original.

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
  things out without installing anything.

Both include a settings panel covering the original's options, with a live preview:

![The options sheet](docs/options.png)

![The classic version with the CRT effect on](docs/crt.png)

- **Versions**: Classic, 3D, Megacity, Neomatrixology, Operator, Nightmare, Paradise,
  Resurrections, Trinity, Morpheus, Bugs, Palimpsest and Twilight. Choosing one resets every
  option to that version's values, which you can then adjust.
- **Glyphs**: font, column count, flip, rotation, aspect ratio, spacing, edge crop, surface textures.
- **Motion**: animation, fall and cycle speeds, raindrop length, brightness decay, slant,
  frame rate, intro, looping.
- **Color**: palette (editable gradient), pride / trans pride / custom stripes, image, mirror and
  debug effects; background, cursor and glint colors and intensities.
- **Glow**: bloom strength, size and threshold; brightness, contrast and dither.
- **3D & effects**: volumetric mode, forward speed, density, isometric view, polar layout,
  thunder, ripples.
- **Rendering**: resolution scale, half float buffers.
- **CRT monitor** (an addition, see below): screen curvature, scanlines, phosphor mask, color
  fringing, vignette and flicker, with an overall intensity.

## Building and installing

You need a Mac running macOS 14 or later and full Xcode (the Command Line Tools alone can't
compile Metal shaders). Recent Xcode versions download the Metal compiler separately; if the
build says the Metal Toolchain is missing, run `xcodebuild -downloadComponent MetalToolchain`.

```sh
make install   # builds the saver and copies it to ~/Library/Screen Savers
make run       # builds and opens the preview app
```

Then choose **Digital Rain** in System Settings › Screen Saver, and click **Options…** to
configure it. `make uninstall` removes it.

You can also open `DigitalRainSaver.xcodeproj` in Xcode and build either scheme. The project
file is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen);
after adding or removing source files, run `make project`.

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

## Differences from the original

- **Options are set in a panel, not a URL.** Each control corresponds to one of the original's
  URL parameters or version settings. Version aliases (`1999`, `2003`, `2021`, `throwback`,
  `updated`) aren't listed separately.
- **Colors are stored as RGB.** The original accepts HSL or RGB; the color pickers here cover both.
- **The image effect uses a file you choose**, not a URL. With no file chosen it shows a
  generated color wash instead of the original's default picture.
- **The mirror effect's camera and click ripples only work in the preview app.** macOS doesn't
  let screen savers use the camera, and any click dismisses a screen saver.
- **There is a CRT monitor effect, which the original does not have.** It is an optional last
  step (under Rendering) that shows the finished picture as if on a cathode ray tube, and it
  works with every version and effect. It is off by default.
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
| `Sources/Shared/SettingsView.swift` | The settings panel |
| `Sources/Saver/` | The `ScreenSaverView` and its options sheet |
| `Sources/Preview/` | The preview app and snapshot tool |
| `Resources/Assets/` | Glyph and texture images from the original |
