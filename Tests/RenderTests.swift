import CoreGraphics
import ImageIO
import Foundation
import Metal
import Testing

/// Tests that render real frames on the GPU.
///
/// None of them compare against stored pictures: the shaders' pseudo-random functions do not
/// give the same results on every GPU, so a stored picture would only match the machine that
/// made it. Instead they compare one render against another made in the same run.
@MainActor
@Suite(.serialized, .enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a Metal device"))
struct RenderTests {
	private static let width = 320
	private static let height = 200

	private func pixels(_ image: CGImage?) throws -> [UInt8] {
		let image = try #require(image)
		let data = try #require(image.dataProvider?.data as Data?)
		return [UInt8](data)
	}

	private func render(_ config: RainConfig, frames: Int = 120, width: Int = RenderTests.width, height: Int = RenderTests.height) throws -> [UInt8] {
		let renderer = try RainRenderer(config: config)
		let result = try pixels(renderer.snapshot(width: width, height: height, frames: frames))
		#expect(renderer.resourceFailures.isEmpty)
		return result
	}

	/// The share of pixels that are clearly lit.
	private func litFraction(_ pixels: [UInt8]) -> Double {
		var lit = 0
		for index in stride(from: 0, to: pixels.count, by: 4) where max(pixels[index], pixels[index + 1], pixels[index + 2]) > 64 {
			lit += 1
		}
		return Double(lit) / Double(pixels.count / 4)
	}

	private func config(_ version: RainVersion = .classic, _ change: (inout RainConfig) -> Void) -> RainConfig {
		var config = RainConfig.preset(version)
		change(&config)
		return config
	}

	// MARK: Everything draws something

	// A shader that fails to build makes its pass disappear rather than raising an error,
	// which is how a missing attribute once showed up as a black screen. So as well as
	// looking for rain, these check that nothing failed to build or load.

	@Test(arguments: RainVersion.allCases)
	func versionRenders(_ version: RainVersion) throws {
		let result = try render(.preset(version), frames: 180)
		#expect(litFraction(result) > 0.002, "\(version.rawValue) is almost entirely dark")
	}

	@Test(arguments: RainEffect.allCases)
	func effectRenders(_ effect: RainEffect) throws {
		let result = try render(config { $0.effect = effect }, frames: 180)
		#expect(litFraction(result) > 0.002, "the \(effect.rawValue) effect is almost entirely dark")
	}

	@Test func otherRenderingPathsRender() throws {
		let variations: [(String, RainConfig)] = [
			("half float", config { $0.useHalfFloat = true }),
			("no bloom size", config { $0.bloomSize = 0 }),
			("no bloom strength", config { $0.bloomStrength = 0 }),
			("CRT", config { $0.crt.enabled = true }),
			("intro", config { $0.skipIntro = false }),
			("isometric", config(.threeD) { $0.isometric = true }),
			("textures", config(.trinity) { $0.useHalfFloat = true }),
			("low frame rate", config { $0.fps = 10 }),
		]
		for (name, config) in variations {
			let result = try render(config, frames: name == "intro" ? 400 : 180)
			#expect(litFraction(result) > 0.002, "\(name) is almost entirely dark")
		}
	}

	@Test func rendersAreRepeatable() throws {
		#expect(try render(.preset(.classic)) == render(.preset(.classic)))
	}

	// MARK: Changing settings

	/// After changing settings, a renderer must show exactly what a new renderer given those
	/// settings would. Any difference means something built from the old settings (a texture,
	/// a render target, the simulation grid) was not rebuilt.
	@Test func changingSettingsMatchesStartingFresh() throws {
		let classic = RainConfig.preset(.classic)
		let changes: [(String, RainConfig, RainConfig)] = [
			("palette", classic, .preset(.nightmare)),
			("to image", classic, config { $0.effect = .image }),
			("from image", config { $0.effect = .image }, classic),
			("stripes", config { $0.effect = .pride }, config { $0.effect = .customStripes }),
			("columns", classic, config { $0.numColumns = 100 }),
			("fewer columns", config { $0.numColumns = 100 }, config { $0.numColumns = 30 }),
			("bloom off", classic, config { $0.bloomSize = 0 }),
			("bloom on", config { $0.bloomSize = 0 }, classic),
			("bloom size", classic, config { $0.bloomSize = 0.8 }),
			("half float", classic, config { $0.useHalfFloat = true }),
			("volumetric", classic, .preset(.threeD)),
			("flat", .preset(.trinity), classic),
			("density", .preset(.threeD), config(.threeD) { $0.density = 2 }),
			("font", classic, config { $0.font = .gothic }),
			("textures", .preset(.trinity), .preset(.bugs)),
			("CRT", classic, config { $0.crt.enabled = true }),
			("intro", classic, config { $0.skipIntro = false }),
		]
		for (name, before, after) in changes {
			let renderer = try RainRenderer(config: before)
			_ = renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 30)
			renderer.config = after
			let changed = try pixels(renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 90))
			#expect(renderer.resourceFailures.isEmpty)
			let fresh = try render(after, frames: 90)
			#expect(changed == fresh, "changing \(name) left something stale")
		}
	}

	@Test func changingSizeMatchesStartingFresh() throws {
		let renderer = try RainRenderer(config: .preset(.classic))
		_ = renderer.snapshot(width: 128, height: 96, frames: 30)
		let resized = try pixels(renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 90))
		#expect(try resized == render(.preset(.classic), frames: 90))
	}

	/// A screen saver that has stopped gives its large textures back. It must draw the same
	/// picture when it starts again.
	@Test func releasingRenderTargetsChangesNothing() throws {
		for config in [RainConfig.preset(.classic), .preset(.trinity), config(.classic) { $0.bloomSize = 0 }] {
			let renderer = try RainRenderer(config: config)
			_ = renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 30)
			renderer.releaseRenderTargets()
			let resumed = try pixels(renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 90))
			#expect(try resumed == render(config, frames: 90))
		}
	}

	/// The debug view and a rain with no glow need fewer textures. Moving between those and
	/// the usual picture must build what is missing.
	@Test func texturesMadeOnDemandAppearWhenNeeded() throws {
		let steps: [RainConfig] = [
			config { $0.effect = .none },
			.preset(.classic),
			config { $0.bloomStrength = 0 },
			config { $0.bloomSize = 0.9 },
			config { $0.effect = .none; $0.useHalfFloat = true },
			.preset(.trinity),
			// The CRT effect needs the picture in a texture first; without it the picture
			// is drawn straight to its destination
			config { $0.crt.enabled = true; $0.crt.intensity = 1 },
			.preset(.classic),
			config { $0.crt.enabled = true; $0.crt.intensity = 0.5; $0.effect = .pride },
		]
		let renderer = try RainRenderer(config: steps[0])
		for step in steps {
			renderer.config = step
			let changed = try pixels(renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 60))
			#expect(try changed == render(step, frames: 60))
		}
	}

	/// A picture chosen for the image effect is shown, rather than the built-in color wash.
	@Test func chosenImageIsUsed() throws {
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigitalRainTests-\(UUID().uuidString).png")
		defer { try? FileManager.default.removeItem(at: url) }
		let context = try #require(CGContext(
			data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
			space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
		))
		context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
		context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
		let image = try #require(context.makeImage())
		let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
		CGImageDestinationAddImage(destination, image, nil)
		#expect(CGImageDestinationFinalize(destination))

		let wash = try render(config { $0.effect = .image })
		let red = try render(config { $0.effect = .image; $0.backgroundImagePath = url.path })
		#expect(red != wash)
		// A red picture leaves no green or blue to speak of
		var strongest: (red: UInt8, other: UInt8) = (0, 0)
		for index in stride(from: 0, to: red.count, by: 4) {
			strongest.red = max(strongest.red, red[index + 2])
			strongest.other = max(strongest.other, red[index], red[index + 1])
		}
		#expect(strongest.red > 128)
		#expect(strongest.other < 64)
	}

	// MARK: Values that used to crash, hang or go black

	@Test func extremeSettingsStillRender() throws {
		let extremes: [(String, (inout RainConfig) -> Void)] = [
			("no columns", { $0.numColumns = 0 }),
			("one column", { $0.numColumns = 1 }),
			("too many columns", { $0.numColumns = 100_000 }),
			("huge columns", { $0.numColumns = .max }),
			("no density", { $0.volumetric = true; $0.density = 0 }),
			("huge density", { $0.volumetric = true; $0.numColumns = 40; $0.density = 1e300 }),
			("no frame rate", { $0.fps = 0 }),
			("negative frame rate", { $0.fps = -30 }),
			("huge frame rate", { $0.fps = 1e12 }),
			("no resolution", { $0.resolution = 0 }),
			("huge resolution", { $0.resolution = 1e300 }),
			("no raindrop length", { $0.raindropLength = 0 }),
			("no cycle skip", { $0.cycleFrameSkip = 0 }),
			("full bloom", { $0.bloomSize = 1 }),
			("too much bloom", { $0.bloomSize = 50 }),
			("no stripes", { $0.effect = .customStripes; $0.stripeColors = [] }),
			("no palette", { $0.palette = [] }),
			("missing image", { $0.effect = .image; $0.backgroundImagePath = "/nonexistent/picture.png" }),
			("no scanlines", { $0.crt.enabled = true; $0.crt.scanlineCount = 0 }),
			("not numbers", { $0.fallSpeed = .nan; $0.slant = .infinity; $0.glyphHeightToWidth = .nan }),
		]
		for (name, change) in extremes {
			let renderer = try RainRenderer(config: config(.classic, change))
			#expect(renderer.snapshot(width: 64, height: 40, frames: 5) != nil, "\(name) did not render")
			#expect(renderer.resourceFailures.isEmpty)
		}
	}

	/// A raindrop length of zero used to fill the simulation with values that are not
	/// numbers, and the rain stayed black even after the setting was corrected.
	@Test func recoversFromAZeroRaindropLength() throws {
		let renderer = try RainRenderer(config: config { $0.raindropLength = 0 })
		_ = renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 30)
		renderer.config = .preset(.classic)
		let result = try pixels(renderer.snapshot(width: RenderTests.width, height: RenderTests.height, frames: 180))
		#expect(litFraction(result) > 0.002)
	}

	@Test func tinySizesRender() throws {
		for (width, height) in [(1, 1), (2, 1), (1, 300), (7, 3)] {
			let renderer = try RainRenderer(config: config(.threeD) { $0.resolution = 0.05 })
			#expect(renderer.snapshot(width: width, height: height, frames: 5) != nil)
		}
	}

	// MARK: CRT

	@Test func crtAtZeroIntensityChangesNothing() throws {
		let off = try render(.preset(.classic))
		#expect(try render(config { $0.crt.enabled = true; $0.crt.intensity = 0 }) == off)
		let on = try render(config { $0.crt.enabled = true })
		#expect(on != off)
		#expect(litFraction(on) > 0.002)
	}
}
