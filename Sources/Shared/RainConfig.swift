// Digital Rain — a Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// This file is an AI-generated conversion of js/config.js from that project.

import Foundation

// MARK: - Colors

/// An RGB color with components in 0...1. The original stores colors as either HSL or RGB
/// and converts them to RGB right before use; here they are converted up front.
struct RainColor: Codable, Hashable {
	var r: Double
	var g: Double
	var b: Double

	init(_ r: Double, _ g: Double, _ b: Double) {
		self.r = r
		self.g = g
		self.b = b
	}

	/// Port of js/colorToRGB.js.
	static func hsl(_ hue: Double, _ saturation: Double, _ lightness: Double) -> RainColor {
		let a = saturation * min(lightness, 1 - lightness)
		func f(_ n: Double) -> Double {
			let k = (n + hue * 12).truncatingRemainder(dividingBy: 12)
			return lightness - a * max(-1, min(k - 3, 9 - k, 1))
		}
		return RainColor(f(0), f(8), f(4))
	}

	static let black = RainColor(0, 0, 0)
	static let white = RainColor(1, 1, 1)
}

/// A color in the palette gradient. `id` only exists so that SwiftUI can tell the rows of the
/// palette editor apart: it is not saved, and two stops with the same values are equal.
struct PaletteStop: Codable, Hashable, Identifiable {
	let id = UUID()
	var color: RainColor
	var at: Double

	init(_ color: RainColor, at: Double) {
		self.color = color
		self.at = at
	}

	private enum CodingKeys: String, CodingKey {
		case color, at
	}

	static func == (a: PaletteStop, b: PaletteStop) -> Bool {
		a.color == b.color && a.at == b.at
	}

	func hash(into hasher: inout Hasher) {
		hasher.combine(color)
		hasher.combine(at)
	}
}

/// A stripe color. As with `PaletteStop`, `id` is only for SwiftUI.
struct StripeColor: Codable, Hashable, Identifiable {
	let id = UUID()
	var color: RainColor

	init(_ color: RainColor) {
		self.color = color
	}

	private enum CodingKeys: String, CodingKey {
		case color
	}

	static func == (a: StripeColor, b: StripeColor) -> Bool {
		a.color == b.color
	}

	func hash(into hasher: inout Hasher) {
		hasher.combine(color)
	}
}

// MARK: - Enumerated options

enum RainFont: String, Codable, CaseIterable, Identifiable {
	case matrixcode, megacity, resurrections, coptic, gothic, huberfishA, huberfishD
	case gtargTenretniolleh = "gtarg_tenretniolleh"
	case gtargAlientext = "gtarg_alientext"
	case neomatrixology

	var id: String { rawValue }

	var displayName: String {
		switch self {
		case .matrixcode: return "Matrix Code (trilogy)"
		case .megacity: return "Megacity"
		case .resurrections: return "Resurrections"
		case .coptic: return "Coptic"
		case .gothic: return "Gothic"
		case .huberfishA: return "Huberfish A"
		case .huberfishD: return "Huberfish D"
		case .gtargTenretniolleh: return "gtarg — Tenretni Olleh"
		case .gtargAlientext: return "gtarg — Alien Text"
		case .neomatrixology: return "Neomatrixology"
		}
	}

	/// Resource name (without extension) of the glyph MSDF texture.
	var glyphMSDF: String {
		switch self {
		case .matrixcode: return "matrixcode_msdf"
		case .megacity: return "megacity_msdf"
		case .resurrections: return "resurrections_msdf"
		case .coptic: return "coptic_msdf"
		case .gothic: return "gothic_msdf"
		case .huberfishA: return "huberfish_a_msdf"
		case .huberfishD: return "huberfish_d_msdf"
		case .gtargTenretniolleh: return "gtarg_tenretniolleh_msdf"
		case .gtargAlientext: return "gtarg_alientext_msdf"
		case .neomatrixology: return "neomatrixology_msdf"
		}
	}

