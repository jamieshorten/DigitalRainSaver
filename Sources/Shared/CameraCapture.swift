// Digital Rain — a Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// AI-generated counterpart of js/camera.js: feeds the camera into the mirror effect.

import AVFoundation
import CoreVideo
import Foundation
import Metal

/// Streams the default camera into a Metal texture.
///
/// macOS terminates any process that asks for the camera without declaring why in its
/// Info.plist. The system process that hosts screen savers makes no such declaration, so the
/// camera is only ever started when the host app does (the preview app does; the saver cannot).
final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
	static var isAvailableInThisProcess: Bool {
		Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil
	}

	private let session = AVCaptureSession()
	private let queue = DispatchQueue(label: "DigitalRain.camera")
	private let lock = NSLock()
	private var textureCache: CVMetalTextureCache?
	private var latest: CVMetalTexture?
	private var latestAspectRatio: Float = 1

	var texture: MTLTexture? {
		lock.lock()
		defer { lock.unlock() }
		return latest.flatMap(CVMetalTextureGetTexture)
	}

	var aspectRatio: Float {
		lock.lock()
		defer { lock.unlock() }
		return latestAspectRatio
	}

	init?(device: MTLDevice) {
		guard CameraCapture.isAvailableInThisProcess else { return nil }
		super.init()
		guard CVMetalTextureCacheCreate(nil, nil, device, nil, &textureCache) == kCVReturnSuccess else { return nil }

		AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
			guard granted, let self else { return }
			self.queue.async { self.start() }
		}
	}

	deinit {
		let session = session
		queue.async { session.stopRunning() }
	}

	private func start() {
		guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
			NSLog("Digital Rain: camera not initialized")
			return
		}
		let output = AVCaptureVideoDataOutput()
		output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]
		output.alwaysDiscardsLateVideoFrames = true
		output.setSampleBufferDelegate(self, queue: queue)
		guard session.canAddOutput(output) else { return }

		session.beginConfiguration()
		session.sessionPreset = .hd1280x720
		session.addInput(input)
		session.addOutput(output)
		session.commitConfiguration()
		session.startRunning()
	}

	func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
		guard let textureCache, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
		let width = CVPixelBufferGetWidth(pixelBuffer)
		let height = CVPixelBufferGetHeight(pixelBuffer)
		var cvTexture: CVMetalTexture?
		CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pixelBuffer, nil, .bgra8Unorm, width, height, 0, &cvTexture)
		guard let cvTexture else { return }

		lock.lock()
		latest = cvTexture
		latestAspectRatio = Float(width) / Float(max(height, 1))
		lock.unlock()
	}
}
