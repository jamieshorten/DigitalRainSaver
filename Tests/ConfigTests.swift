import Foundation
import Testing

/// Saving, loading and tidying up of `RainConfig`.
@Suite struct ConfigTests {
	// MARK: Helpers

	private func json(_ config: RainConfig) throws -> [String: Any] {
		try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any])
	}

	private func decode(_ object: [String: Any]) throws -> RainConfig {
		try JSONDecoder().decode(RainConfig.self, from: JSONSerialization.data(withJSONObject: object))
	}

	private func decode(_ text: String) throws -> RainConfig {
		try JSONDecoder().decode(RainConfig.self, from: Data(text.utf8))
	}

	/// Whether two JSON values are the same, allowing for rounding in numbers.
	private func matches(_ a: Any, _ b: Any) -> Bool {
		switch (a, b) {
		case let (a as [String: Any], b as [String: Any]):
			return a.keys.sorted() == b.keys.sorted() && a.allSatisfy { key, value in b[key].map { matches(value, $0) } ?? false }
		case let (a as [Any], b as [Any]):
			return a.count == b.count && zip(a, b).allSatisfy { matches($0, $1) }
		case let (a as String, b as String):
			return a == b
		case let (a as NSNumber, b as NSNumber):
			return abs(a.doubleValue - b.doubleValue) < 1e-9
		default:
			return false
		}
	}

	/// A different, still valid, value of the same kind.
	private func changed(_ value: Any, key: String) throws -> Any {
		let otherChoices = [
			"version": "trinity", "font": "gothic", "baseTexture": "sand",
			"glintTexture": "metal", "effect": "pride", "rippleType": "box",
			"backgroundImagePath": "/tmp/another picture.png",
		]
		switch value {
		case let dictionary as [String: Any]:
			return try dictionary.reduce(into: [String: Any]()) { result, pair in
				result[pair.key] = try changed(pair.value, key: pair.key)
			}
		case let array as [Any]:
			return try array.map { try changed($0, key: key) } + array.prefix(1).map { try changed($0, key: key) }
		case is String:
			// A new option that is saved as text needs an entry in `otherChoices`
			return try #require(otherChoices[key], "no alternative value known for \"\(key)\"")
		case let number as NSNumber:
			if CFGetTypeID(number) == CFBooleanGetTypeID() {
				return !number.boolValue
			}
			return CFNumberIsFloatType(number) ? number.doubleValue + 0.3125 : number.intValue + 1
		default:
			Issue.record("unexpected kind of value for \"\(key)\"")
			return value
		}
	}

	// MARK: Equality

	@Test func presetsCompareEqual() {
		for version in RainVersion.allCases {
			#expect(RainConfig.preset(version) == RainConfig.preset(version))
		}
		#expect(RainConfig.preset(.classic) != RainConfig.preset(.trinity))
	}

	@Test func paletteStopIdentityIsNotPartOfItsValue() throws {
		let a = PaletteStop(.white, at: 0.5)
		let b = PaletteStop(.white, at: 0.5)
		#expect(a.id != b.id)
		#expect(a == b)
		#expect(a.hashValue == b.hashValue)
		let saved = try #require(String(data: JSONEncoder().encode(a), encoding: .utf8))
		#expect(!saved.contains("id"))
		#expect(StripeColor(.white) == StripeColor(.white))
	}

	// MARK: Saving and loading

	@Test(arguments: RainVersion.allCases)
	func roundTrip(version: RainVersion) throws {
		var config = RainConfig.preset(version)
		config.crt.enabled = true
		config.crt.curvature = 1.25
		config.backgroundImagePath = "/tmp/picture.png"
		let loaded = try JSONDecoder().decode(RainConfig.self, from: JSONEncoder().encode(config))
		#expect(loaded == config)
	}

	/// Every saved option must also be read back. An option added to `RainConfig` without a
	/// line in its decoder is saved but silently reset on the next load; this catches that.
	@Test func everySavedOptionIsLoaded() throws {
		var original = try json(RainConfig())
		original["backgroundImagePath"] = "/tmp/picture.png"
		let alteredValue = try changed(original, key: "")
		let altered = try #require(alteredValue as? [String: Any])
		for (key, value) in altered {
			#expect(!matches(value, original[key] as Any), "\"\(key)\" was not changed by the test")
		}
		let reloaded = try json(decode(altered))
		for (key, value) in altered {
			#expect(reloaded[key].map { matches($0, value) } ?? false, "\"\(key)\" was saved but not loaded")
		}
	}

	@Test func emptyDataGivesDefaults() throws {
		#expect(try decode("{}") == RainConfig())
	}

	@Test func oneBadValueDoesNotDiscardTheRest() throws {
		let config = try decode(#"{"effect":"no such effect","numColumns":"many","font":"gothic","fallSpeed":0.9}"#)
		#expect(config.effect == RainConfig().effect)
		#expect(config.numColumns == RainConfig().numColumns)
		#expect(config.font == .gothic)
		#expect(config.fallSpeed == 0.9)
	}

	@Test func partialCRTSettingsKeepTheOtherDefaults() throws {
		let config = try decode(#"{"crt":{"enabled":true,"mask":0.9}}"#)
		var expected = CRTSettings()
		expected.enabled = true
		expected.mask = 0.9
		#expect(config.crt == expected)
		#expect(try decode(#"{"numColumns":50}"#).crt == CRTSettings())
	}

	@Test func emptyPaletteFallsBackToTheDefault() throws {
		#expect(try decode(#"{"palette":[]}"#).palette == RainConfig().palette)
	}

	@Test func paletteWithoutIdentifiersIsAccepted() throws {
		let config = try decode(#"{"palette":[{"color":{"r":1,"g":0,"b":0},"at":0},{"color":{"r":1,"g":1,"b":0},"at":1}]}"#)
		#expect(config.palette == [PaletteStop(RainColor(1, 0, 0), at: 0), PaletteStop(RainColor(1, 1, 0), at: 1)])
	}

	/// Settings as the first release saved them, identifiers and all. They must keep loading.
	@Test func settingsSavedByTheFirstReleaseStillLoad() throws {
		let saved = #"""
		{"version":"operator","font":"matrixcode","numColumns":108,"glyphFlip":false,"glyphRotation":0,
		 "glyphHeightToWidth":1.35,"glyphVerticalSpacing":1,"glyphEdgeCrop":0.15,"baseTexture":"none",
		 "glintTexture":"none","animationSpeed":1,"fallSpeed":0.6,"cycleSpeed":0.01,"cycleFrameSkip":8,
		 "raindropLength":1.5,"brightnessDecay":1,"slant":0,"fps":60,"skipIntro":true,"loops":false,
		 "volumetric":false,"forwardSpeed":0.25,"density":1,"isometric":false,"isPolar":false,
		 "effect":"customStripes",
		 "palette":[{"id":"6654AC88-0000-4000-8000-000000000001","color":{"r":0,"g":0,"b":0},"at":0},
		            {"id":"6654AC88-0000-4000-8000-000000000002","color":{"r":0.1,"g":0.9,"b":0.58},"at":0.5},
		            {"id":"6654AC88-0000-4000-8000-000000000003","color":{"r":1,"g":1,"b":1},"at":1}],
		 "stripeColors":[{"id":"6654AC88-0000-4000-8000-000000000004","color":{"r":1,"g":0,"b":0}},
		                 {"id":"6654AC88-0000-4000-8000-000000000005","color":{"r":0,"g":0,"b":1}}],
		 "backgroundImagePath":"/Users/someone/Library/Application Support/DigitalRain/background-1.png",
		 "backgroundColor":{"r":0,"g":0,"b":0},"isolateCursor":true,"cursorColor":{"r":1,"g":1,"b":1},
		 "cursorIntensity":3,"isolateGlint":false,"glintColor":{"r":1,"g":1,"b":1},"glintIntensity":1,
		 "useCamera":false,"baseBrightness":-0.5,"baseContrast":1.1,"glintBrightness":-1.5,"glintContrast":2.5,
		 "brightnessOverride":0.22,"brightnessThreshold":0,"ditherMagnitude":0.05,"bloomStrength":0.75,
		 "bloomSize":0.6,"highPassThreshold":0,"hasThunder":false,"rippleType":"box","rippleThickness":0.2,
		 "rippleScale":30,"rippleSpeed":0.2,"resolution":0.75,"useHalfFloat":false,
		 "crt":{"enabled":true,"intensity":0.8,"curvature":0.5,"scanlines":0.5,"scanlineCount":300,
		        "mask":0.3,"aberration":0.3,"vignette":0.4,"flicker":0.1}}
		"""#
		let config = try decode(saved)
		#expect(config.version == .operator_)
		#expect(config.numColumns == 108)
		#expect(config.cycleFrameSkip == 8)
		#expect(config.effect == .customStripes)
		#expect(config.palette.map(\.at) == [0, 0.5, 1])
		#expect(config.palette[1].color == RainColor(0.1, 0.9, 0.58))
		#expect(config.stripeColors.map(\.color) == [RainColor(1, 0, 0), RainColor(0, 0, 1)])
		#expect(config.backgroundImagePath?.hasSuffix("background-1.png") == true)
		#expect(config.rippleType == .box)
		#expect(config.bloomSize == 0.6)
		#expect(config.crt.enabled)
		#expect(config.crt.intensity == 0.8)
	}

	// MARK: Safe values

	@Test func presetsAreAlreadySafe() {
		for version in RainVersion.allCases {
			let preset = RainConfig.preset(version)
			#expect(preset.sanitized() == preset, "\(version.rawValue) is changed by sanitizing")
		}
	}

	@Test func dangerousValuesAreBroughtIntoRange() {
		var config = RainConfig()
		config.numColumns = 0
		config.cycleFrameSkip = -4
		config.raindropLength = 0
		config.fps = 0
		config.resolution = 1e300
		config.density = -.infinity
		config.bloomSize = .nan
		config.glyphRotation = .infinity
		config.cursorColor = RainColor(.nan, 4, -1)
		config.palette = [PaletteStop(RainColor(2, 0.5, -3), at: 7)]
		config.stripeColors = []
		config.crt.scanlineCount = 0
		config.crt.intensity = 12

		let safe = config.sanitized()
		#expect(safe.numColumns == 1)
		#expect(safe.cycleFrameSkip == 1)
		#expect(safe.raindropLength > 0)
		#expect(safe.fps >= 1)
		#expect(safe.resolution <= 2)
		#expect(safe.density > 0)
		#expect(safe.bloomSize == RainConfig().bloomSize)
		#expect(safe.glyphRotation.isFinite)
		#expect(safe.cursorColor == RainColor(0, 1, 0))
		#expect(safe.palette == [PaletteStop(RainColor(1, 0.5, 0), at: 1)])
		#expect(safe.stripeColors == RainConfig().stripeColors)
		#expect(safe.crt.scanlineCount >= 1)
		#expect(safe.crt.intensity == 1)

		config.numColumns = .max
		config.cycleFrameSkip = .max
		config.palette = Array(repeating: PaletteStop(.white, at: 0.5), count: 500)
		#expect(config.sanitized().numColumns <= 500)
		#expect(config.sanitized().palette.count == RainConfig.maxPaletteStops)
	}

	// MARK: The original's values

	@Test func hslMatchesKnownColors() {
		func expectClose(_ a: RainColor, _ b: RainColor) {
			#expect(abs(a.r - b.r) < 1e-9 && abs(a.g - b.g) < 1e-9 && abs(a.b - b.b) < 1e-9, "\(a) is not \(b)")
		}
		expectClose(.hsl(0, 1, 0.5), RainColor(1, 0, 0))
		expectClose(.hsl(1.0 / 3, 1, 0.5), RainColor(0, 1, 0))
		expectClose(.hsl(2.0 / 3, 1, 0.5), RainColor(0, 0, 1))
		expectClose(.hsl(0.4, 0, 0.5), RainColor(0.5, 0.5, 0.5))
		expectClose(.hsl(0.7, 1, 0), .black)
		expectClose(.hsl(0.7, 1, 1), .white)
		expectClose(.hsl(1, 1, 0.5), .hsl(0, 1, 0.5))
	}

	@Test func fontsFitTheirTextures() {
		for font in RainFont.allCases {
			let grid = font.glyphTextureGridSize
			#expect(font.glyphSequenceLength <= grid.columns * grid.rows, "\(font.rawValue) has more glyphs than its texture holds")
			#expect(font.glyphSequenceLength > 0)
		}
	}

	@Test func everyTextureIsInTheBundle() {
		let bundle = Bundle(for: RainRenderer.self)
		let names = RainFont.allCases.flatMap { [$0.glyphMSDF, $0.glintMSDF] } + RainTexture.allCases.map(\.resourceName)
		for name in names.compactMap({ $0 }) {
			#expect(bundle.url(forResource: name, withExtension: "png") != nil, "\(name).png is missing")
		}
	}

	@Test func presetPalettesAreUsable() {
		for version in RainVersion.allCases {
			let palette = RainConfig.preset(version).palette
			#expect(!palette.isEmpty)
			#expect(palette.allSatisfy { (0...1).contains($0.at) })
		}
	}
}
