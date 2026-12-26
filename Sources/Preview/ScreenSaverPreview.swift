// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import AppKit
import os

/// Shows the rain the way the screen saver will: on every display, covering everything,
/// until a key is pressed.
@MainActor
final class ScreenSaverPreview {
	static let shared = ScreenSaverPreview()

	private var windows: [NSWindow] = []
	private var eventMonitor: Any?
	private let observers = NotificationObservers()

	var isShowing: Bool { !windows.isEmpty }

	func show(config: RainConfig) {
		guard !isShowing else { return }
		// In the mirror effect a click makes a ripple, so there it doesn't end the preview
		let clicksMakeRipples = config.effect == .mirror

		for screen in NSScreen.screens {
			let window = CoveringWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
			window.setFrame(screen.frame, display: false)
			window.level = .screenSaver
			window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
			window.isReleasedWhenClosed = false
			window.isOpaque = true
			window.backgroundColor = .black
			window.hasShadow = false
			window.animationBehavior = .none

			let rain = RainMetalView(frame: NSRect(origin: .zero, size: screen.frame.size), config: config)
			rain.handlesClicks = clicksMakeRipples
			rain.autoresizingMask = [.width, .height]
			window.contentView = rain
			if screen == NSScreen.main {
				addHint(to: rain, clicksMakeRipples: clicksMakeRipples)
			}
			windows.append(window)
		}
		// The window on the main display takes the keyboard
		for window in windows.reversed() {
			window.makeKeyAndOrderFront(nil)
		}
		NSCursor.setHiddenUntilMouseMoves(true)

		eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
			if event.type == .leftMouseDown, clicksMakeRipples {
				return event
			}
			self?.hide(reason: "key or click")
			return nil
		}
		// Displays being plugged in or rearranged would leave the windows in the wrong
		// places, and switching to another app would leave them covering it
		// (macOS also sends this notice when nothing has moved, at launch for one, so check)
		let frames = NSScreen.screens.map(\.frame)
		observers.add(NSApplication.didChangeScreenParametersNotification) { [weak self] in
			if NSScreen.screens.map(\.frame) != frames {
				self?.hide(reason: "displays changed")
			}
		}
		observers.add(NSApplication.didResignActiveNotification) { [weak self] in self?.hide(reason: "another app came forward") }
		Logger.lifecycle.notice("full-screen preview shown on \(self.windows.count, privacy: .public) display(s), active=\(NSApp.isActive, privacy: .public)")
	}

	func hide(reason: String = "asked") {
		guard isShowing else { return }
		Logger.lifecycle.notice("full-screen preview hidden: \(reason, privacy: .public)")
		if let eventMonitor {
			NSEvent.removeMonitor(eventMonitor)
		}
		eventMonitor = nil
		observers.removeAll()
		for window in windows {
			(window.contentView as? RainMetalView)?.isRenderingEnabled = false
			window.orderOut(nil)
			window.contentView = nil
		}
		windows = []
		NSCursor.setHiddenUntilMouseMoves(false)
	}

	/// Says how to get out, then fades away.
	private func addHint(to view: NSView, clicksMakeRipples: Bool) {
		let text = clicksMakeRipples ? "Press any key to return" : "Press any key or click to return"
		let label = NSTextField(labelWithString: text)
		label.font = .systemFont(ofSize: NSFont.systemFontSize(for: .large), weight: .medium)
		label.textColor = .white
		label.alignment = .center

		let pill = NSVisualEffectView()
		pill.material = .hudWindow
		pill.blendingMode = .withinWindow
		pill.state = .active
		pill.wantsLayer = true
		pill.layer?.cornerRadius = 12
		pill.translatesAutoresizingMaskIntoConstraints = false
		label.translatesAutoresizingMaskIntoConstraints = false
		pill.addSubview(label)
		view.addSubview(pill)
		NSLayoutConstraint.activate([
			label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 16),
			label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -16),
			label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 10),
			label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -10),
			pill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
			pill.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -48),
		])

		Task { @MainActor [weak pill] in
			try? await Task.sleep(for: .seconds(3))
			guard let pill else { return }
			NSAnimationContext.runAnimationGroup { context in
				context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.6
				pill.animator().alphaValue = 0
			} completionHandler: { [weak pill] in
				MainActor.assumeIsolated { pill?.removeFromSuperview() }
			}
		}
	}
}

/// A window with no title bar can't normally take the keyboard; this one must, to hear the
/// key press that dismisses it.
private final class CoveringWindow: NSWindow {
	override var canBecomeKey: Bool { true }
	override var canBecomeMain: Bool { false }
}
