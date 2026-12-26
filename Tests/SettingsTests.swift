import Foundation
import Testing

/// Saving and loading settings, and looking after imported background images.
@Suite struct SettingsTests {
	/// Settings storage and an image folder that exist only for one test.
	private final class Sandbox {
		let suiteName = "DigitalRainTests-\(UUID().uuidString)"
		let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DigitalRainTests-\(UUID().uuidString)", isDirectory: true)
		let imageFolder: URL
		let defaults: UserDefaults

		init() throws {
			defaults = try #require(UserDefaults(suiteName: suiteName))
			imageFolder = folder.appendingPathComponent("Images", isDirectory: true)
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		}

		deinit {
			defaults.removePersistentDomain(forName: suiteName)
			try? FileManager.default.removeItem(at: folder)
		}

		func settings() -> RainSettings {
			RainSettings(defaults: defaults, imageFolder: imageFolder)
		}

		/// A file standing in for a picture somewhere on disk.
		func picture(_ name: String) throws -> URL {
			let url = folder.appendingPathComponent(name)
			try Data(name.utf8).write(to: url)
			return url
		}

		var importedImages: [String] {
			((try? FileManager.default.contentsOfDirectory(atPath: imageFolder.path)) ?? []).sorted()
		}
	}

	private func exists(_ path: String?) -> Bool {
		path.map { FileManager.default.fileExists(atPath: $0) } ?? false
	}

	@Test func startsWithTheClassicVersion() throws {
		#expect(try Sandbox().settings().config == .preset(.classic))
	}

	@Test func savedSettingsAreLoadedAgain() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.config = .preset(.trinity)
		settings.config.numColumns = 123
		settings.config.crt.enabled = true
		settings.save()

