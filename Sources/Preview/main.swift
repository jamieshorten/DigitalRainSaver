// Digital Rain — an AI-generated Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
//
// A small app that shows the rain in a window next to its settings, for trying things out
// without installing the screen saver. It can also render a single frame to a PNG:
//
//   DigitalRainPreview --snapshot out.png [--version trinity] [--frames 300] [--size 1600x1000]
//                      [--json '{"effect":"pride","numColumns":60}']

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
					.layoutPriority(1)
				VStack(spacing: 0) {
					SettingsPanel(settings: settings)
					Divider()
					CreditsView()
						.frame(maxWidth: .infinity, alignment: .leading)
						.padding(12)
				}
				.frame(minWidth: 500, idealWidth: 520, maxWidth: 640)
			}
			.frame(minWidth: 1000, minHeight: 560)
			.onChange(of: settings.config) {
				settings.save()
			}
		}
	}
}

private func runSnapshot(arguments: [String]) -> Int32 {
	func value(_ flag: String) -> String? {
		guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
		return arguments[index + 1]
	}

	guard let path = value("--snapshot") else { return 1 }
	let version = value("--version").flatMap(RainVersion.init(rawValue:)) ?? .classic
	let frames = value("--frames").flatMap(Int.init) ?? 300
	let size = (value("--size") ?? "1600x1000").split(separator: "x").compactMap { Int($0) }
	guard size.count == 2 else {
		FileHandle.standardError.write(Data("--size must look like 1600x1000\n".utf8))
		return 1
	}

	// Start from the version's preset, then overlay any options given as JSON
	var config = RainConfig.preset(version)
	if let json = value("--json") {
		do {
			let base = try JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any] ?? [:]
			let overlay = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] ?? [:]
			let merged = base.merging(overlay) { _, new in new }
			config = try JSONDecoder().decode(RainConfig.self, from: JSONSerialization.data(withJSONObject: merged))
		} catch {
			FileHandle.standardError.write(Data("Could not read --json: \(error)\n".utf8))
			return 1
		}
	}

	do {
		let renderer = try RainRenderer(config: config)
		guard let image = renderer.snapshot(width: size[0], height: size[1], frames: frames) else {
			FileHandle.standardError.write(Data("Rendering failed\n".utf8))
			return 1
		}
		let url = URL(fileURLWithPath: path)
		guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return 1 }
		CGImageDestinationAddImage(destination, image, nil)
		guard CGImageDestinationFinalize(destination) else { return 1 }
		print("Wrote \(url.path)")
		return 0
	} catch {
		FileHandle.standardError.write(Data("Could not start renderer: \(error)\n".utf8))
		return 1
	}
}

if CommandLine.arguments.contains("--snapshot") {
	exit(runSnapshot(arguments: CommandLine.arguments))
} else {
	PreviewApp.main()
}
