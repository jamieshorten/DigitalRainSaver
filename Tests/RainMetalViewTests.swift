import AppKit
import Metal
import Testing

/// When the rain view draws and when it rests.
@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a Metal device"))
struct RainMetalViewTests {
	private func makeWindow() -> NSWindow {
		let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200), styleMask: [.borderless], backing: .buffered, defer: true)
		window.isReleasedWhenClosed = false
		return window
	}

	@Test func drawsOnlyWhileInAWindow() {
		let view = RainMetalView(frame: NSRect(x: 0, y: 0, width: 320, height: 200), config: .preset(.classic))
		#expect(view.isPaused, "nothing to draw to yet")

		let window = makeWindow()
		window.contentView?.addSubview(view)
		#expect(!view.isPaused)

		view.removeFromSuperview()
		#expect(view.isPaused)
	}

	@Test func ownerCanSwitchDrawingOff() {
		let view = RainMetalView(frame: NSRect(x: 0, y: 0, width: 320, height: 200), config: .preset(.classic))
		let window = makeWindow()
		window.contentView?.addSubview(view)

		view.isRenderingEnabled = false
		#expect(view.isPaused)
		view.releaseRenderTargets()
		view.isRenderingEnabled = true
		#expect(!view.isPaused)
	}

	/// Moving to another window must not carry over a "can't be seen" report from the old one.
	@Test func movingToAnotherWindowKeepsDrawing() {
		let view = RainMetalView(frame: NSRect(x: 0, y: 0, width: 320, height: 200), config: .preset(.classic))
		let first = makeWindow()
		first.contentView?.addSubview(view)
		let second = makeWindow()
		second.contentView?.addSubview(view)
		#expect(!view.isPaused)
		// A report about the window it has left is ignored
		NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: first)
		#expect(!view.isPaused)
	}

	/// The screen saver's host can leave the layer with a scale of zero, and a layer like
	/// that is never shown: the screen stayed black while the rain was drawn unseen.
	@Test func layerTakesItsScaleFromTheWindow() throws {
		let view = RainMetalView(frame: NSRect(x: 0, y: 0, width: 320, height: 200), config: .preset(.classic))
		let layer = try #require(view.layer)
		layer.contentsScale = 0

		let window = makeWindow()
		window.contentView?.addSubview(view)
		#expect(window.backingScaleFactor > 0)
		#expect(layer.contentsScale == window.backingScaleFactor)

		layer.contentsScale = 0
		view.viewDidChangeBackingProperties()
		#expect(layer.contentsScale == window.backingScaleFactor)
	}
}
