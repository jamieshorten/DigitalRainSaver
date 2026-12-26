// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// The original is configured with URL parameters; this is a settings panel for the same options.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Building blocks

private let labelWidth: CGFloat = 150

private struct Row<Content: View>: View {
	let label: String
	var help: String?
	@ViewBuilder var content: Content

	var body: some View {
		HStack(spacing: 8) {
			Text(label)
				.frame(width: labelWidth, alignment: .leading)
				.help(help ?? "")
			content
		}
	}
}

private struct SliderRow: View {
	let label: String
	@Binding var value: Double
	let range: ClosedRange<Double>
	var help: String?
	var digits = 2

	/// A typed number is held to the same range as the slider, so the two always agree.
	private var clamped: Binding<Double> {
		Binding(get: { value }, set: { value = $0.clamped(to: range, fallback: value) })
	}

	var body: some View {
		Row(label: label, help: help) {
			Slider(value: $value, in: range)
			TextField("", value: clamped, format: .number.precision(.fractionLength(0...digits)))
				.textFieldStyle(.roundedBorder)
				.multilineTextAlignment(.trailing)
				.frame(width: 64)
				.accessibilityLabel(label)
		}
	}
}

private struct IntSliderRow: View {
	let label: String
	@Binding var value: Int
	let range: ClosedRange<Int>
	var help: String?

	var body: some View {
		SliderRow(
			label: label,
			value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }),
			range: Double(range.lowerBound)...Double(range.upperBound),
			help: help,
			digits: 0
		)
	}
}

private struct ToggleRow: View {
	let label: String
	@Binding var isOn: Bool
	var help: String?

	var body: some View {
		Row(label: label, help: help) {
			Toggle(label, isOn: $isOn)
				.labelsHidden()
				.toggleStyle(.switch)
				.controlSize(.small)
			Spacer()
		}
	}
}

private struct PickerRow<Value: Hashable & Identifiable>: View {
	let label: String
	@Binding var selection: Value
	let options: [Value]
	let title: (Value) -> String
	var help: String?

	var body: some View {
		Row(label: label, help: help) {
			Picker(label, selection: $selection) {
				ForEach(options) { option in
					Text(title(option)).tag(option)
				}
			}
			.labelsHidden()
			Spacer(minLength: 0)
		}
	}
}

private extension RainColor {
	var color: Color {
		Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
	}

	init(_ color: Color) {
		let converted = NSColor(color).usingColorSpace(.sRGB) ?? .black
		self.init(Double(converted.redComponent), Double(converted.greenComponent), Double(converted.blueComponent))
	}

	var binding: Color {
		get { color }
		set { self = RainColor(newValue) }
	}
}

private struct ColorRow: View {
	let label: String
	@Binding var color: RainColor
	var help: String?

	var body: some View {
		Row(label: label, help: help) {
			ColorPicker(label, selection: $color.binding, supportsOpacity: false)
				.labelsHidden()
			Spacer()
		}
	}
}

private struct Section<Content: View>: View {
	let title: String
	@ViewBuilder var content: Content

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			Text(title)
				.font(.headline)
			content
		}
		.padding(.bottom, 10)
	}
}

private struct Page<Content: View>: View {
	@ViewBuilder var content: Content

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 8) {
				content
			}
			.padding(16)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}

private struct Note: View {
	let text: String

	init(_ text: String) {
		self.text = text
	}

	var body: some View {
		Text(text)
			.font(.callout)
			.foregroundStyle(.secondary)
			.fixedSize(horizontal: false, vertical: true)
	}
}

// MARK: - Settings panel

/// The tabbed list of every option.
struct SettingsPanel: View {
	@ObservedObject var settings: RainSettings

	@State private var tab = Tab.glyphs

	private enum Tab: String, CaseIterable, Identifiable {
		case glyphs = "Glyphs"
		case motion = "Motion"
		case color = "Color"
		case glow = "Glow"
		case space = "3D & Effects"
		case rendering = "Rendering"

		var id: String { rawValue }
	}

	private var config: Binding<RainConfig> { $settings.config }

	private var versionBinding: Binding<RainVersion> {
		Binding(get: { settings.config.version }, set: { settings.apply(version: $0) })
	}