	/// Resource name of the glint MSDF texture, for fonts that have one.
	var glintMSDF: String? {
		self == .resurrections ? "resurrections_glint_msdf" : nil
	}

	var glyphSequenceLength: Int {
		switch self {
		case .matrixcode: return 57
		case .megacity: return 64
		case .resurrections: return 135
		case .coptic: return 32
		case .gothic: return 27
		case .huberfishA, .huberfishD: return 34
		case .gtargTenretniolleh: return 36
		case .gtargAlientext: return 38
		case .neomatrixology: return 12
		}
	}

	var glyphTextureGridSize: (columns: Int, rows: Int) {
		switch self {
		case .matrixcode, .megacity, .coptic, .gothic: return (8, 8)
		case .resurrections: return (13, 12)
		case .huberfishA, .huberfishD, .gtargTenretniolleh: return (6, 6)
		case .gtargAlientext: return (8, 5)
		case .neomatrixology: return (4, 4)
		}
	}
}

enum RainEffect: String, Codable, CaseIterable, Identifiable {
	case palette, pride, transPride, customStripes, image, mirror, none

	var id: String { rawValue }

	var displayName: String {
		switch self {
		case .palette: return "Palette"
		case .pride: return "Pride stripes"
		case .transPride: return "Trans pride stripes"
		case .customStripes: return "Custom stripes"
		case .image: return "Image"
		case .mirror: return "Mirror"
		case .none: return "None (debug view)"
		}
	}
}

enum RainTexture: String, Codable, CaseIterable, Identifiable {
	case none, sand, pixels, mesh, metal

	var id: String { rawValue }

	var displayName: String { rawValue.capitalized }

	var resourceName: String? {
		switch self {
		case .none: return nil
		case .sand: return "sand"
		case .pixels: return "pixel_grid"
		case .mesh: return "mesh"
		case .metal: return "metal"
		}
	}
}

enum RippleType: String, Codable, CaseIterable, Identifiable {
	case none, box, circle

	var id: String { rawValue }

	var displayName: String { rawValue.capitalized }

	/// The integer the shaders expect.
	var shaderValue: Int32 {
		switch self {
		case .none: return -1
		case .box: return 0
		case .circle: return 1
		}
	}
}

enum RainVersion: String, Codable, CaseIterable, Identifiable {
	case classic, threeD = "3d", megacity, neomatrixology, `operator`, nightmare, paradise
	case resurrections, trinity, morpheus, bugs, palimpsest, twilight

	var id: String { rawValue }

	var displayName: String {
		switch self {
		case .classic: return "Classic"
		case .threeD: return "3D"
		case .megacity: return "Megacity"
		case .neomatrixology: return "Neomatrixology"
		case .operator: return "Operator (1999)"
		case .nightmare: return "Nightmare"
		case .paradise: return "Paradise"
		case .resurrections: return "Resurrections (2021)"
		case .trinity: return "Trinity"
		case .morpheus: return "Morpheus"
		case .bugs: return "Bugs"
		case .palimpsest: return "Palimpsest"
		case .twilight: return "Twilight"
		}
	}
}

// MARK: - Lenient decoding

extension KeyedDecodingContainer {
	/// Reads a value if it is there and makes sense, and otherwise leaves `value` as it was.
	/// Saved settings are read this way, so that one missing or unreadable option (after an
	/// update that adds or changes one, say) doesn't discard all the others.
	func decode<T: Decodable>(_ key: Key, into value: inout T) {
		if let decoded = try? decodeIfPresent(T.self, forKey: key) {
			value = decoded
		}
	}
}

// MARK: - CRT

