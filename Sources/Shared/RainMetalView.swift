// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import AppKit
import MetalKit
import SwiftUI

/// A view that shows the digital rain. Used by the screen saver, the settings preview and the preview app.
final class RainMetalView: MTKView {
	private var renderer: RainRenderer?
	private var occlusionObserver: NSObjectProtocol?
	/// Whether the window has said that none of it can be seen.
	private var isOccluded = false

	var config: RainConfig {
		didSet { renderer?.config = config }
	}

	/// Whether clicks make ripples in the mirror effect.
	var handlesClicks = false

	/// Whether the owner of this view wants the rain drawn. Even then it is only drawn while
	/// the view is in a window that can be seen: there is no point animating, or keeping the
	/// camera on, for a window that is covered up, minimized or on another desktop.
	var isRenderingEnabled = true {
		didSet { updatePaused() }
	}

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
		}
		updatePaused()
	}

	deinit {
		if let occlusionObserver {
			NotificationCenter.default.removeObserver(occlusionObserver)
		}
	}

	@available(*, unavailable)
	required init(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	func restart() {
		renderer?.restart()
	}

	/// Frees the large textures used for drawing. They are made again when drawing resumes.
	func releaseRenderTargets() {
		renderer?.releaseRenderTargets()
	}

	override func viewDidMoveToWindow() {
		super.viewDidMoveToWindow()
		if let occlusionObserver {
			NotificationCenter.default.removeObserver(occlusionObserver)
			self.occlusionObserver = nil
		}
		// Until a window says otherwise, assume it can be seen. Some windows (those of the
		// process that hosts screen savers among them) never report, and drawing needlessly
		// is a far smaller fault than showing a black rectangle.
		isOccluded = false
		if let window {
			occlusionObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] notification in
				guard let self, let window = notification.object as? NSWindow else { return }
				self.isOccluded = !window.occlusionState.contains(.visible)
				self.updatePaused()
			}
		}
		updatePaused()
	}

	private func updatePaused() {
		let shouldRender = renderer != nil && isRenderingEnabled && window != nil && !isOccluded
		if isPaused == shouldRender {
			isPaused = !shouldRender
		}
		renderer?.setActive(shouldRender)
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
		view.isRenderingEnabled = false
	}
}
