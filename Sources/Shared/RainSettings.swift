// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import Combine
import Foundation

/// Loads and saves the configuration, and publishes edits to the settings UI.
final class RainSettings: ObservableObject {
	static let defaultsKey = "RainConfig"
	static let didSaveNotification = Notification.Name("DigitalRainSettingsDidSave")

	@Published var config: RainConfig

	private let defaults: UserDefaults

	init(defaults: UserDefaults) {
		self.defaults = defaults
		config = RainSettings.load(from: defaults)
	}

	static func load(from defaults: UserDefaults) -> RainConfig {
		guard let data = defaults.data(forKey: defaultsKey), let config = try? JSONDecoder().decode(RainConfig.self, from: data) else {
			return RainConfig.preset(.classic)
		}
		return config
	}

	func save() {
		guard let data = try? JSONEncoder().encode(config) else { return }
		defaults.set(data, forKey: RainSettings.defaultsKey)
		defaults.synchronize()
		NotificationCenter.default.post(name: RainSettings.didSaveNotification, object: nil)
	}

	/// Switches to one of the original's named versions, resetting every option it defines.
	func apply(version: RainVersion) {
		var preset = RainConfig.preset(version)
		// These aren't part of the original's versions, so they carry over
		preset.backgroundImagePath = config.backgroundImagePath
		preset.crt = config.crt
		config = preset
	}

	/// Copies an image into this app's own storage and uses it for the "image" effect.
	/// (A sandboxed screen saver host can't keep access to a file elsewhere on disk.)
	func importBackgroundImage(from url: URL) {
		let fileManager = FileManager.default
		guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
		let folder = support.appendingPathComponent("DigitalRain", isDirectory: true)
		do {
			try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
			let destination = folder.appendingPathComponent("background-\(UUID().uuidString).\(url.pathExtension)")
			try fileManager.copyItem(at: url, to: destination)
			let previous = config.backgroundImagePath
			config.backgroundImagePath = destination.path
			if let previous, previous.hasPrefix(folder.path) {
				try? fileManager.removeItem(atPath: previous)
			}
		} catch {
			NSLog("Digital Rain: could not import image: %@", String(describing: error))
		}
	}
}