		#expect(sandbox.settings().config == settings.config)
		#expect(RainSettings.load(from: sandbox.defaults) == settings.config)
	}

	@Test func unreadableSettingsGiveTheClassicVersion() throws {
		let sandbox = try Sandbox()
		sandbox.defaults.set(Data("not settings".utf8), forKey: RainSettings.defaultsKey)
		#expect(sandbox.settings().config == .preset(.classic))
	}

	@Test func savingAnnouncesIt() async throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		await confirmation { saved in
			let observer = NotificationCenter.default.addObserver(forName: RainSettings.didSaveNotification, object: nil, queue: nil) { _ in saved() }
			settings.save()
			NotificationCenter.default.removeObserver(observer)
		}
	}

	@Test func choosingAVersionKeepsWhatIsNotPartOfIt() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.config.crt.enabled = true
		settings.config.crt.mask = 0.9
		settings.config.backgroundImagePath = "/tmp/picture.png"
		settings.config.numColumns = 17

		settings.apply(version: .operator_)

		var expected = RainConfig.preset(.operator_)
		expected.crt = settings.config.crt
		expected.backgroundImagePath = "/tmp/picture.png"
		#expect(settings.config == expected)
		#expect(settings.config.crt.mask == 0.9)
	}

	@Test func revertGoesBackToWhatWasSaved() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.config.numColumns = 44
		settings.save()
		settings.config.numColumns = 99
		settings.revert()
		#expect(settings.config.numColumns == 44)
	}

	@Test func knowsWhetherAStyleHasBeenChanged() throws {
		let settings = try Sandbox().settings()
		#expect(!settings.isModified)
		settings.config.crt.enabled = true
		settings.config.backgroundImagePath = "/tmp/picture.png"
		#expect(!settings.isModified, "these are not part of a style")
		settings.config.numColumns += 1
		#expect(settings.isModified)
		settings.apply(version: .trinity)
		#expect(!settings.isModified)
	}

	// MARK: Color mode

	@Test func otherColorModesMakeTheCursorWhite() throws {
		let settings = try Sandbox().settings()
		settings.apply(version: .operator_)
		let preset = RainConfig.preset(.operator_)

		settings.apply(effect: .pride)
		#expect(settings.config.effect == .pride)
		#expect(settings.config.cursorColor == .white)
		#expect(settings.config.cursorIntensity == 2)
		#expect(settings.config.glintColor == .white)

		// Moving between two of them changes nothing more
		settings.config.cursorIntensity = 4
		settings.apply(effect: .mirror)
		#expect(settings.config.cursorIntensity == 4)

		// Back to the palette: what was left alone returns to the style's values
		settings.config.cursorIntensity = 2
		settings.apply(effect: .palette)
		#expect(settings.config.cursorColor == preset.cursorColor)
		#expect(settings.config.cursorIntensity == preset.cursorIntensity)
		#expect(settings.config.glintColor == preset.glintColor)
	}

	/// Colors chosen by hand used to be overwritten whenever the color mode changed.
	@Test func colorsChosenByHandSurviveAChangeOfColorMode() throws {
		let settings = try Sandbox().settings()
		let mine = RainColor(0.9, 0.1, 0.6)
		settings.config.cursorColor = mine
		settings.config.glintColor = mine

		settings.apply(effect: .image)
		#expect(settings.config.cursorColor == mine)
		#expect(settings.config.glintColor == mine)

		settings.apply(effect: .palette)
		#expect(settings.config.cursorColor == mine)
		#expect(settings.config.glintColor == mine)
	}

	@Test func importedImagesKeepTheirName() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.importBackgroundImage(from: try sandbox.picture("My holiday - beach.png"))
		let path = try #require(settings.config.backgroundImagePath)
		#expect(RainSettings.imageName(forPath: path) == "My holiday - beach.png")
		#expect(RainSettings.imageName(forPath: "/somewhere/else.jpg") == "else.jpg")
	}

	// MARK: Background images

	@Test func importCopiesThePicture() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		let picture = try sandbox.picture("first.png")

		#expect(settings.importBackgroundImage(from: picture))

		let path = try #require(settings.config.backgroundImagePath)
		#expect(path.hasPrefix(sandbox.imageFolder.path))
		#expect(path.hasSuffix(".png"))
		#expect(try Data(contentsOf: URL(fileURLWithPath: path)) == Data("first.png".utf8))
		#expect(exists(picture.path), "the original must be left alone")
	}

	@Test func importFailsQuietlyForAMissingFile() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		#expect(!settings.importBackgroundImage(from: sandbox.folder.appendingPathComponent("missing.png")))
		#expect(settings.config.backgroundImagePath == nil)
	}

	/// Cancelling after choosing a new picture used to leave the saved settings pointing at
	/// a picture that had already been deleted.
	@Test func cancellingKeepsTheSavedPicture() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.importBackgroundImage(from: try sandbox.picture("first.png"))
		settings.save()
		let saved = try #require(settings.config.backgroundImagePath)

		// A new session: choose another picture, then cancel
		let session = sandbox.settings()
		session.importBackgroundImage(from: try sandbox.picture("second.png"))
		#expect(exists(saved), "the saved picture must survive until the change is saved")
		#expect(sandbox.importedImages.count == 2)
		session.revert()

		#expect(session.config.backgroundImagePath == saved)
		#expect(exists(saved))
		#expect(sandbox.importedImages.count == 1, "the unused copy should be removed")
	}

	@Test func savingRemovesPicturesNoLongerUsed() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.importBackgroundImage(from: try sandbox.picture("first.png"))
		settings.save()
		let first = try #require(settings.config.backgroundImagePath)

		settings.importBackgroundImage(from: try sandbox.picture("second.png"))
		settings.importBackgroundImage(from: try sandbox.picture("third.png"))
		settings.save()
		let third = try #require(settings.config.backgroundImagePath)

		#expect(!exists(first))
		#expect(exists(third))
		#expect(sandbox.importedImages.count == 1)

		settings.config.backgroundImagePath = nil
		settings.save()
		#expect(sandbox.importedImages.isEmpty)
	}

	@Test func onlyItsOwnFilesAreEverDeleted() throws {
		let sandbox = try Sandbox()
		let settings = sandbox.settings()
		settings.importBackgroundImage(from: try sandbox.picture("first.png"))
		settings.save()

		// Something else in the image folder, and settings that point outside it
		let stranger = sandbox.imageFolder.appendingPathComponent("notes.txt")
		try Data("keep me".utf8).write(to: stranger)
		let outside = try sandbox.picture("elsewhere.png")
		settings.config.backgroundImagePath = outside.path
		settings.save()
		settings.config.backgroundImagePath = nil
		settings.save()

		#expect(exists(stranger.path))
		#expect(exists(outside.path))
		#expect(sandbox.importedImages == ["notes.txt"])
	}
}
