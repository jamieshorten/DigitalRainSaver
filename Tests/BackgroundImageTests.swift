import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Loading the picture for the image effect.
@Suite struct BackgroundImageTests {
	/// Writes a picture whose left half is red and right half blue, optionally with a note
	/// (as cameras add) saying it should be shown rotated.
	private func writePicture(width: Int, height: Int, orientation: CGImagePropertyOrientation = .up) throws -> URL {
		let context = try #require(CGContext(
			data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
			space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
		))
		context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
		context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
		context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
		context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
		let image = try #require(context.makeImage())

		let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigitalRainTests-\(UUID().uuidString).png")
		let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
		CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary)
		#expect(CGImageDestinationFinalize(destination))
		return url
	}

	/// The color at a point, as fractions of the width and height from the top left.
	private func color(of image: CGImage, x: Double, y: Double) throws -> (red: UInt8, blue: UInt8) {
		let context = try #require(CGContext(
			data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
			space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
		))
		context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
		let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
		let column = Int(x * Double(image.width - 1))
		let row = Int(y * Double(image.height - 1))
		let index = (row * image.width + column) * 4
		return (data[index], data[index + 2])
	}

	@Test func ordinaryPictureLoadsAsItIs() throws {
		let url = try writePicture(width: 200, height: 100)
		defer { try? FileManager.default.removeItem(at: url) }
		let image = try #require(RainRenderer.loadImage(at: url))
		#expect(image.width == 200 && image.height == 100)
		#expect(try color(of: image, x: 0.1, y: 0.5).red > 200)
		#expect(try color(of: image, x: 0.9, y: 0.5).blue > 200)
	}

	/// A photo taken with the camera turned is stored sideways. It used to appear sideways.
	@Test func sidewaysPhotoIsTurnedUpright() throws {
		// "Right" means: rotate a quarter turn clockwise to show it
		let url = try writePicture(width: 200, height: 100, orientation: .right)
		defer { try? FileManager.default.removeItem(at: url) }
		let image = try #require(RainRenderer.loadImage(at: url))
		#expect(image.width == 100 && image.height == 200)
		// What was the left edge is now the top
		#expect(try color(of: image, x: 0.5, y: 0.1).red > 200)
		#expect(try color(of: image, x: 0.5, y: 0.9).blue > 200)
	}

	@Test func hugePictureIsScaledDown() throws {
		let url = try writePicture(width: 9000, height: 300)
		defer { try? FileManager.default.removeItem(at: url) }
		let image = try #require(RainRenderer.loadImage(at: url))
		#expect(image.width == RainRenderer.maxBackgroundLength)
		#expect(image.height == 300 * RainRenderer.maxBackgroundLength / 9000 || image.height == 300 * RainRenderer.maxBackgroundLength / 9000 + 1)
	}

	@Test func somethingThatIsNotAPictureIsRefused() throws {
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigitalRainTests-\(UUID().uuidString).png")
		try Data("not a picture".utf8).write(to: url)
		defer { try? FileManager.default.removeItem(at: url) }
		#expect(RainRenderer.loadImage(at: url) == nil)
		#expect(RainRenderer.loadImage(at: URL(fileURLWithPath: "/nonexistent/picture.png")) == nil)
	}
}