/// Settings for the CRT monitor pass. This is not part of the original project: it is an
/// extra, applied to the finished picture, so it works with every version and effect.
struct CRTSettings: Codable, Equatable {
	var enabled = false
	var intensity: Double = 1 // scales everything below
	var curvature: Double = 0.5 // how much the screen bulges
	var scanlines: Double = 0.5 // darkness of the gaps between scanlines
	var scanlineCount: Double = 300 // scanlines from top to bottom
	var mask: Double = 0.3 // strength of the red/green/blue phosphor stripes
	var aberration: Double = 0.3 // color fringing toward the edges
	var vignette: Double = 0.4 // darkening toward the corners
	var flicker: Double = 0.1 // frame to frame brightness variation

	init() {}

	init(from decoder: Decoder) throws {
		let c = try decoder.container(keyedBy: CodingKeys.self)
		func get<T: Decodable>(_ key: CodingKeys, _ current: inout T) {
			c.decode(key, into: &current)
		}
		get(.enabled, &enabled)
		get(.intensity, &intensity)
		get(.curvature, &curvature)
		get(.scanlines, &scanlines)
		get(.scanlineCount, &scanlineCount)
		get(.mask, &mask)
		get(.aberration, &aberration)
		get(.vignette, &vignette)
		get(.flicker, &flicker)
	}
}

// MARK: - Configuration

/// Every option of the original project that makes sense outside a web browser.
/// Defaults match `defaults` in js/config.js.
struct RainConfig: Codable, Equatable {
	var version: RainVersion = .classic

	// Glyphs
	var font: RainFont = .matrixcode
	var numColumns: Int = 80
	var glyphFlip = false
	var glyphRotation: Double = 0 // degrees
	var glyphHeightToWidth: Double = 1
	var glyphVerticalSpacing: Double = 1
	var glyphEdgeCrop: Double = 0
	var baseTexture: RainTexture = .none
	var glintTexture: RainTexture = .none

	// Motion
	var animationSpeed: Double = 1
	var fallSpeed: Double = 0.3
	var cycleSpeed: Double = 0.03
	var cycleFrameSkip: Int = 1
	var raindropLength: Double = 0.75
	var brightnessDecay: Double = 1
	var slant: Double = 0 // degrees
	var fps: Double = 60
	var skipIntro = true
	var loops = false

	// Space
	var volumetric = false
	var forwardSpeed: Double = 0.25
	var density: Double = 1
	var isometric = false
	var isPolar = false

	// Color
	var effect: RainEffect = .palette
	var palette: [PaletteStop] = [
		PaletteStop(.hsl(0.3, 0.9, 0.0), at: 0.0),
		PaletteStop(.hsl(0.3, 0.9, 0.2), at: 0.2),
		PaletteStop(.hsl(0.3, 0.9, 0.7), at: 0.7),
		PaletteStop(.hsl(0.3, 0.9, 0.8), at: 0.8),
	]
	var stripeColors: [StripeColor] = [
		StripeColor(RainColor(1, 0, 0)),
		StripeColor(RainColor(1, 1, 0)),
		StripeColor(RainColor(0, 1, 0)),
	]
	var backgroundImagePath: String? // used by the "image" effect
	var backgroundColor: RainColor = .black
	var isolateCursor = true
	var cursorColor: RainColor = .hsl(0.242, 1, 0.73)
	var cursorIntensity: Double = 2
	var isolateGlint = false
	var glintColor: RainColor = .white
	var glintIntensity: Double = 1
	var useCamera = false

	// Brightness
	var baseBrightness: Double = -0.5
	var baseContrast: Double = 1.1
	var glintBrightness: Double = -1.5
	var glintContrast: Double = 2.5
	var brightnessOverride: Double = 0
	var brightnessThreshold: Double = 0
	var ditherMagnitude: Double = 0.05

	// Bloom
	var bloomStrength: Double = 0.7
	var bloomSize: Double = 0.4
	var highPassThreshold: Double = 0.1

	// Extra effects
	var hasThunder = false
	var rippleType: RippleType = .none
	var rippleThickness: Double = 0.2
	var rippleScale: Double = 30
	var rippleSpeed: Double = 0.2

