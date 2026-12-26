// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// Small pieces shared by the rest of the code.

import Foundation
import os

extension Logger {
	private static let subsystem = "com.jamieshorten.DigitalRainSaver"

	/// Problems with settings, textures, shaders and the camera.
	static let rain = Logger(subsystem: subsystem, category: "rain")
	/// When the screen saver starts, stops and is shown or hidden.
	static let lifecycle = Logger(subsystem: subsystem, category: "lifecycle")
}

extension Comparable {
	func clamped(to range: ClosedRange<Self>) -> Self {
		min(max(self, range.lowerBound), range.upperBound)
	}
}

extension Double {
	/// This value limited to a range. Anything that isn't a number becomes `fallback`.
	func clamped(to range: ClosedRange<Double>, fallback: Double) -> Double {
		isFinite ? clamped(to: range) : fallback
	}
}

/// Notification observers that are removed when this object goes away, so that whoever owns
/// it needs no `deinit` of its own.
///
/// Every handler runs on the main thread.
final class NotificationObservers: @unchecked Sendable {
	private let lock = NSLock()
	private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

	func add(_ name: Notification.Name, from center: NotificationCenter = .default, object: AnyObject? = nil, handler: @escaping @MainActor () -> Void) {
		let token = center.addObserver(forName: name, object: object, queue: .main) { _ in
			MainActor.assumeIsolated(handler)
		}
		lock.withLock { observers.append((center, token)) }
	}

	func removeAll() {
		let removed = lock.withLock {
			defer { observers = [] }
			return observers
		}
		for observer in removed {
			observer.center.removeObserver(observer.token)
		}
	}

	deinit {
		removeAll()
	}
}
