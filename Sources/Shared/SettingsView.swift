// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// The original is configured with URL parameters; this is a settings panel for the same options.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Building blocks

private extension View {
	/// A help tag, when there is something to say.
	@ViewBuilder func help(_ text: String?) -> some View {
		if let text {
			help(Text(text))
		} else {
			self
		}
	}
}

/// A slider with its value beside it, which can also be typed.
private struct SliderRow: View {
	let label: String
	@Binding var value: Double
	let range: ClosedRange<Double>
	var digits = 2
	var help: String?

	/// A typed number is held to the same range as the slider, so the two always agree.
	private var clamped: Binding<Double> {
		Binding(get: { value }, set: { value = $0.clamped(to: range, fallback: value) })
	}

	var body: some View {
		LabeledContent {
			HStack(spacing: 8) {
				Slider(value: $value, in: range) { Text(label) }
					.labelsHidden()
					.frame(width: 140)
				TextField(label, value: clamped, format: .number.precision(.fractionLength(0...digits)))
					.labelsHidden()
					.textFieldStyle(.roundedBorder)
					.multilineTextAlignment(.trailing)
					.monospacedDigit()
					.frame(width: 60)
			}
		} label: {
			Text(label)
		}
		.help(help)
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
			value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()).clamped(to: range) }),
			range: Double(range.lowerBound)...Double(range.upperBound),
			digits: 0,
			help: help
		)
	}
}

/// A small whole number: a field with a stepper.
private struct StepperRow: View {
	let label: String
	@Binding var value: Int
	let range: ClosedRange<Int>
	var help: String?

	private var clamped: Binding<Int> {
		Binding(get: { value }, set: { value = $0.clamped(to: range) })
	}

	var body: some View {
		LabeledContent {
			HStack(spacing: 4) {
				TextField(label, value: clamped, format: .number)
					.labelsHidden()
					.textFieldStyle(.roundedBorder)
					.multilineTextAlignment(.trailing)
					.monospacedDigit()
					.frame(width: 60)
				Stepper(label, value: clamped, in: range)
					.labelsHidden()
			}
		} label: {
			Text(label)
		}
		.help(help)
	}
}

private struct PickerRow<Value: Hashable & Identifiable>: View {
	let label: String
	@Binding var selection: Value
	let options: [Value]
	let title: (Value) -> String
	var help: String?

	var body: some View {
		Picker(label, selection: $selection) {
			ForEach(options) { option in
				Text(title(option)).tag(option)
			}
		}
		.help(help)
	}
}

private extension RainColor {
	/// This color as SwiftUI's kind, for color wells.
	var swiftUIColor: Color {
		get { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
		set {
			let converted = NSColor(newValue).usingColorSpace(.sRGB) ?? .black
			self = RainColor(Double(converted.redComponent), Double(converted.greenComponent), Double(converted.blueComponent))
		}
	}
}

private struct ColorRow: View {
	let label: String
	@Binding var color: RainColor
	var help: String?

	var body: some View {
		ColorPicker(label, selection: $color.swiftUIColor, supportsOpacity: false)
			.help(help)
	}
}

// MARK: - Settings panel

/// Every option, in tabs.
struct SettingsPanel: View {
	@ObservedObject var settings: RainSettings

	@State private var tab = Tab.glyphs
	@State private var versionToConfirm: RainVersion?
	@State private var isConfirmingReset = false
	@State private var importFailed = false

	private enum Tab: String, CaseIterable, Identifiable {
		case glyphs = "Glyphs"
		case motion = "Motion"
		case color = "Color"
		case glow = "Glow"
		case effects = "Effects"
		case display = "Display"

		var id: String { rawValue }
	}

	private var config: Binding<RainConfig> { $settings.config }

	/// Choosing a style replaces every option, so ask first if that would lose any changes.
	private var versionBinding: Binding<RainVersion> {
		Binding(
			get: { settings.config.version },
			set: { version in
				guard version != settings.config.version else { return }
				if settings.isModified {
					versionToConfirm = version
				} else {
					settings.apply(version: version)
				}
			}
		)
	}

	private var effectBinding: Binding<RainEffect> {
		Binding(get: { settings.config.effect }, set: { settings.apply(effect: $0) })
	}

	/// The glyphs only look right turned by quarter turns, so those are what is offered.
	private var rotationBinding: Binding<Int> {
		Binding(
			get: { ((Int((settings.config.glyphRotation / 90).rounded()) % 4) + 4) % 4 * 90 },
			set: { settings.config.glyphRotation = Double($0) }
		)
	}