	/// Mirrors the original: choosing a non-default effect also makes the cursor and glint white.
	private var effectBinding: Binding<RainEffect> {
		Binding(
			get: { settings.config.effect },
			set: { effect in
				guard effect != settings.config.effect else { return }
				settings.config.effect = effect
				if effect == .palette {
					let preset = RainConfig.preset(settings.config.version)
					settings.config.cursorColor = preset.cursorColor
					settings.config.cursorIntensity = preset.cursorIntensity
					settings.config.glintColor = preset.glintColor
				} else {
					settings.config.applyEffectDefaults()
				}
			}
		)
	}

	var body: some View {
		VStack(spacing: 0) {
			HStack {
				Text("Version")
					.font(.headline)
				Picker("Version", selection: versionBinding) {
					ForEach(RainVersion.allCases) { version in
						Text(version.displayName).tag(version)
					}
				}
				.labelsHidden()
				.help("The version of the Matrix to simulate. Choosing one resets every option below to that version's values.")
				Button("Reset") {
					settings.apply(version: settings.config.version)
				}
				.help("Discard your changes to this version")
			}
			.padding(.horizontal, 16)
			.padding(.vertical, 10)

			Picker("Section", selection: $tab) {
				ForEach(Tab.allCases) { tab in
					Text(tab.rawValue).tag(tab)
				}
			}
			.pickerStyle(.segmented)
			.labelsHidden()
			.padding(.horizontal, 16)

			Group {
				switch tab {
				case .glyphs: glyphs
				case .motion: motion
				case .color: color
				case .glow: glow
				case .space: space
				case .rendering: rendering
				}
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
		}
	}

	// MARK: Tabs

	private var glyphs: some View {
		Page {
			Section(title: "Glyphs") {
				PickerRow(label: "Font", selection: config.font, options: RainFont.allCases, title: \.displayName, help: "The set of glyphs to draw")
				IntSliderRow(label: "Columns", value: config.numColumns, range: 10...250, help: "The number of columns (and rows) to draw")
				ToggleRow(label: "Flip glyphs", isOn: config.glyphFlip, help: "Horizontally reflect the glyphs")
				SliderRow(label: "Glyph rotation", value: config.glyphRotation, range: 0...360, help: "The angle to rotate the glyphs in place, in degrees. Multiples of 90° look best.", digits: 0)
				SliderRow(label: "Height to width", value: config.glyphHeightToWidth, range: 0.5...3, help: "The aspect ratio of glyphs")
				SliderRow(label: "Vertical spacing", value: config.glyphVerticalSpacing, range: 0.5...3, help: "The ratio of the vertical distance between glyphs to their height (3D mode)")
				SliderRow(label: "Edge crop", value: config.glyphEdgeCrop, range: 0...0.5, help: "The border around a glyph in the font texture that is cropped out")
			}
			Section(title: "Surface textures") {
				PickerRow(label: "Base texture", selection: config.baseTexture, options: RainTexture.allCases, title: \.displayName, help: "A texture applied to the base layer of the glyphs")
				PickerRow(label: "Glint texture", selection: config.glintTexture, options: RainTexture.allCases, title: \.displayName, help: "A texture applied to the glint layer of the glyphs")
			}
		}
	}

	private var motion: some View {
		Page {
			Section(title: "Speed") {
				SliderRow(label: "Animation speed", value: config.animationSpeed, range: 0...4, help: "The global rate that all animations progress")
				SliderRow(label: "Fall speed", value: config.fallSpeed, range: -2...2, help: "The speed the raindrops progress downwards. Try a number close to 0 to see that the glyphs never move.")
				SliderRow(label: "Cycle speed", value: config.cycleSpeed, range: 0...1, help: "The speed that glyphs change their symbol", digits: 3)
				IntSliderRow(label: "Cycle frame skip", value: config.cycleFrameSkip, range: 1...30, help: "The minimum number of frames between glyphs cycling")
				SliderRow(label: "Frame rate", value: config.fps, range: 1...60, help: "The target frame rate of the effect", digits: 0)
			}
			Section(title: "Raindrops") {
				SliderRow(label: "Raindrop length", value: config.raindropLength, range: 0.05...3, help: "The vertical scale of raindrops in the columns")
				SliderRow(label: "Brightness decay", value: config.brightnessDecay, range: 0.01...1, help: "The rate at which glyphs light up and dim")
				SliderRow(label: "Slant", value: config.slant, range: -180...180, help: "The angle that the 2D raindrops fall, in degrees", digits: 1)
			}
			Section(title: "Start") {
				ToggleRow(label: "Skip intro", isOn: config.skipIntro, help: "When off, the rain starts from a blank screen")
				ToggleRow(label: "Loop", isOn: config.loops, help: "A work in progress in the original: makes the effect repeat, so it can be recorded as a looping video")
			}
		}
	}

	private var color: some View {
		Page {
			Section(title: "Effect") {
				PickerRow(label: "Effect", selection: effectBinding, options: RainEffect.allCases, title: \.displayName, help: "How glyph brightness is turned into color")
				switch settings.config.effect {
				case .palette:
					PaletteEditor(palette: config.palette)
				case .customStripes:
					StripeEditor(stripes: config.stripeColors)
				case .image:
					imageChooser
				case .mirror:
					ToggleRow(label: "Use camera", isOn: config.useCamera, help: "Blend the rain with the camera feed")
					Note(
						CameraCapture.isAvailableInThisProcess
							? "Click the rain to make ripples."
							: "macOS doesn't let screen savers use the camera or receive clicks, so the camera feed and ripples only appear in the Digital Rain Preview app."
					)
				case .none:
					Note("A behind-the-scenes look at the anatomy of the effect.")
				case .pride, .transPride:
					EmptyView()
				}
				if settings.config.effect != .palette {
					Note("As in the original, switching to another effect makes the cursor and glint white. You can change them below.")
				}
			}
			Section(title: "Colors") {
				ColorRow(label: "Background", color: config.backgroundColor, help: "The color behind the glyphs")
				ToggleRow(label: "Isolate cursor", isOn: config.isolateCursor, help: "Whether the cursor (the brightest glyph at the bottom of a raindrop) has its own color")
				ColorRow(label: "Cursor color", color: config.cursorColor)
				SliderRow(label: "Cursor intensity", value: config.cursorIntensity, range: 0...5, help: "The brightness of the cursors' glow")
				ToggleRow(label: "Isolate glint", isOn: config.isolateGlint, help: "Whether the glint (highlights on certain symbols; only the Resurrections font has them) appears")
				ColorRow(label: "Glint color", color: config.glintColor)
				SliderRow(label: "Glint intensity", value: config.glintIntensity, range: 0...5, help: "The brightness of the glint glow")
			}
		}
	}

	private var imageChooser: some View {
		VStack(alignment: .leading, spacing: 8) {
			Row(label: "Image") {
				Text(settings.config.backgroundImagePath == nil ? "Built-in color wash" : "Custom image")
					.foregroundStyle(.secondary)
				Spacer()
				Button("Choose…", action: chooseImage)
				if settings.config.backgroundImagePath != nil {
					Button("Clear") { settings.config.backgroundImagePath = nil }
				}
			}
			Note("The rain reveals this image. The original loads a picture from a URL; here you pick a file, which is copied into the screen saver's own storage.")
		}
	}

	private func chooseImage() {
		let panel = NSOpenPanel()
		panel.allowedContentTypes = [.image]
		panel.allowsMultipleSelection = false
		panel.canChooseDirectories = false
		panel.begin { response in
			if response == .OK, let url = panel.url {
				settings.importBackgroundImage(from: url)
			}
		}
	}

	private var glow: some View {
		Page {
			Section(title: "Bloom") {
				SliderRow(label: "Bloom strength", value: config.bloomStrength, range: 0...1, help: "The intensity of the glow")
				SliderRow(label: "Bloom size", value: config.bloomSize, range: 0...1, help: "The glow quality. Lowering this may help the rain run smoother.")
				SliderRow(label: "High pass threshold", value: config.highPassThreshold, range: 0...1, help: "The minimum brightness that is still blurred")
			}
			Section(title: "Brightness") {
				SliderRow(label: "Base brightness", value: config.baseBrightness, range: -2...1, help: "The brightness of the glyphs, before any effects are applied")
				SliderRow(label: "Base contrast", value: config.baseContrast, range: 0...4, help: "The contrast of the glyphs, before any effects are applied")
				SliderRow(label: "Glint brightness", value: config.glintBrightness, range: -3...1, help: "The brightness of the glints, before any effects are applied")
				SliderRow(label: "Glint contrast", value: config.glintContrast, range: 0...5, help: "The contrast of the glints, before any effects are applied")
				SliderRow(label: "Brightness override", value: config.brightnessOverride, range: 0...1, help: "A fixed brightness for all visible glyphs. Only used if it is greater than 0.")
				SliderRow(label: "Brightness threshold", value: config.brightnessThreshold, range: 0...1, help: "The minimum brightness for a glyph to still be considered visible (used by the override)")
				SliderRow(label: "Dither", value: config.ditherMagnitude, range: 0...1, help: "The amount to randomly darken pixels, to conceal banding")
			}
		}
	}

	private var space: some View {
		Page {
			Section(title: "3D") {
				ToggleRow(label: "Volumetric", isOn: config.volumetric, help: "Render the glyphs with depth, slowly approaching the eye")
				SliderRow(label: "Forward speed", value: config.forwardSpeed, range: 0...2, help: "The rate that the 3D raindrops approach")
					.disabled(!settings.config.volumetric)
				SliderRow(label: "Density", value: config.density, range: 0.1...4, help: "The number of 3D raindrops to draw, proportional to the default")
					.disabled(!settings.config.volumetric)
				ToggleRow(label: "Isometric", isOn: config.isometric, help: "View the 3D rain from a fixed diagonal angle, without perspective")
					.disabled(!settings.config.volumetric)
			}
			Section(title: "Layout") {
				ToggleRow(label: "Polar", isOn: config.isPolar, help: "Whether the glyphs arc across the screen or sit in a standard grid (2D only)")
					.disabled(settings.config.volumetric)
			}
			Section(title: "Thunder & ripples") {
				ToggleRow(label: "Thunder", isOn: config.hasThunder, help: "Adds dramatic lightning flashes")
				PickerRow(label: "Ripple", selection: config.rippleType, options: RippleType.allCases, title: \.displayName, help: "The variety of the ripple effect")
				Group {
					SliderRow(label: "Ripple thickness", value: config.rippleThickness, range: 0...1)
					SliderRow(label: "Ripple scale", value: config.rippleScale, range: 1...60, digits: 1)
					SliderRow(label: "Ripple speed", value: config.rippleSpeed, range: 0...1)
				}
				.disabled(settings.config.rippleType == .none)
			}
		}
	}

	private var rendering: some View {
		Page {
			Section(title: "Rendering") {
				SliderRow(label: "Resolution", value: config.resolution, range: 0.1...1, help: "The image size, relative to the screen size. Lowering this may improve performance, especially on high pixel density displays.")
				ToggleRow(label: "Half float buffers", isOn: config.useHalfFloat, help: "Render with 16-bit floating point color buffers instead of 8-bit ones")
			}
			Section(title: "CRT monitor") {
				ToggleRow(label: "CRT effect", isOn: config.crt.enabled, help: "Show the rain as if on an old cathode ray tube monitor. This is an extra, not part of the original project.")
				Group {
					SliderRow(label: "Intensity", value: config.crt.intensity, range: 0...1, help: "The overall strength of the CRT effect. It scales everything below.")
					SliderRow(label: "Curvature", value: config.crt.curvature, range: 0...2, help: "How much the screen bulges")
					SliderRow(label: "Scanlines", value: config.crt.scanlines, range: 0...1, help: "The darkness of the gaps between scanlines")
					SliderRow(label: "Scanline count", value: config.crt.scanlineCount, range: 100...1000, help: "The number of scanlines from top to bottom. Limited to one per three screen pixels.", digits: 0)
					SliderRow(label: "Phosphor mask", value: config.crt.mask, range: 0...1, help: "The strength of the red, green and blue phosphor stripes")
					SliderRow(label: "Color fringing", value: config.crt.aberration, range: 0...2, help: "How far red and blue separate toward the edges")
					SliderRow(label: "Vignette", value: config.crt.vignette, range: 0...1, help: "Darkening toward the corners")
					SliderRow(label: "Flicker", value: config.crt.flicker, range: 0...1, help: "Slight changes in brightness from frame to frame")
				}
				.disabled(!settings.config.crt.enabled)
			}
			Section(title: "Not included") {
				Note("A few of the original's options only make sense in a web browser or on special hardware, and are left out: the renderer choice (WebGL or WebGPU), warning suppression, and Looking Glass holographic display support.")
			}
		}
	}
}

// MARK: - Palette and stripes

private struct PaletteEditor: View {
	@Binding var palette: [PaletteStop]