	// Rendering
	var resolution: Double = 0.75
	var useHalfFloat = false

	// Not from the original
	var crt = CRTSettings()
	/// Whether the number of columns is worked out from the size of the display, so that
	/// glyphs are the same size on every display, in place of `numColumns`.
	var matchGlyphSize = false
	/// The width of a glyph in millimetres, when `matchGlyphSize` is on.
	var glyphSize: Double = 6

	/// The options that aren't part of the original's versions. Choosing another version
	/// leaves them as they are.
	func keepingAdditions(from other: RainConfig) -> RainConfig {
		var c = self
		c.backgroundImagePath = other.backgroundImagePath
		c.crt = other.crt
		c.matchGlyphSize = other.matchGlyphSize
		c.glyphSize = other.glyphSize
		return c
	}

	static let columnRange = 1...500

	/// How many columns (and rows) of glyphs to draw on a display whose longer side is
	/// `displayLength` millimetres. The grid spans the longer side, so that is what sets
	/// the size of a glyph.
	func columns(displayLength: Double?) -> Int {
		guard matchGlyphSize, let displayLength, displayLength.isFinite, displayLength > 0, glyphSize > 0 else {
			return numColumns.clamped(to: Self.columnRange)
		}
		return Int((displayLength / glyphSize).rounded().clamped(to: 1...Double(Self.columnRange.upperBound)))
	}
}

extension RainConfig {
	// Tolerant decoding: any key missing from saved settings (for example after an update
	// that adds an option) falls back to its default instead of discarding everything.
	init(from decoder: Decoder) throws {
		let c = try decoder.container(keyedBy: CodingKeys.self)
		func get<T: Decodable>(_ key: CodingKeys, _ current: inout T) {
			c.decode(key, into: &current)
		}
		self.init()
		get(.version, &version)
		get(.font, &font)
		get(.numColumns, &numColumns)
		get(.matchGlyphSize, &matchGlyphSize)
		get(.glyphSize, &glyphSize)
		get(.glyphFlip, &glyphFlip)
		get(.glyphRotation, &glyphRotation)
		get(.glyphHeightToWidth, &glyphHeightToWidth)
		get(.glyphVerticalSpacing, &glyphVerticalSpacing)
		get(.glyphEdgeCrop, &glyphEdgeCrop)
		get(.baseTexture, &baseTexture)
		get(.glintTexture, &glintTexture)
		get(.animationSpeed, &animationSpeed)
		get(.fallSpeed, &fallSpeed)
		get(.cycleSpeed, &cycleSpeed)
		get(.cycleFrameSkip, &cycleFrameSkip)
		get(.raindropLength, &raindropLength)
		get(.brightnessDecay, &brightnessDecay)
		get(.slant, &slant)
		get(.fps, &fps)
		get(.skipIntro, &skipIntro)
		get(.loops, &loops)
		get(.volumetric, &volumetric)
		get(.forwardSpeed, &forwardSpeed)
		get(.density, &density)
		get(.isometric, &isometric)
		get(.isPolar, &isPolar)
		get(.effect, &effect)
		get(.palette, &palette)
		get(.stripeColors, &stripeColors)
		backgroundImagePath = try? c.decodeIfPresent(String.self, forKey: .backgroundImagePath)
		get(.backgroundColor, &backgroundColor)
		get(.isolateCursor, &isolateCursor)
		get(.cursorColor, &cursorColor)
		get(.cursorIntensity, &cursorIntensity)
		get(.isolateGlint, &isolateGlint)
		get(.glintColor, &glintColor)
		get(.glintIntensity, &glintIntensity)
		get(.useCamera, &useCamera)
		get(.baseBrightness, &baseBrightness)
		get(.baseContrast, &baseContrast)
		get(.glintBrightness, &glintBrightness)
		get(.glintContrast, &glintContrast)
		get(.brightnessOverride, &brightnessOverride)
		get(.brightnessThreshold, &brightnessThreshold)
		get(.ditherMagnitude, &ditherMagnitude)
		get(.bloomStrength, &bloomStrength)
		get(.bloomSize, &bloomSize)
		get(.highPassThreshold, &highPassThreshold)
		get(.hasThunder, &hasThunder)
		get(.rippleType, &rippleType)
		get(.rippleThickness, &rippleThickness)
		get(.rippleScale, &rippleScale)
		get(.rippleSpeed, &rippleSpeed)
		get(.resolution, &resolution)
		get(.useHalfFloat, &useHalfFloat)
		get(.crt, &crt)
		if palette.isEmpty {
			palette = RainConfig().palette
		}
	}
}