	var body: some View {
		VStack(spacing: 0) {
			HStack {
				Picker("Style", selection: versionBinding) {
					ForEach(RainVersion.allCases) { version in
						Text(version.displayName).tag(version)
					}
				}
				.fixedSize()
				.help("The look to start from. Each one sets every option below.")
				Spacer()
				Button("Restore Defaults") {
					isConfirmingReset = true
				}
				.disabled(!settings.isModified)
				.help("Undo your changes to this style")
			}
			.padding(.horizontal, 20)
			.padding(.top, 14)
			.padding(.bottom, 10)

			Picker("Section", selection: $tab) {
				ForEach(Tab.allCases) { tab in
					Text(tab.rawValue).tag(tab)
				}
			}
			.pickerStyle(.segmented)
			.labelsHidden()
			.padding(.horizontal, 20)

			Form {
				switch tab {
				case .glyphs: glyphs
				case .motion: motion
				case .color: color
				case .glow: glow
				case .effects: effects
				case .display: display
				}
			}
			.formStyle(.grouped)
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.confirmationDialog(
			"Switch to \(versionToConfirm?.displayName ?? "")?",
			isPresented: Binding(get: { versionToConfirm != nil }, set: { if !$0 { versionToConfirm = nil } }),
			presenting: versionToConfirm
		) { version in
			Button("Switch") { settings.apply(version: version) }
		} message: { _ in
			Text("Your changes to \(settings.config.version.displayName) will be lost.")
		}
		.confirmationDialog("Restore the defaults for \(settings.config.version.displayName)?", isPresented: $isConfirmingReset) {
			Button("Restore Defaults") { settings.apply(version: settings.config.version) }
		} message: {
			Text("Your changes to this style will be lost.")
		}
		.alert("The image couldn't be used.", isPresented: $importFailed) {
			Button("OK") {}
		} message: {
			Text("Digital Rain could not make its own copy of the file.")
		}
	}

	// MARK: Tabs

	@ViewBuilder private var glyphs: some View {
		Section("Glyphs") {
			PickerRow(label: "Font", selection: config.font, options: RainFont.allCases, title: \.displayName, help: "The set of glyphs to draw")
			IntSliderRow(label: "Columns", value: config.numColumns, range: 10...250, help: "The number of columns (and rows) of glyphs")
				.disabled(settings.config.matchGlyphSize)
			Toggle("Same glyph size on every display", isOn: config.matchGlyphSize)
				.help("Work out the number of columns from the size of each display, so that glyphs are as large on one as on another")
			SliderRow(label: "Glyph width (mm)", value: config.glyphSize, range: 2...20, help: "How wide a glyph is on the display itself, in millimetres")
				.disabled(!settings.config.matchGlyphSize)
			Toggle("Mirror glyphs", isOn: config.glyphFlip)
				.help("Reflect each glyph left to right")
			Picker("Rotation", selection: rotationBinding) {
				ForEach([0, 90, 180, 270], id: \.self) { angle in
					Text("\(angle)°").tag(angle)
				}
			}
			.help("Turn each glyph in place")
			SliderRow(label: "Height to width", value: config.glyphHeightToWidth, range: 0.5...3, help: "How tall each glyph is, relative to its width")
			SliderRow(label: "Glyph edge crop", value: config.glyphEdgeCrop, range: 0...0.5, help: "How much of the border around each glyph in the font is trimmed away")
		}
		Section("Surface Textures") {
			PickerRow(label: "Base texture", selection: config.baseTexture, options: RainTexture.allCases, title: \.displayName, help: "A texture applied to the glyphs")
			PickerRow(label: "Glint texture", selection: config.glintTexture, options: RainTexture.allCases, title: \.displayName, help: "A texture applied to the glints")
		}
	}

	@ViewBuilder private var motion: some View {
		Section("Speed") {
			SliderRow(label: "Animation speed", value: config.animationSpeed, range: 0...4, help: "How fast everything moves")
			SliderRow(label: "Fall speed", value: config.fallSpeed, range: -2...2, help: "How fast raindrops move down the screen. Near zero, you can see that the glyphs themselves never move.")
			SliderRow(label: "Glyph change speed", value: config.cycleSpeed, range: 0...1, digits: 3, help: "How fast glyphs change into other glyphs")
			StepperRow(label: "Frames between changes", value: config.cycleFrameSkip, range: 1...30, help: "The fewest frames between one change of glyphs and the next")
			SliderRow(label: "Frame rate (fps)", value: config.fps, range: 1...60, digits: 0, help: "How many times a second the picture is redrawn")
		}
		Section("Raindrops") {
			SliderRow(label: "Raindrop length", value: config.raindropLength, range: 0.05...3, help: "How long each raindrop's trail is")
			SliderRow(label: "Fade speed", value: config.brightnessDecay, range: 0.01...1, help: "How quickly glyphs light up and dim")
			SliderRow(label: "Slant (degrees)", value: config.slant, range: -180...180, digits: 1, help: "The angle the rain falls at")
				.disabled(settings.config.volumetric)
		}
		Section {
			Toggle("Skip intro", isOn: config.skipIntro)
				.help("When off, the rain starts from an empty screen")
			Toggle("Loop (experimental)", isOn: config.loops)
				.help("Makes the rain repeat, so that it can be recorded as a looping video. Unfinished.")
		} header: {
			Text("Start")
		}
	}

	@ViewBuilder private var color: some View {
		Section {
			PickerRow(label: "Color mode", selection: effectBinding, options: RainEffect.allCases, title: \.displayName, help: "How the brightness of the glyphs is turned into color")
			switch settings.config.effect {
			case .palette:
				PaletteEditor(palette: config.palette)
			case .customStripes:
				StripeEditor(stripes: config.stripeColors)
			case .image:
				imageChooser
			case .mirror:
				Toggle("Use camera", isOn: config.useCamera)
					.disabled(!CameraCapture.isAvailableInThisProcess)
					.help("Blend the rain with the camera's picture")
			case .none, .pride, .transPride:
				EmptyView()
			}
		} header: {
			Text("Coloring")
		} footer: {
			switch settings.config.effect {
			case .image:
				Text("The rain reveals the image. Digital Rain keeps its own copy of the file you choose.")
			case .mirror:
				Text(
					CameraCapture.isAvailableInThisProcess
						? "Click the rain to make ripples."
						: "macOS doesn't let screen savers use the camera or respond to clicks, so the camera and ripples only work in the Digital Rain Preview app."
				)
			case .none:
				Text("A behind-the-scenes view of how the effect is put together.")
			case .palette, .pride, .transPride, .customStripes:
				EmptyView()
			}
		}
		Section("Background") {
			ColorRow(label: "Background color", color: config.backgroundColor, help: "The color behind the glyphs")
		}
		Section {
			Toggle("Separate cursor color", isOn: config.isolateCursor)
				.help("Give the cursor, the bright glyph at the bottom of each raindrop, a color of its own")
			Group {
				ColorRow(label: "Cursor color", color: config.cursorColor)
				SliderRow(label: "Cursor glow", value: config.cursorIntensity, range: 0...5, help: "How brightly the cursors glow")
			}
			.disabled(!settings.config.isolateCursor)
		} header: {
			Text("Cursor")
		}
		Section {
			Toggle("Show glints", isOn: config.isolateGlint)
				.help("Draw the highlights that some glyphs have")
			Group {
				ColorRow(label: "Glint color", color: config.glintColor)
				SliderRow(label: "Glint glow", value: config.glintIntensity, range: 0...5, help: "How brightly the glints glow")
			}
			.disabled(!settings.config.isolateGlint)
		} header: {
			Text("Glints")
		} footer: {
			if settings.config.font.glintMSDF == nil {
				Text("Only the Resurrections font has glints.")
			}
		}
	}

	@ViewBuilder private var imageChooser: some View {
		LabeledContent("Image") {
			HStack {
				Text(settings.config.backgroundImagePath.map(RainSettings.imageName(forPath:)) ?? "Built-in color wash")
					.foregroundStyle(.secondary)
					.lineLimit(1)
					.truncationMode(.middle)
				Button("Choose…", action: chooseImage)
				if settings.config.backgroundImagePath != nil {
					Button("Remove Image") { settings.config.backgroundImagePath = nil }
				}
			}
		}
	}

	private func chooseImage() {
		let panel = NSOpenPanel()
		panel.allowedContentTypes = [.image]
		panel.allowsMultipleSelection = false
		panel.canChooseDirectories = false
		panel.prompt = "Choose"
		panel.message = "Choose an image for the rain to reveal."
		let finish: (NSApplication.ModalResponse) -> Void = { response in
			if response == .OK, let url = panel.url, !settings.importBackgroundImage(from: url) {
				importFailed = true
			}
		}
		// Attached to the window it belongs to, when there is one
		if let window = NSApp.keyWindow {
			panel.beginSheetModal(for: window, completionHandler: finish)
		} else {
			panel.begin(completionHandler: finish)
		}
	}

	@ViewBuilder private var glow: some View {
		Section("Glow") {
			SliderRow(label: "Glow strength", value: config.bloomStrength, range: 0...1, help: "How bright the glow around the glyphs is")
			SliderRow(label: "Glow quality", value: config.bloomSize, range: 0...1, help: "How finely the glow is drawn. Lower values use less power.")
			SliderRow(label: "Glow threshold", value: config.highPassThreshold, range: 0...1, help: "How bright a glyph must be before it glows")
		}
		Section("Glyph Brightness") {
			SliderRow(label: "Brightness", value: config.baseBrightness, range: -2...1, help: "The brightness of the glyphs, before the glow is added")
			SliderRow(label: "Contrast", value: config.baseContrast, range: 0...4, help: "The contrast of the glyphs, before the glow is added")
			SliderRow(label: "Fixed brightness", value: config.brightnessOverride, range: 0...1, help: "Gives every lit glyph the same brightness. Off at zero.")
			SliderRow(label: "Fixed brightness cutoff", value: config.brightnessThreshold, range: 0...1, help: "How bright a glyph must be to count as lit")
				.disabled(settings.config.brightnessOverride <= 0)
			SliderRow(label: "Dithering", value: config.ditherMagnitude, range: 0...1, help: "Random darkening of pixels, which hides bands in the color")
		}
		Section("Glint Brightness") {
			SliderRow(label: "Brightness", value: config.glintBrightness, range: -3...1, help: "The brightness of the glints, before the glow is added")
			SliderRow(label: "Contrast", value: config.glintContrast, range: 0...5, help: "The contrast of the glints, before the glow is added")
		}
		.disabled(!settings.config.isolateGlint)
	}

	@ViewBuilder private var effects: some View {
		Section {
			Toggle("3D rain", isOn: config.volumetric)
				.help("Draw the rain with depth, slowly coming toward you")
			Group {
				SliderRow(label: "Approach speed", value: config.forwardSpeed, range: 0...2, help: "How fast the rain comes toward you")
				SliderRow(label: "Density", value: config.density, range: 0.1...4, help: "How many raindrops there are")
				SliderRow(label: "Vertical spacing", value: config.glyphVerticalSpacing, range: 0.5...3, help: "The distance between glyphs in a column, relative to their height")
				Toggle("Isometric view", isOn: config.isometric)
					.help("Look at the rain from a fixed diagonal angle, without perspective")
			}
			.disabled(!settings.config.volumetric)
		} header: {
			Text("3D")
		}
		Section {
			Toggle("Arc across the screen", isOn: config.isPolar)
				.help("Lay the glyphs out in arcs rather than a grid")
				.disabled(settings.config.volumetric)
		} header: {
			Text("Layout")
		} footer: {
			if settings.config.volumetric {
				Text("Arcs aren't available with 3D rain.")
			}
		}
		Section {
			Toggle("Thunder", isOn: config.hasThunder)
				.help("Lightning lights up the rain from time to time")
		} header: {
			Text("Thunder")
		} footer: {
			if settings.config.hasThunder {
				Text(
					RainRenderer.isFlashingReduced
						? "Thunder is left out while Reduce Motion or Dim Flashing Lights is turned on in Accessibility settings."
						: "Thunder makes the screen flash."
				)
			}
		}
		Section("Ripples") {
			PickerRow(label: "Ripple shape", selection: config.rippleType, options: RippleType.allCases, title: \.displayName, help: "The shape of the waves that pass through the rain")
			Group {
				SliderRow(label: "Thickness", value: config.rippleThickness, range: 0...1, help: "How wide each ripple is")
				SliderRow(label: "Size", value: config.rippleScale, range: 1...60, digits: 1, help: "How large the ripples are")
				SliderRow(label: "Speed", value: config.rippleSpeed, range: 0...1, help: "How fast the ripples spread")
			}
			.disabled(settings.config.rippleType == .none)
		}
	}

	@ViewBuilder private var display: some View {
		Section("Quality") {
			SliderRow(label: "Resolution", value: config.resolution, range: 0.1...1, help: "The size of the picture, relative to the screen. Lower values use less power, especially on high resolution displays.")
			Toggle("16-bit color", isOn: config.useHalfFloat)
				.help("Draw with 16 bits per color channel rather than 8. Smoother, and uses more memory.")
		}
		Section {
			Toggle("CRT monitor effect", isOn: config.crt.enabled)
				.help("Show the rain as if on an old tube monitor")
			Group {
				SliderRow(label: "Strength", value: config.crt.intensity, range: 0...1, help: "The overall strength of the effect. It scales everything below.")
				SliderRow(label: "Screen curve", value: config.crt.curvature, range: 0...2, help: "How much the screen bulges")
				SliderRow(label: "Scanlines", value: config.crt.scanlines, range: 0...1, help: "How dark the gaps between scanlines are")
				SliderRow(label: "Scanline count", value: config.crt.scanlineCount, range: 100...1000, digits: 0, help: "The number of scanlines from top to bottom. At most one for every three pixels of the screen.")
				SliderRow(label: "Phosphor stripes", value: config.crt.mask, range: 0...1, help: "The strength of the red, green and blue stripes")
				SliderRow(label: "Color fringing", value: config.crt.aberration, range: 0...2, help: "How far red and blue separate toward the edges")
				SliderRow(label: "Vignette", value: config.crt.vignette, range: 0...1, help: "Darkening toward the corners")
				SliderRow(label: "Flicker", value: config.crt.flicker, range: 0...1, help: "A slight wavering of the brightness")
			}
			.disabled(!settings.config.crt.enabled)
		} header: {
			Text("CRT Monitor")
		}
	}
}

// MARK: - Palette and stripes

private struct PaletteEditor: View {
	@Binding var palette: [PaletteStop]

