import CoreGraphics
import Metal
import Testing

/// Keeping glyphs the same size from one display to another.
@Suite struct GlyphSizeTests {
	private func matched(_ size: Double) -> RainConfig {
		var config = RainConfig.preset(.classic)
		config.matchGlyphSize = true
		config.glyphSize = size
		return config
	}

	@Test func columnCountIsUsedUnlessMatching() {
		let config = RainConfig.preset(.classic)
		#expect(config.columns(displayLength: 600) == config.numColumns)
		#expect(config.columns(displayLength: nil) == config.numColumns)
	}

	/// A 27-inch monitor is about 597 mm wide and a 14-inch laptop about 302 mm.
	@Test(arguments: [(597.0, 6.0, 100), (302.0, 6.0, 50), (302.0, 4.0, 76), (1210.0, 5.0, 242)])
	func columnsFollowTheDisplay(length: Double, size: Double, expected: Int) {
		#expect(matched(size).columns(displayLength: length) == expected)
	}

	/// The point of the option: a glyph comes out the same width, to within the rounding to
	/// a whole number of columns, whatever the display.
	@Test(arguments: [250.0, 302.0, 345.0, 527.0, 597.0, 698.0, 800.0, 1430.0])
	func glyphsAreTheSameWidthOnEveryDisplay(length: Double) {
		let config = matched(6)
		let width = length / Double(config.columns(displayLength: length))
		#expect(abs(width - 6) < 0.1)
	}

	@Test func aDisplayOfUnknownSizeFallsBackToTheColumnCount() {
		let config = matched(6)
		for length in [nil, 0, -5, Double.nan, Double.infinity] as [Double?] {
			#expect(config.columns(displayLength: length) == config.numColumns)
		}
	}

	@Test func extremeSizesStayInRange() {
		#expect(matched(0.001).sanitized().columns(displayLength: 600) <= RainConfig.columnRange.upperBound)
		#expect(matched(1e300).sanitized().columns(displayLength: 600) >= 1)
		#expect(matched(.nan).sanitized().glyphSize == RainConfig().glyphSize)
		#expect(matched(6).columns(displayLength: 1e9) == RainConfig.columnRange.upperBound)
	}

	@Test func aDisplayThatReportsItsSizeIsBelieved() {
		let length = DisplayMetrics.longSide(reportedMillimetres: CGSize(width: 302, height: 196), points: CGSize(width: 1512, height: 982))
		#expect(length == 302)
		// Turned on its side, the longer side is still the longer side
		#expect(DisplayMetrics.longSide(reportedMillimetres: CGSize(width: 336, height: 597), points: CGSize(width: 1440, height: 2560)) == 597)
	}

	@Test func aDisplayThatDoesNotIsEstimatedFromItsPoints() {
		let length = DisplayMetrics.longSide(reportedMillimetres: .zero, points: CGSize(width: 1920, height: 1080))
		#expect(abs(length - 1920 / 4.3) < 0.001)
	}

	@Test func choosingAnotherStyleKeepsTheGlyphSize() {
		var config = RainConfig.preset(.classic)
		config.matchGlyphSize = true
		config.glyphSize = 9
		let next = RainConfig.preset(.trinity).keepingAdditions(from: config)
		#expect(next.version == .trinity)
		#expect(next.matchGlyphSize)
		#expect(next.glyphSize == 9)
	}
}

/// The same, as drawn.
@MainActor
@Suite(.serialized, .enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a Metal device"))
struct GlyphSizeRenderTests {
	private func picture(_ config: RainConfig, displayLength: Double?) throws -> [UInt8] {
		let renderer = try RainRenderer(config: config)
		renderer.displayLength = displayLength
		let image = try #require(renderer.snapshot(width: 320, height: 200, frames: 90))
		let data = try #require(image.dataProvider?.data as Data?)
		return [UInt8](data)
	}

	@Test func matchingDrawsTheColumnsTheDisplayCallsFor() throws {
		var matched = RainConfig.preset(.classic)
		matched.matchGlyphSize = true
		matched.glyphSize = 6
		// 6 mm glyphs on a 300 mm display are 50 columns
		var fifty = RainConfig.preset(.classic)
		fifty.numColumns = 50
		#expect(try picture(matched, displayLength: 300) == picture(fifty, displayLength: nil))
		#expect(try picture(matched, displayLength: 300) != picture(matched, displayLength: 600))
	}

	@Test func movingToAnotherDisplayTakesEffect() throws {
		var matched = RainConfig.preset(.classic)
		matched.matchGlyphSize = true
		let renderer = try RainRenderer(config: matched)
		renderer.displayLength = 300
		_ = renderer.snapshot(width: 320, height: 200, frames: 30)
		renderer.displayLength = 600
		let moved = try #require(renderer.snapshot(width: 320, height: 200, frames: 90))
		let data = try #require(moved.dataProvider?.data as Data?)
		#expect(try [UInt8](data) == picture(matched, displayLength: 600))
	}
}