	private var gradient: Gradient {
		let sorted = palette.sorted { $0.at < $1.at }
		return Gradient(stops: sorted.map { Gradient.Stop(color: $0.color.color, location: max(0, min(1, $0.at))) })
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			Row(label: "Palette", help: "The colors that glyph brightness is mapped to, from dimmest (0) to brightest (1)") {
				RoundedRectangle(cornerRadius: 4)
					.fill(LinearGradient(gradient: gradient, startPoint: .leading, endPoint: .trailing))
					.frame(height: 18)
					.overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
			}
			ForEach($palette) { $stop in
				HStack(spacing: 8) {
					Spacer().frame(width: labelWidth)
					ColorPicker("Color", selection: $stop.color.binding, supportsOpacity: false)
						.labelsHidden()
					Slider(value: $stop.at, in: 0...1)
						.accessibilityLabel("Position")
					Text(stop.at, format: .number.precision(.fractionLength(2)))
						.monospacedDigit()
						.frame(width: 36, alignment: .trailing)
					Button {
						palette.removeAll { $0.id == stop.id }
					} label: {
						Image(systemName: "minus.circle")
					}
					.buttonStyle(.borderless)
					.disabled(palette.count <= 1)
					.help("Remove this color")
				}
			}
			HStack {
				Spacer().frame(width: labelWidth)
				Button("Add Color") {
					palette.append(PaletteStop(palette.max { $0.at < $1.at }?.color ?? .white, at: 1))
				}
			}
		}
	}
}