	private var gradient: Gradient {
		let sorted = palette.sorted { $0.at < $1.at }
		return Gradient(stops: sorted.map { Gradient.Stop(color: $0.color.swiftUIColor, location: $0.at.clamped(to: 0...1, fallback: 0)) })
	}

	var body: some View {
		LabeledContent("Palette") {
			RoundedRectangle(cornerRadius: 4)
				.fill(LinearGradient(gradient: gradient, startPoint: .leading, endPoint: .trailing))
				.frame(width: 240, height: 18)
				.overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
				.accessibilityHidden(true)
		}
		.help("The colors that glyphs take, from the dimmest on the left to the brightest on the right")

		ForEach(Array($palette.enumerated()), id: \.element.id) { index, $stop in
			let name = "Color \(index + 1) of \(palette.count)"
			LabeledContent {
				HStack(spacing: 8) {
					Slider(value: $stop.at, in: 0...1) { Text("\(name), brightness") }
						.labelsHidden()
						.frame(width: 140)
					Text(stop.at, format: .number.precision(.fractionLength(2)))
						.monospacedDigit()
						.frame(width: 36, alignment: .trailing)
						.accessibilityHidden(true)
					Button {
						palette.removeAll { $0.id == stop.id }
					} label: {
						Label("Remove \(name)", systemImage: "minus.circle")
							.labelStyle(.iconOnly)
					}
					.buttonStyle(.borderless)
					.disabled(palette.count <= 1)
					.help("Remove this color")
				}
			} label: {
				ColorPicker(name, selection: $stop.color.swiftUIColor, supportsOpacity: false)
					.labelsHidden()
			}
		}

		LabeledContent("") {
			Button("Add Color") {
				palette.append(PaletteStop(palette.max { $0.at < $1.at }?.color ?? .white, at: 1))
			}
			.disabled(palette.count >= RainConfig.maxPaletteStops)
		}
	}
}

private struct StripeEditor: View {
	@Binding var stripes: [StripeColor]