// MARK: - Safe values

extension RainColor {
	var sanitized: RainColor {
		RainColor(r.clamped(to: 0...1, fallback: 0), g.clamped(to: 0...1, fallback: 0), b.clamped(to: 0...1, fallback: 0))
	}
}

extension CRTSettings {
	func sanitized() -> CRTSettings {
		let defaults = CRTSettings()
		var c = self
		c.intensity = intensity.clamped(to: 0...1, fallback: defaults.intensity)
		c.curvature = curvature.clamped(to: 0...4, fallback: defaults.curvature)
		c.scanlines = scanlines.clamped(to: 0...1, fallback: defaults.scanlines)
		c.scanlineCount = scanlineCount.clamped(to: 1...4000, fallback: defaults.scanlineCount)
		c.mask = mask.clamped(to: 0...1, fallback: defaults.mask)
		c.aberration = aberration.clamped(to: 0...4, fallback: defaults.aberration)
		c.vignette = vignette.clamped(to: 0...2, fallback: defaults.vignette)
		c.flicker = flicker.clamped(to: 0...1, fallback: defaults.flicker)
		return c
	}
}

extension RainConfig {
	static let maxPaletteStops = 64
	static let maxStripes = 64

	/// A copy with every number brought into a range the renderer can handle. Settings come
	/// from text fields, saved data and the command line, so none of them can be trusted: a
	/// zero or an enormous value must never crash or hang the screen saver. The ranges are
	/// wider than the sliders in the settings, which only cover the values that look good.
	func sanitized() -> RainConfig {
		let d = RainConfig()
		var c = self

		c.numColumns = numColumns.clamped(to: Self.columnRange)
		c.glyphSize = glyphSize.clamped(to: 1...100, fallback: d.glyphSize)
		c.glyphRotation = glyphRotation.clamped(to: -3600...3600, fallback: d.glyphRotation)
		c.glyphHeightToWidth = glyphHeightToWidth.clamped(to: 0.1...10, fallback: d.glyphHeightToWidth)
		c.glyphVerticalSpacing = glyphVerticalSpacing.clamped(to: 0.1...10, fallback: d.glyphVerticalSpacing)
		c.glyphEdgeCrop = glyphEdgeCrop.clamped(to: 0...0.5, fallback: d.glyphEdgeCrop)

		c.animationSpeed = animationSpeed.clamped(to: -10...10, fallback: d.animationSpeed)
		c.fallSpeed = fallSpeed.clamped(to: -10...10, fallback: d.fallSpeed)
		c.cycleSpeed = cycleSpeed.clamped(to: 0...10, fallback: d.cycleSpeed)
		c.cycleFrameSkip = cycleFrameSkip.clamped(to: 1...1000)
		// A length of zero would divide by zero in the raindrop shader
		c.raindropLength = raindropLength.clamped(to: 0.01...100, fallback: d.raindropLength)
		c.brightnessDecay = brightnessDecay.clamped(to: 0...1, fallback: d.brightnessDecay)
		c.slant = slant.clamped(to: -360...360, fallback: d.slant)
		c.fps = fps.clamped(to: 1...240, fallback: d.fps)

		c.forwardSpeed = forwardSpeed.clamped(to: -10...10, fallback: d.forwardSpeed)
		c.density = density.clamped(to: 0.05...8, fallback: d.density)

		c.palette = palette.prefix(RainConfig.maxPaletteStops).map {
			PaletteStop($0.color.sanitized, at: $0.at.clamped(to: 0...1, fallback: 0))
		}
		if c.palette.isEmpty {
			c.palette = d.palette
		}
		c.stripeColors = stripeColors.prefix(RainConfig.maxStripes).map { StripeColor($0.color.sanitized) }
		if c.stripeColors.isEmpty {
			c.stripeColors = d.stripeColors
		}
		c.backgroundColor = backgroundColor.sanitized
		c.cursorColor = cursorColor.sanitized
		c.glintColor = glintColor.sanitized
		c.cursorIntensity = cursorIntensity.clamped(to: 0...100, fallback: d.cursorIntensity)
		c.glintIntensity = glintIntensity.clamped(to: 0...100, fallback: d.glintIntensity)

		c.baseBrightness = baseBrightness.clamped(to: -10...10, fallback: d.baseBrightness)
		c.baseContrast = baseContrast.clamped(to: -10...10, fallback: d.baseContrast)
		c.glintBrightness = glintBrightness.clamped(to: -10...10, fallback: d.glintBrightness)
		c.glintContrast = glintContrast.clamped(to: -10...10, fallback: d.glintContrast)
		c.brightnessOverride = brightnessOverride.clamped(to: 0...10, fallback: d.brightnessOverride)
		c.brightnessThreshold = brightnessThreshold.clamped(to: 0...10, fallback: d.brightnessThreshold)
		c.ditherMagnitude = ditherMagnitude.clamped(to: 0...1, fallback: d.ditherMagnitude)

		c.bloomStrength = bloomStrength.clamped(to: 0...10, fallback: d.bloomStrength)
		c.bloomSize = bloomSize.clamped(to: 0...1, fallback: d.bloomSize)
		c.highPassThreshold = highPassThreshold.clamped(to: 0...1, fallback: d.highPassThreshold)

		c.rippleThickness = rippleThickness.clamped(to: 0...10, fallback: d.rippleThickness)
		c.rippleScale = rippleScale.clamped(to: 0.01...1000, fallback: d.rippleScale)
		c.rippleSpeed = rippleSpeed.clamped(to: -10...10, fallback: d.rippleSpeed)

		c.resolution = resolution.clamped(to: 0.05...2, fallback: d.resolution)
		c.crt = crt.sanitized()
		return c
	}
}

