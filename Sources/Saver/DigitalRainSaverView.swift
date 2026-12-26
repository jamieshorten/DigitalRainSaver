// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import AppKit
import os
import ScreenSaver
import SwiftUI

private let log = Logger(subsystem: "com.jamieshorten.DigitalRainSaver", category: "lifecycle")

@objc(DigitalRainSaverView)
final class DigitalRainSaverView: ScreenSaverView {
	private var rainView: RainMetalView?
	private var sheetController: SettingsSheetController?
	private var observers: [NSObjectProtocol] = []
	private var occlusionObserver: NSObjectProtocol?

	/// Set when a full-screen run has ended. See `updateRendering()`.
	private var suspended = false

	private static var defaults: UserDefaults {
		let identifier = Bundle(for: DigitalRainSaverView.self).bundleIdentifier ?? "com.jamieshorten.DigitalRainSaver"
		let defaults = ScreenSaverDefaults(forModuleWithName: identifier) ?? .standard
		// Settings may have been saved by another process (the options sheet has its own host)
		defaults.synchronize()
		return defaults
	}

	override init?(frame: NSRect, isPreview: Bool) {
		super.init(frame: frame, isPreview: isPreview)
		wantsLayer = true
		layer?.backgroundColor = NSColor.black.cgColor

		let rainView = RainMetalView(frame: bounds, config: RainSettings.load(from: DigitalRainSaverView.defaults))
		rainView.autoresizingMask = [.width, .height]
		rainView.isPaused = true
		addSubview(rainView)
		self.rainView = rainView
		log.notice("init isPreview=\(isPreview, privacy: .public) size=\(Int(frame.width), privacy: .public)x\(Int(frame.height), privacy: .public)")

		// Pick up changes made in the options sheet
		observers.append(NotificationCenter.default.addObserver(forName: RainSettings.didSaveNotification, object: nil, queue: .main) { [weak self] _ in
			log.notice("settings saved")
			self?.reloadConfig()
			self?.updateRendering()
		})

		// Recent versions of macOS don't reliably call stopAnimation() when the screen saver is
		// dismissed, and keep the view alive afterwards. Stop rendering explicitly, so that no
		// GPU work continues in the background.
		observers.append(DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screensaver.willstop"), object: nil, queue: .main) { [weak self] _ in
			guard let self else { return }
			log.notice("willstop fullScreen=\(self.isFullScreen, privacy: .public)")
			if self.isFullScreen {
				self.suspended = true
				self.updateRendering()
			}
		})
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	deinit {
		for observer in observers {
			NotificationCenter.default.removeObserver(observer)
			DistributedNotificationCenter.default().removeObserver(observer)
		}
		if let occlusionObserver {
			NotificationCenter.default.removeObserver(occlusionObserver)
		}
	}

	// MARK: - Deciding when to render

	/// Whether this view is the real screen saver, covering a display, as opposed to the small
	/// preview inside System Settings. (`isPreview` is not reliable on recent versions of macOS.)
	private var isFullScreen: Bool {
		guard let window, let screen = window.screen else { return false }
		return window.frame.width >= screen.frame.width && window.frame.height >= screen.frame.height
	}

	/// The host's start and stop calls can't be relied on: the preview in System Settings is
	/// sometimes stopped and never started again, which used to leave it black. So the rule is
	/// simply to render whenever the view is in a window. The one exception is a full-screen run
	/// that has ended, because macOS keeps those views around afterwards; they stay suspended
	/// until they are started or shown again.
	private func updateRendering() {
		guard let rainView else { return }
		let shouldRender = window != nil && !suspended
		guard shouldRender == rainView.isPaused else { return }
		log.notice("rendering=\(shouldRender, privacy: .public) fullScreen=\(self.isFullScreen, privacy: .public)")
		rainView.isPaused = !shouldRender
	}

	private func reloadConfig() {
		rainView?.config = RainSettings.load(from: DigitalRainSaverView.defaults)
	}

	override func viewDidMoveToWindow() {
		super.viewDidMoveToWindow()
		log.notice("moved to window=\(self.window != nil, privacy: .public)")
		if let occlusionObserver {
			NotificationCenter.default.removeObserver(occlusionObserver)
			self.occlusionObserver = nil
		}
		if let window {
			// Being shown again also ends a suspension
			occlusionObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
				guard let self, let window = self.window, window.occlusionState.contains(.visible), self.suspended else { return }
				log.notice("visible again")
				self.suspended = false
				self.reloadConfig()
				self.rainView?.restart()
				self.updateRendering()
			}
			suspended = false
			reloadConfig()
		}
		updateRendering()
	}

	override func startAnimation() {
		super.startAnimation()
		log.notice("startAnimation")
		// This call can arrive seconds after the view is already on screen and drawing;
		// only begin again from the start if it wasn't.
		let wasRendering = rainView?.isPaused == false
		suspended = false
		reloadConfig()
		if !wasRendering {
			rainView?.restart()
		}
		updateRendering()
	}

	override func stopAnimation() {
		super.stopAnimation()
		log.notice("stopAnimation fullScreen=\(self.isFullScreen, privacy: .public)")
		if isFullScreen {
			suspended = true
		}
		updateRendering()
	}

	// The Metal view draws itself on its own schedule
	override func animateOneFrame() {}

	override func draw(_ rect: NSRect) {
		NSColor.black.setFill()
		rect.fill()
	}

	override var hasConfigureSheet: Bool { true }

	override var configureSheet: NSWindow? {
		let controller = SettingsSheetController(defaults: DigitalRainSaverView.defaults)
		sheetController = controller
		return controller.window
	}
}

/// Owns the options sheet's window.
final class SettingsSheetController {
	let window: NSWindow
	private let settings: RainSettings

	init(defaults: UserDefaults) {
		settings = RainSettings(defaults: defaults)
		window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
		window.title = "Digital Rain Options"
		window.isReleasedWhenClosed = false
		window.contentView = NSHostingView(rootView: SettingsSheet(
			settings: settings,
			onCancel: { [weak self] in self?.close(saving: false) },
			onDone: { [weak self] in self?.close(saving: true) }
		))
	}

	private func close(saving: Bool) {
		// Finish any text field edit in progress before reading the values
		window.makeFirstResponder(nil)
		if saving {
			settings.save()
		} else {
			settings.revert()
		}
		if let parent = window.sheetParent {
			parent.endSheet(window)
		} else {
			window.close()
		}
		// Tear the SwiftUI hierarchy down, so the live preview stops rendering
		window.contentView = nil
	}
}
