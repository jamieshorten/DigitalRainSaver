// Digital Rain — a Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// AI-generated counterpart of js/camera.js: feeds the camera into the mirror effect.

@preconcurrency import AVFoundation
import CoreVideo
import Foundation
import Metal
import os

/// Streams the default camera into a Metal texture.
///
/// macOS terminates any process that asks for the camera without declaring why in its
/// Info.plist. The system process that hosts screen savers makes no such declaration, so the
/// camera is only ever started when the host app does (the preview app does; the saver cannot).
///
/// Its state is guarded by a lock (the latest picture) and a queue (everything else), which
/// is what makes it safe to share between threads.
final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
	static var isAvailableInThisProcess: Bool {
		Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil
	}

	/// One picture from the camera.
	struct Frame: @unchecked Sendable {
		let texture: MTLTexture
		let aspectRatio: Float
		/// Owns the pixels behind `texture`. Whoever draws with the texture must hold on to
		/// this until the GPU has finished, or the camera may reuse the memory for a later
		/// picture while it is still being read.
		let backing: CVMetalTexture
	}

	private let session = AVCaptureSession()
	private let queue = DispatchQueue(label: "DigitalRain.camera")
	private let lock = NSLock()
	private var textureCache: CVMetalTextureCache?
	private var latest: Frame?
	// Only touched on `queue`
	private var isConfigured = false
	private var wantsToRun = true

	/// The most recent picture, if the camera has produced one.
	var frame: Frame? {
		lock.withLock { latest }
	}

	init?(device: MTLDevice) {
		guard CameraCapture.isAvailableInThisProcess else { return nil }
		super.init()
		guard CVMetalTextureCacheCreate(nil, nil, device, nil, &textureCache) == kCVReturnSuccess else { return nil }

		AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
			guard granted, let self else { return }
			self.queue.async { self.configure() }
		}
	}

	deinit {
		let session = session
		queue.async { session.stopRunning() }
	}

	/// Turns the camera off while nothing is being drawn, and back on afterwards.
	func setRunning(_ running: Bool) {
		queue.async { [weak self] in
			guard let self else { return }
			self.wantsToRun = running
			self.updateRunning()
		}
	}

	private func updateRunning() {
		guard isConfigured, session.isRunning != wantsToRun else { return }
		if wantsToRun {
			session.startRunning()
		} else {
			session.stopRunning()
		}
	}

	private func configure() {
		guard !isConfigured else { return }
		guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device) else {
			Logger.rain.notice("No camera available")
			return
		}
		let output = AVCaptureVideoDataOutput()
		output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]
		output.alwaysDiscardsLateVideoFrames = true
		output.setSampleBufferDelegate(self, queue: queue)

		// Each step is checked first: AVFoundation raises an exception, which Swift can't
		// catch, when asked for something the camera can't do.
		session.beginConfiguration()
		guard session.canAddInput(input) else {
			session.commitConfiguration()
			Logger.rain.error("The camera can't be used")
			return
		}
		session.addInput(input)
		guard session.canAddOutput(output) else {
			session.removeInput(input)
			session.commitConfiguration()
			Logger.rain.error("The camera can't be used")
			return
		}
		session.addOutput(output)
		// Not every camera offers this size (some virtual cameras don't); any size will do
		if session.canSetSessionPreset(.hd1280x720) {
			session.sessionPreset = .hd1280x720
		}
		session.commitConfiguration()
		isConfigured = true
		updateRunning()
	}

	func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
		guard let textureCache, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
		let width = CVPixelBufferGetWidth(pixelBuffer)
		let height = CVPixelBufferGetHeight(pixelBuffer)
		var cvTexture: CVMetalTexture?
		CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pixelBuffer, nil, .bgra8Unorm, width, height, 0, &cvTexture)
		guard let cvTexture, let texture = CVMetalTextureGetTexture(cvTexture) else { return }

		let frame = Frame(texture: texture, aspectRatio: Float(width) / Float(max(height, 1)), backing: cvTexture)
		lock.withLock { latest = frame }
	}
}