// MARK: - Versions (presets)

extension RainConfig {
	private static func gradient(_ stops: [(h: Double, s: Double, l: Double, at: Double)]) -> [PaletteStop] {
		stops.map { PaletteStop(.hsl($0.h, $0.s, $0.l), at: $0.at) }
	}

	/// The fully resolved configuration for one of the original's named versions:
	/// the defaults, overlaid with that version's overrides.
	static func preset(_ version: RainVersion) -> RainConfig {
		var c = RainConfig()
		c.version = version

		switch version {
		case .classic:
			break

		case .threeD:
			c.volumetric = true
			c.fallSpeed = 0.5
			c.cycleSpeed = 0.03
			c.baseBrightness = -0.9
			c.baseContrast = 1.5
			c.raindropLength = 0.3

		case .megacity:
			c.font = .megacity
			c.animationSpeed = 0.5
			c.numColumns = 40

		case .neomatrixology:
			c.font = .neomatrixology
			c.animationSpeed = 0.8
			c.numColumns = 40
			c.palette = gradient([(0.15, 0.9, 0.0, 0.0), (0.15, 0.9, 0.2, 0.2), (0.15, 0.9, 0.7, 0.7), (0.15, 0.9, 0.8, 0.8)])
			c.cursorColor = .hsl(0.167, 1, 0.75)
			c.cursorIntensity = 2

		case .operator:
			c.cursorColor = .hsl(0.375, 1, 0.66)
			c.cursorIntensity = 3
			c.bloomSize = 0.6
			c.bloomStrength = 0.75
			c.highPassThreshold = 0.0
			c.cycleSpeed = 0.01
			c.cycleFrameSkip = 8
			c.brightnessOverride = 0.22
			c.brightnessThreshold = 0
			c.fallSpeed = 0.6
			c.glyphEdgeCrop = 0.15
			c.glyphHeightToWidth = 1.35
			c.rippleType = .box
			c.numColumns = 108
			c.palette = gradient([(0.4, 0.8, 0.0, 0.0), (0.4, 0.8, 0.5, 0.5), (0.4, 0.8, 1.0, 1.0)])
			c.raindropLength = 1.5

		case .nightmare:
			c.font = .gothic
			c.isolateCursor = false
			c.highPassThreshold = 0.7
			c.baseBrightness = -0.8
			c.brightnessDecay = 0.75
			c.fallSpeed = 1.2
			c.hasThunder = true
			c.numColumns = 60
			c.cycleSpeed = 0.35
			c.palette = gradient([(0.0, 1.0, 0.0, 0.0), (0.0, 1.0, 0.2, 0.2), (0.0, 1.0, 0.4, 0.4), (0.1, 1.0, 0.7, 0.7), (0.2, 1.0, 1.0, 1.0)])
			c.raindropLength = 0.5
			c.slant = 22.5

		case .paradise:
			c.font = .coptic
			c.isolateCursor = false
			c.bloomStrength = 1
			c.highPassThreshold = 0
			c.cycleSpeed = 0.005
			c.baseBrightness = -1.3
			c.baseContrast = 2
			c.brightnessDecay = 0.05
			c.fallSpeed = 0.02
			c.isPolar = true
			c.rippleType = .circle
			c.rippleSpeed = 0.1
			c.numColumns = 40
			c.palette = gradient([(0.0, 0.0, 0.0, 0.0), (0.0, 0.8, 0.3, 0.3), (0.1, 0.8, 0.5, 0.5), (0.1, 1.0, 0.6, 0.6), (0.1, 1.0, 0.9, 0.9)])
			c.raindropLength = 0.4

		case .resurrections:
			c.font = .resurrections
			c.glyphEdgeCrop = 0.1
			c.cursorColor = .hsl(0.292, 1, 0.8)
			c.cursorIntensity = 2
			c.baseBrightness = -0.7
			c.baseContrast = 1.17
			c.highPassThreshold = 0
			c.numColumns = 70
			c.cycleSpeed = 0.03
			c.bloomStrength = 0.7
			c.fallSpeed = 0.3
			c.palette = gradient([(0.375, 0.9, 0.0, 0.0), (0.375, 1.0, 0.6, 0.92), (0.375, 1.0, 1.0, 1.0)])

		case .trinity:
			c.font = .resurrections
			c.glintTexture = .metal
			c.baseTexture = .pixels
			c.glyphEdgeCrop = 0.1
			c.cursorColor = .hsl(0.292, 1, 0.8)
			c.cursorIntensity = 2
			c.isolateGlint = true
			c.glintColor = .hsl(0.131, 1, 0.6)
			c.glintIntensity = 3
			c.glintBrightness = -0.5
			c.glintContrast = 1.5
			c.baseBrightness = -0.4
			c.baseContrast = 1.5
			c.highPassThreshold = 0
			c.numColumns = 60
			c.cycleSpeed = 0.01
			c.bloomStrength = 0.7
			c.fallSpeed = 0.3
			c.palette = gradient([(0.37, 0.6, 0.0, 0.0), (0.37, 0.6, 0.5, 1.0)])
			c.volumetric = true
			c.forwardSpeed = 0.2
			c.raindropLength = 0.3
			c.density = 0.75

		case .morpheus:
			c.font = .resurrections
			c.glintTexture = .mesh
			c.baseTexture = .metal
			c.glyphEdgeCrop = 0.1
			c.cursorColor = .hsl(0.333, 1, 0.85)
			c.cursorIntensity = 2
			c.isolateGlint = true
			c.glintColor = .hsl(0.4, 1, 0.5)
			c.glintIntensity = 2
			c.glintBrightness = -1.5
			c.glintContrast = 3
			c.baseBrightness = -0.3
			c.baseContrast = 1.5
			c.highPassThreshold = 0
			c.numColumns = 60
			c.cycleSpeed = 0.015
			c.bloomStrength = 0.7
			c.fallSpeed = 0.3
			c.palette = gradient([(0.97, 0.6, 0.0, 0.0), (0.97, 0.6, 0.5, 1.0)])
			c.volumetric = true
			c.forwardSpeed = 0.1
			c.raindropLength = 0.4
			c.density = 0.75

		case .bugs:
			c.font = .resurrections
			c.glintTexture = .sand
			c.baseTexture = .metal
			c.glyphEdgeCrop = 0.1
			c.cursorColor = .hsl(0.619, 1, 0.65)
			c.cursorIntensity = 2
			c.isolateGlint = true
			c.glintColor = .hsl(0.625, 1, 0.6)
			c.glintIntensity = 3
			c.glintBrightness = -1
			c.glintContrast = 3
			c.baseBrightness = -0.3
			c.baseContrast = 1.5
			c.highPassThreshold = 0
			c.numColumns = 60
			c.cycleSpeed = 0.01
			c.bloomStrength = 0.7
			c.fallSpeed = 0.3
			c.palette = gradient([(0.12, 0.6, 0.0, 0.0), (0.14, 0.6, 0.5, 1.0)])
			c.volumetric = true
			c.forwardSpeed = 0.4
			c.raindropLength = 0.3
			c.density = 0.75

		case .palimpsest:
			c.font = .huberfishA
			c.isolateCursor = false
			c.bloomStrength = 0.2
			c.numColumns = 40
			c.raindropLength = 1.2
			c.cycleFrameSkip = 3
			c.fallSpeed = 0.5
			c.slant = -11.25
			c.palette = gradient([(0.15, 0.25, 0.9, 0.0), (0.6, 0.8, 0.1, 0.4)])

		case .twilight:
			c.font = .huberfishD
			c.cursorColor = .hsl(0.167, 1, 0.8)
			c.cursorIntensity = 1.5
			c.bloomStrength = 0.1
			c.numColumns = 50
			c.raindropLength = 0.9
			c.fallSpeed = 0.1
			c.highPassThreshold = 0.0
			c.palette = gradient([(0.6, 1.0, 0.05, 0.0), (0.6, 0.8, 0.1, 0.1), (0.88, 0.8, 0.5, 0.5), (0.15, 1.0, 0.6, 0.8)])
		}

		return c
	}

	/// In the original, choosing an effect through the URL also resets the cursor and glint
	/// to white (unless they are given explicitly), which suits the non-palette effects.
	mutating func applyEffectDefaults() {
		cursorColor = .white
		cursorIntensity = 2
		glintColor = .white
	}

	static let prideStripes: [RainColor] = [
		RainColor(0.89, 0.01, 0.01), RainColor(1.0, 0.55, 0.0), RainColor(1.0, 0.93, 0.0),
		RainColor(0.0, 0.5, 0.15), RainColor(0.0, 0.3, 1.0), RainColor(0.46, 0.03, 0.53),
	].flatMap { [$0, $0] }

	static let transPrideStripes: [RainColor] = [
		RainColor(0.36, 0.81, 0.98), RainColor(0.96, 0.66, 0.72), RainColor(1.0, 1.0, 1.0),
		RainColor(0.96, 0.66, 0.72), RainColor(0.36, 0.81, 0.98),
	].flatMap { [$0, $0, $0] }
}
