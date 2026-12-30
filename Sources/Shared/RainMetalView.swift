// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import AppKit
import MetalKit
import os
import SwiftUI

/// A view that shows the digital rain. Used by the screen saver, the settings preview and the preview app.
final class RainMetalView: MTKView {
	private var renderer: RainRenderer?
	private let occlusionObservers = NotificationObservers()
	private let screenObservers = NotificationObservers()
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
			Logger.rain.error("Could not start renderer: \(error)")
		}
		updatePaused()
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
		occlusionObservers.removeAll()
		// Until a window says otherwise, assume it can be seen. Some windows (those of the
		// process that hosts screen savers among them) never report, and drawing needlessly
		// is a far smaller fault than showing a black rectangle.
		isOccluded = false
		screenObservers.removeAll()
		if let window {
			// Glyphs can be sized to the display, so follow the window from one to another
			screenObservers.add(NSWindow.didChangeScreenNotification, object: window) { [weak self] in
				self?.updateDisplayLength()
				self?.updateContentsScale()
			}
			screenObservers.add(NSApplication.didChangeScreenParametersNotification) { [weak self] in
				self?.updateDisplayLength()
				self?.updateContentsScale()
			}
			updateDisplayLength()
			updateContentsScale()
			occlusionObservers.add(NSWindow.didChangeOcclusionStateNotification, object: window) { [weak self, weak window] in
				guard let self, let window, window === self.window else { return }
				self.isOccluded = !window.occlusionState.contains(.visible)
				self.updatePaused()
			}
		}
		updatePaused()
	}

	override func viewDidChangeBackingProperties() {
		super.viewDidChangeBackingProperties()
		updateContentsScale()
	}

	/// Gives the layer the window's scale (2 on a Retina display).
	///
	/// `MTKView` normally sees to this itself. In the process that hosts screen savers it
	/// can be left at zero: the view is made before that process knows about any display,
	/// and joining a window there doesn't count as a change of scale. The frames are still
	/// drawn at the right size, but a layer with a scale of zero is never put on screen,
	/// so all that shows is the black behind it.
	private func updateContentsScale() {
		guard let layer, let scale = window?.backingScaleFactor, scale > 0, layer.contentsScale != scale else { return }
		Logger.rain.notice("layer scale \(layer.contentsScale, privacy: .public) -> \(scale, privacy: .public)")
		layer.contentsScale = scale
	}

	/// However small this view is, it stands for the whole display it is on: the thumbnail
	/// in System Settings and the preview beside the options show what the full screen will.
	private func updateDisplayLength() {
		if let screen = window?.screen {
			renderer?.displayLength = screen.longSideMillimetres
		}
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

enum DisplayMetrics {
	/// Used for a display that doesn't say how large it is (some projectors and televisions
	/// don't). About 109 points to the inch, typical of a desktop monitor.
	static let fallbackPointsPerMillimetre = 4.3

	/// The longer side of a display in millimetres, given the size it reports and its size
	/// in points.
	static func longSide(reportedMillimetres: CGSize, points: CGSize) -> Double {
		let reported = max(reportedMillimetres.width, reportedMillimetres.height)
		if reported.isFinite, reported > 0 {
			return reported
		}
		return max(points.width, points.height) / fallbackPointsPerMillimetre
	}
}

extension NSScreen {
	var longSideMillimetres: Double {
		var reported = CGSize.zero
		if let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
			reported = CGDisplayScreenSize(number.uint32Value)
		}
		return DisplayMetrics.longSide(reportedMillimetres: reported, points: frame.size)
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