	/// The most stripes that fit in a row of the settings.
	private let limit = 10

	var body: some View {
		LabeledContent("Stripes") {
			HStack(spacing: 6) {
				ForEach(Array($stripes.enumerated()), id: \.element.id) { index, $stripe in
					ColorPicker("Stripe \(index + 1) of \(stripes.count)", selection: $stripe.color.swiftUIColor, supportsOpacity: false)
						.labelsHidden()
				}
			}
		}
		.help("The colors of the stripes, from left to right")

		LabeledContent("") {
			HStack {
				Button("Add Stripe") {
					stripes.append(StripeColor(stripes.last?.color ?? .white))
				}
				.disabled(stripes.count >= limit)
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
					.foregroundStyle(.secondary)
				// Left in the accent color, so that it reads as a link
				Link("matrix by Rezmason", destination: URL(string: "https://github.com/Rezmason/matrix")!)
			}
			Text("This Metal version is an AI-generated conversion of that work.")
				.foregroundStyle(.secondary)
				.fixedSize(horizontal: false, vertical: true)
		}
		.font(.callout)
	}
}

// MARK: - Screen saver options sheet

/// The sheet shown by the screen saver's Options button: a live preview beside the settings.
struct SettingsSheet: View {
	/// Kept a little wider than the System Settings window it appears over, which is the
	/// least that fits a preview beside the settings.
	static let size = CGSize(width: 780, height: 560)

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
						.accessibilityLabel("Preview of the rain")
					CreditsView()
					Spacer()
				}
				.padding(16)
				.frame(width: 280)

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
		.frame(width: SettingsSheet.size.width, height: SettingsSheet.size.height)
	}
}
