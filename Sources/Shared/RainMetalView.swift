// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import AppKit
import MetalKit
import SwiftUI

/// A view that shows the digital rain. Used by the screen saver, the settings preview and the preview app.
final class RainMetalView: MTKView {
	private var renderer: RainRenderer?

	var config: RainConfig {
		didSet { renderer?.config = config }
	}

	/// Whether clicks make ripples in the mirror effect.
	var handlesClicks = false

	init(frame: CGRect, config: RainConfig) {
		self.config = config
		super.init(frame: frame, device: MTLCreateSystemDefaultDevice())

		colorPixelFormat = .bgra8Unorm
		framebufferOnly = true
		preferredFramesPerSecond = 60
		enableSetNeedsDisplay = false
		autoResizeDrawable = true
		clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
		// The original writes its colors straight to an sRGB canvas
		(layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)

		do {
			let renderer = try RainRenderer(config: config, device: device)
			self.renderer = renderer
			delegate = renderer
		} catch {
			NSLog("Digital Rain: could not start renderer: %@", String(describing: error))
			isPaused = true
		}
	}

	@available(*, unavailable)
	required init(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	func restart() {
		renderer?.restart()
	}

	override func mouseDown(with event: NSEvent) {
		guard handlesClicks, bounds.width > 0, bounds.height > 0 else {
			super.mouseDown(with: event)
			return
		}
		let point = convert(event.locationInWindow, from: nil)
		let y = isFlipped ? bounds.height - point.y : point.y
		renderer?.addClick(x: Float(point.x / bounds.width), y: Float(y / bounds.height))
	}
}

/// SwiftUI wrapper around `RainMetalView`.
struct RainPreview: NSViewRepresentable {
	var config: RainConfig
	var handlesClicks = false

	func makeNSView(context: Context) -> RainMetalView {
		let view = RainMetalView(frame: .zero, config: config)
		view.handlesClicks = handlesClicks
		return view
	}

	func updateNSView(_ view: RainMetalView, context: Context) {
		if view.config != config {
			view.config = config
		}
	}

	static func dismantleNSView(_ view: RainMetalView, coordinator: ()) {
		view.isPaused = true
	}
}
