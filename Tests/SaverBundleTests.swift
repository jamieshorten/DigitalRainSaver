import AppKit
import MetalKit
import ScreenSaver
import Testing

/// Loads the built screen saver the way macOS does, and checks that it starts.
///
/// This cannot reproduce the real host (`legacyScreenSaver`), so what happens when the screen
/// saver takes over a display is still only checked by installing it.
@MainActor
@Suite(.serialized, .enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a Metal device"))
struct SaverBundleTests {
	/// The saver is built next to the test bundle.
	private func loadSaver() throws -> ScreenSaverView.Type {
		let products = Bundle(for: RainRenderer.self).bundleURL.deletingLastPathComponent()
		let url = products.appendingPathComponent("Digital Rain.saver")
		let bundle = try #require(Bundle(url: url), "no screen saver at \(url.path)")
		#expect(bundle.load())
		return try #require(bundle.principalClass as? ScreenSaverView.Type, "the principal class is not a screen saver view")
	}

	private func makeView() throws -> ScreenSaverView {
		let saver = try loadSaver()
		return try #require(saver.init(frame: NSRect(x: 0, y: 0, width: 320, height: 200), isPreview: true))
	}

	private func metalView(in view: NSView) throws -> MTKView {
		try #require(view.subviews.compactMap { $0 as? MTKView }.first, "the screen saver has no Metal view")
	}

	@Test func bundleDeclaresItsParts() throws {
		let products = Bundle(for: RainRenderer.self).bundleURL.deletingLastPathComponent()
		let bundle = try #require(Bundle(url: products.appendingPathComponent("Digital Rain.saver")))
		#expect(bundle.object(forInfoDictionaryKey: "NSPrincipalClass") as? String == "DigitalRainSaverView")
		#expect(bundle.url(forResource: "default", withExtension: "metallib") != nil, "the compiled shaders are missing")
		#expect(bundle.url(forResource: "thumbnail", withExtension: "png") != nil)
		#expect(bundle.url(forResource: "thumbnail@2x", withExtension: "png") != nil)
		#expect(bundle.url(forResource: "matrixcode_msdf", withExtension: "png") != nil)
	}

	@Test func viewHasAWorkingRenderer() throws {
		let view = try makeView()
		// A renderer that failed to start (no shaders, say) leaves the view without a delegate
		#expect(try metalView(in: view).delegate != nil)
	}

	/// macOS can show the view several seconds before it calls `startAnimation()`, and
	/// sometimes never calls it. Waiting for that call used to leave the screen black.
	@Test func rendersAsSoonAsItIsInAWindow() throws {
		let view = try makeView()
		let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
		window.isReleasedWhenClosed = false
		window.contentView?.addSubview(view)
		let metal = try metalView(in: view)
		#expect(!metal.isPaused, "it should not wait for startAnimation()")

		view.startAnimation()
		#expect(!metal.isPaused)
		view.stopAnimation()
		view.startAnimation()
		#expect(!metal.isPaused)

		view.removeFromSuperview()
		#expect(metal.isPaused, "it should stop when taken out of its window")
	}

	@Test func offersAnOptionsSheet() throws {
		let view = try makeView()
		#expect(view.hasConfigureSheet)
		let sheet = try #require(view.configureSheet)
		#expect(sheet.contentView != nil)
		sheet.contentView = nil
	}
}
