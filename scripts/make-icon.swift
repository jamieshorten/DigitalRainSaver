// Makes the preview app's icon from a square picture of the rain.
//
//   swift scripts/make-icon.swift rain.png Resources/Preview.xcassets/AppIcon.appiconset
//
// The picture is cut to the rounded square macOS icons use, given a soft edge highlight and a
// shadow, and written at every size the asset catalog wants. `make icon` does all of it.

import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let source = NSImage(contentsOfFile: arguments[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
	FileHandle.standardError.write(Data("usage: make-icon.swift rain.png AppIcon.appiconset\n".utf8))
	exit(1)
}
let output = URL(fileURLWithPath: arguments[2])

func icon(pixels: Int) -> CGImage {
	let size = CGFloat(pixels)
	let context = CGContext(
		data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
		space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
	)!
	context.interpolationQuality = .high
	// Apple's icon grid: an 824-point rounded square in a 1024-point canvas
	let inset = size * 100 / 1024
	let square = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
	let shape = CGPath(roundedRect: square, cornerWidth: size * 185.4 / 1024, cornerHeight: size * 185.4 / 1024, transform: nil)

	context.saveGState()
	context.setShadow(offset: CGSize(width: 0, height: -size * 10 / 1024), blur: size * 20 / 1024, color: CGColor(gray: 0, alpha: 0.35))
	context.addPath(shape)
	context.setFillColor(CGColor(gray: 0, alpha: 1))
	context.fillPath()
	context.restoreGState()

	context.saveGState()
	context.addPath(shape)
	context.clip()
	context.draw(source, in: square)
	// Darker toward the bottom, so the glyphs seem to fall away
	let shade = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.45)] as CFArray, locations: [0.35, 1])!
	context.drawLinearGradient(shade, start: CGPoint(x: 0, y: square.maxY), end: CGPoint(x: 0, y: square.minY), options: [])
	context.restoreGState()

	context.addPath(shape)
	context.setStrokeColor(CGColor(gray: 1, alpha: 0.12))
	context.setLineWidth(max(1, size * 4 / 1024))
	context.strokePath()
	return context.makeImage()!
}

var images: [[String: String]] = []
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
	let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
	let representation = NSBitmapImageRep(cgImage: icon(pixels: points * scale))
	try representation.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
	images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: output.appendingPathComponent("Contents.json"))
