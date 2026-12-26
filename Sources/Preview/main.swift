// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
//
// A small app that shows the rain in a window next to its settings, for trying things out
// without installing the screen saver. It can also render a single frame to a PNG:
//
//   DigitalRainPreview --snapshot out.png [--version trinity] [--frames 300] [--size 1600x1000]
//                      [--json '{"effect":"pride","numColumns":60}']
//                      [--display-length 597]   (the display's longer side in mm, for glyph sizing)
//
// Started with --screen-saver, it opens straight into the full-screen preview.
//
// or measure how long the GPU takes to draw a frame, with the same options:
//
//   DigitalRainPreview --benchmark [--size 6016x3384] ...

import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct PreviewApp: App {
	@StateObject private var settings = RainSettings(defaults: .standard)

	var body: some Scene {
		WindowGroup("Digital Rain Preview") {
			HSplitView {
				RainPreview(config: settings.config, handlesClicks: true)
					.frame(minWidth: 480, maxWidth: .infinity, minHeight: 400, maxHeight: .infinity)
					.overlay(alignment: .bottomTrailing) {
						Button {
							ScreenSaverPreview.shared.show(config: settings.config)
						} label: {
							Label("Preview on All Displays", systemImage: "arrow.up.left.and.arrow.down.right")
						}
						.help("Show the rain as the screen saver will, on every display (⇧⌘F)")
						.padding(12)
					}
					.layoutPriority(1)
				VStack(spacing: 0) {
					SettingsPanel(settings: settings)
					Divider()
					CreditsView()
						.frame(maxWidth: .infinity, alignment: .leading)
						.padding(12)
				}
				.frame(minWidth: 500, idealWidth: 500, maxWidth: 560)
			}
			.frame(minWidth: 1000, minHeight: 560)
			.onChange(of: settings.config) {
				settings.save()
			}
			.onAppear {
				if CommandLine.arguments.contains("--screen-saver") {
					ScreenSaverPreview.shared.show(config: settings.config)
				}
			}
		}
		.commands {
			CommandGroup(before: .toolbar) {
				Button("Preview on All Displays") {
					ScreenSaverPreview.shared.show(config: settings.config)
				}
				.keyboardShortcut("f", modifiers: [.shift, .command])
				Divider()
			}
		}
	}
}

private func fail(_ message: String) -> Int32 {
	FileHandle.standardError.write(Data((message + "\n").utf8))
	return 1
}

@MainActor
private func runSnapshot(arguments: [String]) -> Int32 {
	func value(_ flag: String) -> String? {
		guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
		return arguments[index + 1]
	}

	let path = value("--snapshot")
	guard path != nil || arguments.contains("--benchmark") else { return fail("--snapshot needs a file to write") }
	var version = RainVersion.classic
	if let name = value("--version") {
		guard let named = RainVersion(rawValue: name) else {
			return fail("Unknown version \"\(name)\". Versions: \(RainVersion.allCases.map(\.rawValue).joined(separator: ", "))")
		}
		version = named
	}
	var frames = 300
	if let text = value("--frames") {
		guard let count = Int(text), count > 0 else { return fail("--frames must be a whole number above zero") }
		frames = count
	}
	let size = (value("--size") ?? "1600x1000").split(separator: "x").compactMap { Int($0) }
	guard size.count == 2, size.allSatisfy({ (1...16384).contains($0) }) else {
		return fail("--size must look like 1600x1000")
	}

	// Start from the version's preset, then overlay any options given as JSON
	var config = RainConfig.preset(version)
	var displayLength: Double?
	if let text = value("--display-length") {
		guard let length = Double(text), length > 0 else { return fail("--display-length needs the display's longer side in millimetres") }
		displayLength = length
	}
	if let json = value("--json") {
		do {
			let base = try JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any] ?? [:]
			guard let overlay = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
				return fail("--json must be an object, like '{\"numColumns\":60}'")
			}
			// Each option is decoded leniently, so check them one by one here: a misspelt
			// name or a value of the wrong kind should be an error, not silently ignored.
			for (key, value) in overlay {
				guard base[key] != nil || key == "backgroundImagePath" else { return fail("--json: unknown option \"\(key)\"") }
				let single = try JSONDecoder().decode(RainConfig.self, from: JSONSerialization.data(withJSONObject: [key: value]))
				let roundTrip = try JSONSerialization.jsonObject(with: JSONEncoder().encode(single)) as? [String: Any] ?? [:]
				let defaults = try JSONSerialization.jsonObject(with: JSONEncoder().encode(RainConfig())) as? [String: Any] ?? [:]
				let applied = (roundTrip[key] as? NSObject) != (defaults[key] as? NSObject)
				let sameAsDefault = (value as? NSObject) == (defaults[key] as? NSObject)
				guard applied || sameAsDefault else { return fail("--json: could not read a value for \"\(key)\"") }
			}
			let merged = base.merging(overlay) { _, new in new }
			config = try JSONDecoder().decode(RainConfig.self, from: JSONSerialization.data(withJSONObject: merged))
		} catch {
			return fail("Could not read --json: \(error)")
		}
	}

	if arguments.contains("--benchmark") {
		do {
			// How long it takes to get the first frame out: building the shaders and
			// loading the textures happens here
			let start = CACurrentMediaTime()
			let renderer = try RainRenderer(config: config)
		renderer.displayLength = displayLength
			renderer.displayLength = displayLength
			_ = renderer.benchmark(width: 64, height: 40, frames: 1, warmUp: 0)
			print(String(format: "%.1f ms to the first frame", (CACurrentMediaTime() - start) * 1000))
			let again = CACurrentMediaTime()
			_ = try RainRenderer(config: config).benchmark(width: 64, height: 40, frames: 1, warmUp: 0)
			print(String(format: "%.1f ms to the first frame of a second renderer", (CACurrentMediaTime() - again) * 1000))
			guard let milliseconds = renderer.benchmark(width: size[0], height: size[1], frames: frames) else {
				return fail("Rendering failed")
			}
			print(String(format: "%.3f ms of GPU time per frame (%@, %dx%d, %d frames)", milliseconds, version.rawValue, size[0], size[1], frames))
			return 0
		} catch {
			return fail("Could not start renderer: \(error)")
		}
	}

	do {
		let renderer = try RainRenderer(config: config)
		renderer.displayLength = displayLength
		guard let image = renderer.snapshot(width: size[0], height: size[1], frames: frames) else {
			return fail("Rendering failed")
		}
		guard renderer.resourceFailures.isEmpty else {
			return fail("Rendering was incomplete: \(renderer.resourceFailures.joined(separator: "; "))")
		}
		let url = URL(fileURLWithPath: path ?? "")
		guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
			return fail("Could not write \(url.path)")
		}
		CGImageDestinationAddImage(destination, image, nil)
		guard CGImageDestinationFinalize(destination) else { return fail("Could not write \(url.path)") }
		print("Wrote \(url.path)")
		return 0
	} catch {
		return fail("Could not start renderer: \(error)")
	}
}

if CommandLine.arguments.contains("--snapshot") || CommandLine.arguments.contains("--benchmark") {
	exit(runSnapshot(arguments: CommandLine.arguments))
} else {
	PreviewApp.main()
}