private struct StripeEditor: View {
	@Binding var stripes: [StripeColor]

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			Row(label: "Stripe colors", help: "The colors of the vertical stripes, from left to right") {
				HStack(spacing: 6) {
					ForEach($stripes) { $stripe in
						ColorPicker("Stripe color", selection: $stripe.color.binding, supportsOpacity: false)
							.labelsHidden()
					}
				}
				Spacer(minLength: 0)
			}
			HStack {
				Spacer().frame(width: labelWidth)
				Button("Add Stripe") {
					stripes.append(StripeColor(stripes.last?.color ?? .white))
				}
				.disabled(stripes.count >= 12)
				Button("Remove Last") {
					stripes.removeLast()
				}
				.disabled(stripes.count <= 1)
			}
		}
	}
}

// MARK: - Credits

struct CreditsView: View {
	var body: some View {
		VStack(alignment: .leading, spacing: 2) {
			HStack(spacing: 4) {
				Text("Based on")
				Link("matrix by Rezmason", destination: URL(string: "https://github.com/Rezmason/matrix")!)
			}
			Text("This Metal version is an AI-generated conversion of that work.")
		}
		.font(.callout)
		.foregroundStyle(.secondary)
	}
}

// MARK: - Screen saver options sheet

/// The sheet shown by the screen saver's Options button: a live preview beside the settings.
struct SettingsSheet: View {
	@ObservedObject var settings: RainSettings
	var onCancel: () -> Void
	var onDone: () -> Void

	var body: some View {
		VStack(spacing: 0) {
			HStack(spacing: 0) {
				VStack(alignment: .leading, spacing: 12) {
					RainPreview(config: settings.config)
						.aspectRatio(16 / 10, contentMode: .fit)
						.clipShape(RoundedRectangle(cornerRadius: 8))
						.accessibilityLabel("Live preview")
					CreditsView()
					Spacer()
				}
				.padding(16)
				.frame(width: 400)

				Divider()

				SettingsPanel(settings: settings)
			}

			Divider()

			HStack {
				Spacer()
				Button("Cancel", action: onCancel)
					.keyboardShortcut(.cancelAction)
				Button("Done", action: onDone)
					.keyboardShortcut(.defaultAction)
			}
			.padding(12)
		}
		.frame(width: 940, height: 600)
	}
}
