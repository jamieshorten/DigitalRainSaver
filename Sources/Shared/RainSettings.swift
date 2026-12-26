// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).

import Combine
import Foundation

/// Loads and saves the configuration, and publishes edits to the settings UI.
final class RainSettings: ObservableObject {
	static let defaultsKey = "RainConfig"
	static let didSaveNotification = Notification.Name("DigitalRainSettingsDidSave")
	/// Posted to other processes as well. It carries nothing: receivers read the settings
	/// themselves. (A sandboxed process, like the one that hosts screen savers, may only
	/// post distributed notifications that carry nothing.)
	static let didSaveDistributedNotification = Notification.Name("com.jamieshorten.DigitalRainSaver.settingsDidSave")

	@Published var config: RainConfig

	private let defaults: UserDefaults

	private let imageFolder: URL?

	/// - Parameter imageFolder: where imported background images are kept. Defaults to a
	///   folder in Application Support.
	init(defaults: UserDefaults, imageFolder: URL? = nil) {
		self.defaults = defaults
		self.imageFolder = imageFolder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
			.appendingPathComponent("DigitalRain", isDirectory: true)
		config = RainSettings.load(from: defaults)
	}

	static func load(from defaults: UserDefaults) -> RainConfig {
		guard let data = defaults.data(forKey: defaultsKey) else { return RainConfig.preset(.classic) }
		do {
			return try JSONDecoder().decode(RainConfig.self, from: data)
		} catch {
			NSLog("Digital Rain: saved settings could not be read, using the defaults: %@", String(describing: error))
			return RainConfig.preset(.classic)
		}
	}

	func save() {
		do {
			let data = try JSONEncoder().encode(config)
			defaults.set(data, forKey: RainSettings.defaultsKey)
			defaults.synchronize()
		} catch {
			NSLog("Digital Rain: settings could not be saved: %@", String(describing: error))
			return
		}
		removeImportedImages(except: config.backgroundImagePath)
		NotificationCenter.default.post(name: RainSettings.didSaveNotification, object: nil)
		DistributedNotificationCenter.default().postNotificationName(RainSettings.didSaveDistributedNotification, object: nil, userInfo: nil, deliverImmediately: true)
	}

	/// Abandons unsaved changes, going back to what was last saved.
	func revert() {
		config = RainSettings.load(from: defaults)
		removeImportedImages(except: config.backgroundImagePath)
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
	///
	/// The image it replaces is left alone until the settings are saved: until then the saved
	/// settings still refer to it, and the change can still be cancelled.
	@discardableResult
	func importBackgroundImage(from url: URL) -> Bool {
		guard let imageFolder else { return false }
		let fileManager = FileManager.default
		do {
			try fileManager.createDirectory(at: imageFolder, withIntermediateDirectories: true)
			let destination = imageFolder.appendingPathComponent("\(RainSettings.imagePrefix)\(UUID().uuidString).\(url.pathExtension)")
			try fileManager.copyItem(at: url, to: destination)
			config.backgroundImagePath = destination.path
			return true
		} catch {
			NSLog("Digital Rain: could not import image: %@", String(describing: error))
			return false
		}
	}

	private static let imagePrefix = "background-"

	/// Deletes every imported image apart from the one in use. Only files this class put in
	/// its own folder are touched.
	private func removeImportedImages(except keptPath: String?) {
		guard let imageFolder else { return }
		let fileManager = FileManager.default
		let kept = keptPath.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
		let files = (try? fileManager.contentsOfDirectory(at: imageFolder, includingPropertiesForKeys: nil)) ?? []
		for file in files where file.lastPathComponent.hasPrefix(RainSettings.imagePrefix) && file.standardizedFileURL.path != kept {
			try? fileManager.removeItem(at: file)
		}
	}
}
