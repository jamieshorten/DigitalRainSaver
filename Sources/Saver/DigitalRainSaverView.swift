// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import AppKit
import ObjectiveC
import os
import ScreenSaver
import SwiftUI

private let log = Logger(subsystem: "com.jamieshorten.DigitalRainSaver", category: "lifecycle")

@objc(DigitalRainSaverView)
final class DigitalRainSaverView: ScreenSaverView {
	private var rainView: RainMetalView?
	private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
	private var occlusionObserver: NSObjectProtocol?

	/// Set when a full-screen run has ended. See `updateRendering()`.
	private var suspended = false

	/// Whether this view was covering a display when that could last be worked out.
	private var wasFullScreen = false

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
		addSubview(rainView)
		self.rainView = rainView
		log.notice("init isPreview=\(isPreview, privacy: .public) size=\(Int(frame.width), privacy: .public)x\(Int(frame.height), privacy: .public)")

		// Pick up changes made in the options sheet. It may belong to another process (the
		// small preview in System Settings and the full-screen saver have separate hosts),
		// so listen for the announcement that crosses processes as well as the local one.
		let settingsSaved: @Sendable (Notification) -> Void = { [weak self] _ in
			MainActor.assumeIsolated {
				log.notice("settings saved")
				self?.reloadConfig()
			}
		}
		observe(NotificationCenter.default, RainSettings.didSaveNotification, settingsSaved)
		observe(DistributedNotificationCenter.default(), RainSettings.didSaveDistributedNotification, settingsSaved)

		// Recent versions of macOS don't reliably call stopAnimation() when the screen saver is
		// dismissed, and keep the view alive afterwards. Stop rendering explicitly, so that no
		// GPU work continues in the background.
		observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.screensaver.willstop")) { [weak self] _ in
			MainActor.assumeIsolated {
				self?.screenSaverStopped(reason: "willstop")
			}
		}
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	deinit {
		for observer in observers {
			observer.center.removeObserver(observer.token)
		}
		if let occlusionObserver {
			NotificationCenter.default.removeObserver(occlusionObserver)
		}
	}

	private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping @Sendable (Notification) -> Void) {
		observers.append((center, center.addObserver(forName: name, object: nil, queue: .main, using: handler)))
	}

	// MARK: - Deciding when to render

	/// Whether this view is the real screen saver, covering a display, as opposed to the small
	/// preview inside System Settings. (`isPreview` is not reliable on recent versions of macOS.)
	///
	/// This can't always be worked out: a display that has gone to sleep or been unplugged
	/// leaves the window with no screen. The last answer is used then, so that a saver whose
	/// display went away first is still stopped.
	private var isFullScreen: Bool {
		if let window, let screen = window.screen {
			wasFullScreen = window.frame.width >= screen.frame.width && window.frame.height >= screen.frame.height
		}
		return wasFullScreen
	}

	/// The host's start and stop calls can't be relied on: the preview in System Settings is
	/// sometimes stopped and never started again, which used to leave it black. So the rule is
	/// simply to render whenever the view is in a window. The one exception is a full-screen run
	/// that has ended, because macOS keeps those views around afterwards; they stay suspended
	/// until they are started or shown again.
	private func updateRendering() {
		guard let rainView else { return }
		let shouldRender = !suspended
		guard shouldRender != rainView.isRenderingEnabled else { return }
		log.notice("rendering=\(shouldRender, privacy: .public) fullScreen=\(self.isFullScreen, privacy: .public)")
		rainView.isRenderingEnabled = shouldRender
		if !shouldRender {
			// A view that macOS keeps around after its run must not keep hold of its textures,
			// which run to well over 100 MB on a large display
			rainView.releaseRenderTargets()
		}
	}

	private func screenSaverStopped(reason: String) {
		let fullScreen = isFullScreen
		log.notice("\(reason, privacy: .public) fullScreen=\(fullScreen, privacy: .public)")
		if fullScreen {
			suspended = true
		}
		updateRendering()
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
			// Being hidden ends a full-screen run, and being shown again ends a suspension
			occlusionObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
				MainActor.assumeIsolated {
					guard let self, let window = self.window else { return }
					let visible = window.occlusionState.contains(.visible)
					log.notice("window visible=\(visible, privacy: .public)")
					if !visible {
						// A full-screen saver that can no longer be seen has ended, whether
						// or not macOS goes on to say so
						if !self.suspended {
							self.screenSaverStopped(reason: "hidden")
						}
						return
					}
					guard self.suspended else { return }
					self.suspended = false
					self.reloadConfig()
					self.rainView?.restart()
					self.updateRendering()
				}
			}
			suspended = false
			reloadConfig()
			_ = isFullScreen
		}
		updateRendering()
	}

	override func startAnimation() {
		super.startAnimation()
		// This call can arrive seconds after the view is already on screen and drawing;
		// only begin again from the start if it wasn't.
		let wasRendering = rainView?.isPaused == false
		log.notice("startAnimation wasRendering=\(wasRendering, privacy: .public) fullScreen=\(self.isFullScreen, privacy: .public)")
		suspended = false
		reloadConfig()
		if !wasRendering {
			rainView?.restart()
		}
		updateRendering()
	}

	override func stopAnimation() {
		super.stopAnimation()
		screenSaverStopped(reason: "stopAnimation")
	}

	// The Metal view draws itself on its own schedule
	override func animateOneFrame() {}

	override func draw(_ rect: NSRect) {
		NSColor.black.setFill()
		rect.fill()
	}

	override var hasConfigureSheet: Bool { true }

	override var configureSheet: NSWindow? {
		SettingsSheetController(defaults: DigitalRainSaverView.defaults).window
	}
}

/// Owns the options sheet's window.
///
/// The window keeps its controller alive for as long as the sheet is up. The screen saver
/// view that was asked for the sheet can't be relied on for that: the host is free to discard
/// the view while its sheet is still open, which would leave Cancel and Done doing nothing.
@MainActor
final class SettingsSheetController {
	let window: NSWindow
	private let settings: RainSettings
	private static var ownerKey: UInt8 = 0

	init(defaults: UserDefaults) {
		settings = RainSettings(defaults: defaults)
		// A sheet has no title bar. The title is still set, because VoiceOver reads it.
		window = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsSheet.size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
		window.title = "Digital Rain Options"
		window.titleVisibility = .hidden
		window.titlebarAppearsTransparent = true
		window.isReleasedWhenClosed = false
		window.contentView = NSHostingView(rootView: SettingsSheet(
			settings: settings,
			onCancel: { [weak self] in self?.close(saving: false) },
			onDone: { [weak self] in self?.close(saving: true) }
		))
		objc_setAssociatedObject(window, &SettingsSheetController.ownerKey, self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
	}

	private func close(saving: Bool) {
		// Finish any text field edit in progress before reading the values
		window.makeFirstResponder(nil)
		if saving {
			settings.save()
		} else {
			settings.revert()
		}
		// A color well may have left the color panel open
		if NSColorPanel.sharedColorPanelExists {
			NSColorPanel.shared.close()
		}
		if let parent = window.sheetParent {
			parent.endSheet(window)
		} else {
			window.close()
		}
		// Tear the SwiftUI hierarchy down, so the live preview stops rendering, and let go
		// of this controller. Not right now, though: this is running inside one of that
		// hierarchy's own button actions.
		let window = window
		DispatchQueue.main.async {
			window.contentView = nil
			objc_setAssociatedObject(window, &SettingsSheetController.ownerKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
		}
	}
}
