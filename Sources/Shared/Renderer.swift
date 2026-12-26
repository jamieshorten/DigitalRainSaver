// Digital Rain — a Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// This file is an AI-generated conversion of that project's js/regl/*.js render pipeline:
// rainPass, bloomPass, palettePass, stripePass, imagePass and mirrorPass.

import Foundation
import Metal
import MediaAccessibility
import ImageIO
import MetalKit
import os
import QuartzCore
import simd

/// Must match `Uniforms` in Shaders.metal, field for field. Fields are ordered by
/// decreasing alignment so that Swift and Metal agree on the layout without padding.
struct Uniforms {
	var camera = matrix_identity_float4x4
	var transform = matrix_identity_float4x4
	var backgroundColor = SIMD4<Float>(repeating: 0)
	var cursorColor = SIMD4<Float>(repeating: 0)
	var glintColor = SIMD4<Float>(repeating: 0)
	var glyphTransform = SIMD4<Float>(1, 0, 0, 1)
	var clicks: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (.zero, .zero, .zero, .zero, .zero)
	var glyphTextureGridSize = SIMD2<Float>(1, 1)
	var glyphMSDFSize = SIMD2<Float>(1, 1)
	var glintMSDFSize = SIMD2<Float>(1, 1)
	var slantVec = SIMD2<Float>(1, 0)
	var screenSize = SIMD2<Float>(1, 1)
	var quadSize = SIMD2<Float>(1, 1)
	var time: Float = 0
	var tick: Float = 0
	var animationSpeed: Float = 0
	var fallSpeed: Float = 0
	var forwardSpeed: Float = 0
	var cycleSpeed: Float = 0
	var cycleFrameSkip: Float = 0
	var numColumns: Float = 0
	var numRows: Float = 0
	var glyphHeightToWidth: Float = 0
	var glyphVerticalSpacing: Float = 0
	var glyphSequenceLength: Float = 0
	var glyphEdgeCrop: Float = 0
	var baseContrast: Float = 0
	var baseBrightness: Float = 0
	var glintContrast: Float = 0
	var glintBrightness: Float = 0
	var brightnessOverride: Float = 0
	var brightnessThreshold: Float = 0
	var brightnessDecay: Float = 0
	var raindropLength: Float = 0
	var slantScale: Float = 0
	var density: Float = 0
	var rippleScale: Float = 0
	var rippleSpeed: Float = 0
	var rippleThickness: Float = 0
	var bloomStrength: Float = 0
	var highPassThreshold: Float = 0
	var ditherMagnitude: Float = 0
	var cursorIntensity: Float = 0
	var glintIntensity: Float = 0
	var msdfPxRange: Float = 4
	var aspectRatio: Float = 1
	var cameraAspectRatio: Float = 1
	var rippleType: Int32 = -1
	var numQuadColumns: Int32 = 1
	var numQuadRows: Int32 = 1
	var isFirstFrame: Int32 = 0
	var hasBaseTexture: Int32 = 0
	var hasGlintTexture: Int32 = 0
	var isPolar: Int32 = 0
	var showDebugView: Int32 = 0
	var volumetric: Int32 = 0
	var isolateCursor: Int32 = 0
	var isolateGlint: Int32 = 0
	var loops: Int32 = 0
	var skipIntro: Int32 = 0
	var hasThunder: Int32 = 0
}

/// Must match `CRTParams` in Shaders.metal.
struct CRTParams {
	var outputSize = SIMD2<Float>(1, 1)
	var intensity: Float = 0
	var curvature: Float = 0
	var scanlines: Float = 0
	var scanlineCount: Float = 0
	var mask: Float = 0
	var aberration: Float = 0
	var vignette: Float = 0
	var flicker: Float = 0
	var time: Float = 0
}

enum RendererError: Error {
	case noDevice
	case noCommandQueue
	case noShaderLibrary(Error)
	/// Metal could not make something the renderer can't work without
	case resourceCreationFailed
}

/// Draws the rain. Like the views it draws for, it is only used on the main thread.
@MainActor
final class RainRenderer: NSObject, MTKViewDelegate {
	let device: MTLDevice

	/// Changing the configuration takes effect on the next frame.
	/// Values the renderer can't handle are brought into range: see `RainConfig.sanitized()`.
	var config: RainConfig {
		didSet {
			config = config.sanitized()
			if config != oldValue {
				configDirty = true
			}
		}
	}

	/// The shaders and textures that could not be built or found. Always empty when all is
	/// well; anything here means part of the picture is missing.
	private(set) var resourceFailures: [String] = []

	private let queue: MTLCommandQueue
	private let library: MTLLibrary
	private let resourceBundle: Bundle
	private let linearSampler: MTLSamplerState
	private let nearestSampler: MTLSamplerState
	private let blackTexture: MTLTexture
	private var pipelines: [PipelineKey: MTLRenderPipelineState?] = [:]

	private struct PipelineKey: Hashable, CustomStringConvertible {
		var vertex: String
		var fragment: String
		var format: MTLPixelFormat
		var additive: Bool

		var description: String { "\(vertex)/\(fragment)/\(format.rawValue)/\(additive)" }
	}

	// Resources derived from the configuration
	private var configDirty = true

	/// The longer side, in millimetres, of the display this rain is shown on (or stands
	/// for, when it is drawn small). Used when glyphs are to be the same size on every display.
	var displayLength: Double? {
		didSet {
			if displayLength != oldValue {
				configDirty = true
			}
		}
	}
	private var appliedConfig: RainConfig?
	private var imageCache: [String: MTLTexture] = [:]
	private var glyphMSDF: MTLTexture
	private var glintMSDF: MTLTexture
	private var baseTexture: MTLTexture
	private var glintTexture: MTLTexture
	private var paletteTexture: MTLTexture
	private var stripeTexture: MTLTexture
	private var appliedStripes: [RainColor] = []
	private var backgroundTexture: MTLTexture
	private var camera: CameraCapture?
	private var cameraAspectRatio: Float = 1
	private var isActive = true
	private var reducesFlashing = RainRenderer.isFlashingReduced
	private let observers = NotificationObservers()

	// The simulation's state. These "compute" textures hold the properties of the cells in the
	// grid, and take turns being the source and destination of a "compute" shader. They are
	// much smaller than the screen: one pixel per glyph.
	private var gridColumns = 0
	private var gridRows = 0
	private var introState: [MTLTexture] = []
	private var raindropState: [MTLTexture] = []
	private var symbolState: [MTLTexture] = []
	private var effectState: MTLTexture?
	private var needsSimulationReset = true
	private var tick = 1
	private var startTime: Double = 0
	private var lastRenderTime = Double.nan
	private var currentTime: Float = 0
	private var clicks = [SIMD4<Float>](repeating: SIMD4<Float>(0, 0, -1e9, 0), count: 5)
	private var clickIndex = 0

	// Screen-sized render targets
	private var targetWidth = 0
	private var targetHeight = 0
	private var targetFormat = MTLPixelFormat.invalid
	private var targetBloomSize = -1.0
	private var rainOutput: MTLTexture?
	private var bloomOutput: MTLTexture?
	private var effectOutput: MTLTexture?
	private var highPassPyramid: [MTLTexture] = []
	private var hBlurPyramid: [MTLTexture] = []
	private var vBlurPyramid: [MTLTexture] = []

	private static let pyramidHeight = 5
	private static let paletteSize = 2048
	private static let simulationFPS = 60
	private static let timeWrapInterval: Double = 4 * 60 * 60

	init(config: RainConfig, device: MTLDevice? = nil) throws {
		guard let device = device ?? MTLCreateSystemDefaultDevice() else { throw RendererError.noDevice }
		guard let queue = device.makeCommandQueue() else { throw RendererError.noCommandQueue }
		let bundle = Bundle(for: RainRenderer.self)
		let library: MTLLibrary
		do {
			library = try device.makeDefaultLibrary(bundle: bundle)
		} catch {
			throw RendererError.noShaderLibrary(error)
		}

		self.device = device
		self.queue = queue
		self.library = library
		self.resourceBundle = bundle
		self.config = config.sanitized()

		let samplerDescriptor = MTLSamplerDescriptor()
		samplerDescriptor.sAddressMode = .clampToEdge
		samplerDescriptor.tAddressMode = .clampToEdge
		samplerDescriptor.minFilter = .linear
		samplerDescriptor.magFilter = .linear
		let linearSampler = device.makeSamplerState(descriptor: samplerDescriptor)
		samplerDescriptor.minFilter = .nearest
		samplerDescriptor.magFilter = .nearest
		guard let linearSampler, let nearestSampler = device.makeSamplerState(descriptor: samplerDescriptor),
			let blackTexture = Self.makeTexture(device: device, rgba: [0, 0, 0, 255], width: 1, height: 1)
		else { throw RendererError.resourceCreationFailed }
		self.linearSampler = linearSampler
		self.nearestSampler = nearestSampler
		self.blackTexture = blackTexture
		glyphMSDF = blackTexture
		glintMSDF = blackTexture
		baseTexture = blackTexture
		glintTexture = blackTexture
		paletteTexture = blackTexture
		stripeTexture = blackTexture
		backgroundTexture = blackTexture

		super.init()

		// Follow the accessibility settings as they change
		let update: @MainActor () -> Void = { [weak self] in
			self?.reducesFlashing = RainRenderer.isFlashingReduced
		}
		observers.add(NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, from: NSWorkspace.shared.notificationCenter, handler: update)
		observers.add(kMADimFlashingLightsChangedNotification as Notification.Name, handler: update)
	}

	/// Whether the person has asked macOS for less motion or dimmer flashing lights. The
	/// thunder effect, which flashes much of the screen, is left out while they have.
	static var isFlashingReduced: Bool {
		NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || MADimFlashingLightsEnabled()
	}

	// MARK: - Public API

	/// Restarts the simulation from the beginning (which replays the intro, if it is enabled).
	func restart() {
		needsSimulationReset = true
	}

	/// Tells the renderer whether its picture is being shown. While it isn't, the camera is
	/// switched off.
	func setActive(_ active: Bool) {
		guard active != isActive else { return }
		isActive = active
		camera?.setRunning(active)
	}

	/// Frees the screen-sized textures, which are by far the largest thing the renderer
	/// holds (well over 100 MB on a large display). They are made again when next needed.
	func releaseRenderTargets() {
		targetWidth = 0
		targetHeight = 0
		targetFormat = .invalid
		targetBloomSize = -1
		rainOutput = nil
		bloomOutput = nil
		effectOutput = nil
		highPassPyramid = []
		hBlurPyramid = []
		vBlurPyramid = []
	}

	/// Registers a click for the mirror effect. Coordinates are 0...1, origin at the bottom left.
	func addClick(x: Float, y: Float) {
		let now = Float(CACurrentMediaTime() - startTime)
		clicks[clickIndex] = SIMD4<Float>(x, y, now, 0)
		clickIndex = (clickIndex + 1) % clicks.count
	}

	func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

	func draw(in view: MTKView) {
		let drawableSize = view.drawableSize
		guard drawableSize.width >= 1, drawableSize.height >= 1 else { return }
		let width = Self.targetLength(Double(drawableSize.width) * config.resolution)
		let height = Self.targetLength(Double(drawableSize.height) * config.resolution)
		guard let commandBuffer = queue.makeCommandBuffer() else { return }

		// When the frame rate is limited, the simulation still advances but nothing new is shown.
		var drawable: CAMetalDrawable?
		let drew = encodeFrame(commandBuffer, width: width, height: height, now: CACurrentMediaTime()) {
			guard let descriptor = view.currentRenderPassDescriptor, let current = view.currentDrawable else { return nil }
			descriptor.colorAttachments[0].loadAction = .dontCare
			drawable = current
			return (descriptor, view.colorPixelFormat)
		}
		if drew, let drawable {
			commandBuffer.present(drawable)
		}
		commandBuffer.commit()
	}

	/// Runs the simulation for a number of frames without a view, and returns the last one.
	/// Used by the preview app's `--snapshot` mode to check the output.
	func snapshot(width: Int, height: Int, frames: Int) -> CGImage? {
		let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
		descriptor.usage = [.renderTarget, .shaderRead]
		descriptor.storageMode = .shared
		guard let readable = device.makeTexture(descriptor: descriptor) else { return nil }

		needsSimulationReset = true
		for frame in 0..<max(1, frames) {
			autoreleasepool {
				guard let commandBuffer = queue.makeCommandBuffer() else { return }
				// Only the last frame is looked at, so only the last frame is drawn
				let isLast = frame == max(1, frames) - 1
				_ = encodeFrame(commandBuffer, width: width, height: height, now: Double(frame) / Double(Self.simulationFPS), forceRender: true) {
					isLast ? Self.destination(readable) : nil
				}
				commandBuffer.commit()
				commandBuffer.waitUntilCompleted()
			}
		}

		var pixels = [UInt8](repeating: 0, count: width * height * 4)
		readable.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
		let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
		guard let provider = CGDataProvider(data: Data(pixels) as CFData), let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
		return CGImage(
			width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
			space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo), provider: provider,
			decode: nil, shouldInterpolate: false, intent: .defaultIntent
		)
	}

	/// Renders frames as fast as they will go into a target the size of a display, and
	/// reports how long the GPU spent on each, in milliseconds. The resolution setting applies,
	/// as it does when drawing to a view.
	func benchmark(width: Int, height: Int, frames: Int, warmUp: Int = 30) -> Double? {
		let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
		descriptor.usage = [.renderTarget]
		descriptor.storageMode = .private
		guard let target = device.makeTexture(descriptor: descriptor) else { return nil }
		let renderWidth = Self.targetLength(Double(width) * config.resolution)
		let renderHeight = Self.targetLength(Double(height) * config.resolution)

		needsSimulationReset = true
		var total = 0.0
		var counted = 0
		for frame in 0..<(warmUp + frames) {
			autoreleasepool {
				guard let commandBuffer = queue.makeCommandBuffer() else { return }
				_ = encodeFrame(commandBuffer, width: renderWidth, height: renderHeight, now: Double(frame) / Double(Self.simulationFPS), forceRender: true) {
					Self.destination(target)
				}
				commandBuffer.commit()
				commandBuffer.waitUntilCompleted()
				if frame >= warmUp {
					total += commandBuffer.gpuEndTime - commandBuffer.gpuStartTime
					counted += 1
				}
			}
		}
		return counted > 0 ? total / Double(counted) * 1000 : nil
	}

	/// The last step: scales the finished picture to the screen, through the CRT pass if it is on.
	/// A destination that draws to a texture rather than the screen.
	private static func destination(_ texture: MTLTexture) -> Destination {
		let pass = MTLRenderPassDescriptor()
		pass.colorAttachments[0].texture = texture
		pass.colorAttachments[0].loadAction = .dontCare
		pass.colorAttachments[0].storeAction = .store
		return (pass, texture.pixelFormat)
	}

	private var isCRTEnabled: Bool {
		config.crt.enabled && config.crt.intensity > 0
	}

	private func present(_ commandBuffer: MTLCommandBuffer, _ source: MTLTexture, to destination: Destination) {
		let crt = config.crt
		let useCRT = isCRTEnabled
		guard let target = destination.descriptor.colorAttachments[0].texture,
			let pipeline = pipeline(useCRT ? "crtFragment" : "copyFragment", format: destination.format),
			let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: destination.descriptor)
		else { return }

		encoder.setRenderPipelineState(pipeline)
		if useCRT {
			var params = CRTParams()
			params.outputSize = SIMD2<Float>(Float(target.width), Float(target.height))
			params.intensity = Float(crt.intensity)
			params.curvature = Float(crt.curvature)
			params.scanlines = Float(crt.scanlines)
			params.scanlineCount = Float(crt.scanlineCount)
			params.mask = Float(crt.mask)
			params.aberration = Float(crt.aberration)
			params.vignette = Float(crt.vignette)
			params.flicker = Float(crt.flicker)
			params.time = currentTime
			encoder.setFragmentBytes(&params, length: MemoryLayout<CRTParams>.stride, index: 1)
		}
		encoder.setFragmentTexture(source, index: 0)
		encoder.setFragmentSamplerState(linearSampler, index: 0)
		encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
		encoder.endEncoding()
	}

	// MARK: - Frame

	/// Where a finished frame goes: a render pass on the screen (or on a texture standing in
	/// for it) and the pixel format of what that pass draws to.
	private typealias Destination = (descriptor: MTLRenderPassDescriptor, format: MTLPixelFormat)

	/// Advances the simulation one tick and, if a new frame is due, renders it.
	///
	/// `destination` is only asked for once a frame is due, so that a view isn't asked for a
	/// drawable it won't use. Returns whether anything was drawn there.
	private func encodeFrame(
		_ commandBuffer: MTLCommandBuffer, width: Int, height: Int, now: Double, forceRender: Bool = false,
		destination makeDestination: () -> Destination?
	) -> Bool {
		if configDirty {
			applyConfig()
		}
		ensureTargets(width: width, height: height)
		if needsSimulationReset {
			resetSimulation(commandBuffer, now: now)
		}
		guard let effectState, let rainOutput, introState.count == 2 else { return false }

		// The original's frame limiter: the simulation runs every tick, rendering is throttled.
		let frameInterval = 1 / max(config.fps, 1)
		if lastRenderTime.isNaN {
			lastRenderTime = now
		}
		let shouldRender = forceRender || config.fps >= Double(Self.simulationFPS) || now - lastRenderTime >= frameInterval
		if shouldRender {
			// Catch up in whole intervals. (The original loops here; this can't spin.)
			let intervals = ((now - lastRenderTime) / frameInterval).rounded(.down)
			if intervals >= 1 {
				lastRenderTime += intervals * frameInterval
			}
		}

		// Shader time is a 32-bit float, which gets coarser as it grows: after a day and a half
		// the rain would visibly stutter. Wind the clock back every few hours instead. The rain
		// rearranges itself for a moment when that happens, but never stops.
		if now - startTime > Self.timeWrapInterval {
			startTime += Self.timeWrapInterval
			for index in clicks.indices {
				clicks[index].z -= Float(Self.timeWrapInterval)
			}
		}

		var uniforms = makeUniforms(width: width, height: height, now: now)
		currentTime = uniforms.time
		let stateFormat = MTLPixelFormat.rgba16Float
		let front = tick % 2
		let back = (tick + 1) % 2

		// Compute passes
		if let p = pipeline("introFragment", format: stateFormat) {
			fullscreenPass(commandBuffer, target: introState[front], pipeline: p, textures: [], uniforms: &uniforms)
		}
		if let p = pipeline("raindropFragment", format: stateFormat) {
			fullscreenPass(commandBuffer, target: raindropState[front], pipeline: p, textures: [raindropState[back], introState[front]], uniforms: &uniforms)
		}
		if let p = pipeline("symbolFragment", format: stateFormat) {
			fullscreenPass(commandBuffer, target: symbolState[front], pipeline: p, textures: [symbolState[back], raindropState[front]], uniforms: &uniforms)
		}
		if let p = pipeline("effectFragment", format: stateFormat) {
			fullscreenPass(commandBuffer, target: effectState, pipeline: p, textures: [], uniforms: &uniforms)
		}
		tick += 1

		guard shouldRender, let destination = makeDestination() else { return false }

		// Rain: glyphs are drawn additively into a black frame
		if let p = pipeline("rainFragment", format: targetFormat, vertex: "rainVertex", additive: true) {
			let descriptor = MTLRenderPassDescriptor()
			descriptor.colorAttachments[0].texture = rainOutput
			descriptor.colorAttachments[0].loadAction = .clear
			descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
			descriptor.colorAttachments[0].storeAction = .store
			if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) {
				let states = [raindropState[front], symbolState[front], effectState]
				encoder.setRenderPipelineState(p)
				encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
				encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
				encoder.setVertexTextures(states, range: 0..<3)
				encoder.setFragmentTextures(states + [glyphMSDF, glintMSDF, baseTexture, glintTexture], range: 0..<7)
				encoder.setFragmentSamplerState(linearSampler, index: 0)
				encoder.setFragmentSamplerState(nearestSampler, index: 1)
				let numQuads = Int(uniforms.numQuadColumns) * Int(uniforms.numQuadRows)
				encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: numQuads * 6)
				encoder.endEncoding()
			}
		}

		// Bloom
		var bloom = blackTexture
		if isBloomEnabled, let bloomOutput, highPassPyramid.count == Self.pyramidHeight,
			let highPass = pipeline("highPassFragment", format: targetFormat),
			let blur = pipeline("blurFragment", format: targetFormat),
			let combine = pipeline("combineFragment", format: targetFormat)
		{
			for i in 0..<Self.pyramidHeight {
				let source = i == 0 ? rainOutput : highPassPyramid[i - 1]
				fullscreenPass(commandBuffer, target: highPassPyramid[i], pipeline: highPass, textures: [source], uniforms: &uniforms)
				fullscreenPass(commandBuffer, target: hBlurPyramid[i], pipeline: blur, textures: [highPassPyramid[i]], uniforms: &uniforms, blurDirection: SIMD2<Float>(1, 0))
				fullscreenPass(commandBuffer, target: vBlurPyramid[i], pipeline: blur, textures: [hBlurPyramid[i]], uniforms: &uniforms, blurDirection: SIMD2<Float>(0, 1))
			}
			fullscreenPass(commandBuffer, target: bloomOutput, pipeline: combine, textures: vBlurPyramid, uniforms: &uniforms)
			bloom = bloomOutput
		}

		// Color
		let fragment: String
		let extraTexture: MTLTexture
		switch config.effect {
		case .none:
			present(commandBuffer, rainOutput, to: destination)
			return true
		case .palette:
			fragment = "paletteFragment"
			extraTexture = paletteTexture
		case .pride, .transPride, .customStripes:
			fragment = "stripeFragment"
			extraTexture = stripeTexture
		case .image:
			fragment = "imageFragment"
			extraTexture = backgroundTexture
		case .mirror:
			fragment = "mirrorFragment"
			if let frame = camera?.frame {
				extraTexture = frame.texture
				cameraAspectRatio = frame.aspectRatio
				// Keep the camera's picture alive until the GPU has finished reading it
				commandBuffer.addCompletedHandler { _ in _ = frame }
			} else {
				extraTexture = blackTexture
			}
		}
		let textures = [rainOutput, bloom, extraTexture]

		// When the picture is already the size of the screen and nothing is done to it
		// afterwards, color it straight onto the screen. Otherwise it is colored into a
		// texture, which is then scaled (and given the CRT effect) on its way to the screen.
		// Going direct saves a pass over every pixel and a texture the size of the screen. On a
		// 6K picture it measured at about a sixth less GPU time per frame.
		if !isCRTEnabled, let target = destination.descriptor.colorAttachments[0].texture,
			target.width == width, target.height == height,
			let direct = pipeline(fragment, format: destination.format)
		{
			effectOutput = nil
			fullscreenPass(commandBuffer, descriptor: destination.descriptor, pipeline: direct, textures: textures, uniforms: &uniforms)
			return true
		}

		if effectOutput == nil {
			effectOutput = makeTarget(width: width, height: height, format: targetFormat)
		}
		guard let effectOutput, let p = pipeline(fragment, format: targetFormat) else {
			present(commandBuffer, rainOutput, to: destination)
			return true
		}
		fullscreenPass(commandBuffer, target: effectOutput, pipeline: p, textures: textures, uniforms: &uniforms)
		present(commandBuffer, effectOutput, to: destination)
		return true
	}

	private func fullscreenPass(
		_ commandBuffer: MTLCommandBuffer, target: MTLTexture, pipeline: MTLRenderPipelineState,
		textures: [MTLTexture], uniforms: UnsafePointer<Uniforms>?, blurDirection: SIMD2<Float>? = nil
	) {
		let descriptor = MTLRenderPassDescriptor()
		descriptor.colorAttachments[0].texture = target
		descriptor.colorAttachments[0].loadAction = .dontCare
		descriptor.colorAttachments[0].storeAction = .store
		fullscreenPass(commandBuffer, descriptor: descriptor, pipeline: pipeline, textures: textures, uniforms: uniforms, blurDirection: blurDirection)
	}

	private func fullscreenPass(
		_ commandBuffer: MTLCommandBuffer, descriptor: MTLRenderPassDescriptor, pipeline: MTLRenderPipelineState,
		textures: [MTLTexture], uniforms: UnsafePointer<Uniforms>?, blurDirection: SIMD2<Float>? = nil
	) {
		guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
		encoder.setRenderPipelineState(pipeline)
		if let uniforms {
			encoder.setFragmentBytes(uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
		}
		if var blurDirection {
			encoder.setFragmentBytes(&blurDirection, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
		}
		if !textures.isEmpty {
			encoder.setFragmentTextures(textures, range: 0..<textures.count)
		}
		encoder.setFragmentSamplerState(linearSampler, index: 0)
		encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
		encoder.endEncoding()
	}

	private func makeUniforms(width: Int, height: Int, now: Double) -> Uniforms {
		let c = config
		var u = Uniforms()
		let aspectRatio = Float(width) / Float(height)

		// Camera and transform math for the volumetric mode
		let isometric = c.volumetric && c.isometric
		if isometric {
			u.transform = Matrix.rotationX(.pi / 8) * Matrix.rotationY(.pi / 4) * Matrix.translation(0, 0, -1) * Matrix.scale(1, 1, 2)
			if aspectRatio > 1 {
				u.camera = Matrix.orthographic(left: -1.5 * aspectRatio, right: 1.5 * aspectRatio, bottom: -1.5, top: 1.5, near: -1000, far: 1000)
			} else {
				u.camera = Matrix.orthographic(left: -1.5, right: 1.5, bottom: -1.5 / aspectRatio, top: 1.5 / aspectRatio, near: -1000, far: 1000)
			}
		} else {
			u.transform = Matrix.translation(0, 0, -1)
			u.camera = Matrix.perspective(fovY: .pi / 2, aspect: aspectRatio, near: 0.0001, far: 1000)
		}

		func rgb(_ color: RainColor) -> SIMD4<Float> {
			SIMD4<Float>(Float(color.r), Float(color.g), Float(color.b), 1)
		}
		u.backgroundColor = rgb(c.backgroundColor)
		u.cursorColor = rgb(c.cursorColor)
		u.glintColor = rgb(c.glintColor)

		let flip: Float = c.glyphFlip ? -1 : 1
		let rotation = Float(c.glyphRotation * .pi / 180)
		u.glyphTransform = SIMD4<Float>(flip * cos(rotation), sin(rotation), -flip * sin(rotation), cos(rotation))
		u.clicks = (clicks[0], clicks[1], clicks[2], clicks[3], clicks[4])

		let grid = c.font.glyphTextureGridSize
		u.glyphTextureGridSize = SIMD2<Float>(Float(grid.columns), Float(grid.rows))
		u.glyphMSDFSize = SIMD2<Float>(Float(glyphMSDF.width), Float(glyphMSDF.height))
		u.glintMSDFSize = SIMD2<Float>(Float(glintMSDF.width), Float(glintMSDF.height))

		let slant = c.slant * .pi / 180
		u.slantVec = SIMD2<Float>(Float(cos(slant)), Float(sin(slant)))
		u.slantScale = Float(1 / (abs(sin(2 * slant)) * (2.0.squareRoot() - 1) + 1))
		u.screenSize = aspectRatio > 1 ? SIMD2<Float>(1, aspectRatio) : SIMD2<Float>(1 / aspectRatio, 1)

		// The volumetric mode requires a grid of quads, rather than a single quad
		let numQuadColumns = c.volumetric ? gridColumns : 1
		let numQuadRows = c.volumetric ? gridRows : 1
		u.numQuadColumns = Int32(numQuadColumns)
		u.numQuadRows = Int32(numQuadRows)
		u.quadSize = SIMD2<Float>(1 / Float(numQuadColumns), 1 / Float(numQuadRows))

		u.time = Float(now - startTime)
		// Only used to decide which frames glyphs cycle on, so the remainder is enough, and
		// unlike the tick itself it never grows past what a float can hold.
		u.tick = Float(tick % max(1, c.cycleFrameSkip))
		u.isFirstFrame = tick <= 1 ? 1 : 0
		u.animationSpeed = Float(c.animationSpeed)
		u.fallSpeed = Float(c.fallSpeed)
		u.forwardSpeed = Float(c.forwardSpeed)
		u.cycleSpeed = Float(c.cycleSpeed)
		u.cycleFrameSkip = Float(max(1, c.cycleFrameSkip))
		u.numColumns = Float(gridColumns)
		u.numRows = Float(gridRows)
		u.glyphHeightToWidth = Float(c.glyphHeightToWidth)
		u.glyphVerticalSpacing = Float(c.glyphVerticalSpacing)
		u.glyphSequenceLength = Float(c.font.glyphSequenceLength)
		u.glyphEdgeCrop = Float(c.glyphEdgeCrop)
		u.baseContrast = Float(c.baseContrast)
		u.baseBrightness = Float(c.baseBrightness)
		u.glintContrast = Float(c.glintContrast)
		u.glintBrightness = Float(c.glintBrightness)
		u.brightnessOverride = Float(c.brightnessOverride)
		u.brightnessThreshold = Float(c.brightnessThreshold)
		u.brightnessDecay = Float(c.brightnessDecay)
		u.raindropLength = Float(c.raindropLength)
		u.density = Float(effectiveDensity(c))
		u.rippleScale = Float(c.rippleScale)
		u.rippleSpeed = Float(c.rippleSpeed)
		u.rippleThickness = Float(c.rippleThickness)
		u.bloomStrength = Float(c.bloomStrength)
		u.highPassThreshold = Float(c.highPassThreshold)
		u.ditherMagnitude = Float(c.ditherMagnitude)
		u.cursorIntensity = Float(c.cursorIntensity)
		u.glintIntensity = Float(c.glintIntensity)
		u.msdfPxRange = 4
		u.aspectRatio = aspectRatio
		u.cameraAspectRatio = cameraAspectRatio
		u.rippleType = c.rippleType.shaderValue
		u.hasBaseTexture = c.baseTexture != .none ? 1 : 0
		u.hasGlintTexture = c.glintTexture != .none ? 1 : 0
		u.isPolar = c.isPolar ? 1 : 0
		u.showDebugView = c.effect == .none ? 1 : 0
		u.volumetric = c.volumetric ? 1 : 0
		u.isolateCursor = c.isolateCursor ? 1 : 0
		u.isolateGlint = c.isolateGlint ? 1 : 0
		u.loops = c.loops ? 1 : 0
		u.skipIntro = c.skipIntro ? 1 : 0
		u.hasThunder = c.hasThunder && !reducesFlashing ? 1 : 0
		return u
	}

	// MARK: - Resources

	/// The volumetric mode multiplies the number of columns to reach the desired density,
	/// and then overlaps them.
	private func effectiveDensity(_ c: RainConfig) -> Double {
		c.volumetric && c.effect != .none ? max(c.density, 0) : 1
	}

	private func applyConfig() {
		configDirty = false
		let c = config
		let old = appliedConfig
		appliedConfig = c

		let rows = c.columns(displayLength: displayLength)
		let columns = Int((Double(rows) * effectiveDensity(c)).rounded(.down)).clamped(to: 1...4096)
		if columns != gridColumns || rows != gridRows {
			gridColumns = columns
			gridRows = rows
			introState = (0..<2).compactMap { _ in makeTarget(width: columns, height: 1, format: .rgba16Float) }
			raindropState = (0..<2).compactMap { _ in makeTarget(width: columns, height: rows, format: .rgba16Float) }
			symbolState = (0..<2).compactMap { _ in makeTarget(width: columns, height: rows, format: .rgba16Float) }
			effectState = makeTarget(width: columns, height: rows, format: .rgba16Float)
			needsSimulationReset = true
		}
		if old == nil || old?.skipIntro != c.skipIntro || old?.loops != c.loops || old?.volumetric != c.volumetric {
			needsSimulationReset = true
		}

		// We render the code using MSDFs: https://github.com/Chlumsky/msdfgen
		glyphMSDF = image(named: c.font.glyphMSDF)
		glintMSDF = image(named: c.font.glintMSDF)
		baseTexture = image(named: c.baseTexture.resourceName)
		glintTexture = image(named: c.glintTexture.resourceName)

		if old?.palette != c.palette {
			paletteTexture = makePalette(c.palette)
		}

		let stripes: [RainColor]
		switch c.effect {
		case .pride: stripes = RainConfig.prideStripes
		case .customStripes: stripes = c.stripeColors.isEmpty ? RainConfig.transPrideStripes : c.stripeColors.map(\.color)
		default: stripes = RainConfig.transPrideStripes
		}
		if stripes != appliedStripes {
			appliedStripes = stripes
			stripeTexture = Self.makeTexture(device: device, colors: stripes) ?? blackTexture
		}

		if c.effect == .image, old?.effect != .image || old?.backgroundImagePath != c.backgroundImagePath {
			backgroundTexture = loadBackground(path: c.backgroundImagePath)
		}

		if c.useCamera && c.effect == .mirror {
			if camera == nil {
				camera = CameraCapture(device: device)
				camera?.setRunning(isActive)
			}
		} else {
			camera = nil
		}
	}

	private func image(named name: String?) -> MTLTexture {
		guard let name else { return blackTexture }
		if let cached = imageCache[name] {
			return cached
		}
		var texture = blackTexture
		if let url = resourceBundle.url(forResource: name, withExtension: "png"), let loaded = loadTexture(url: url) {
			texture = loaded
		} else {
			Logger.rain.error("Missing texture \(name, privacy: .public)")
			resourceFailures.append("texture \(name)")
		}
		imageCache[name] = texture
		return texture
	}

	private func loadTexture(url: URL) -> MTLTexture? {
		// The original draws straight to an sRGB canvas with no color management, so textures
		// are loaded as raw values rather than being converted to linear light.
		let options: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: false]
		do {
			return try MTKTextureLoader(device: device).newTexture(URL: url, options: options)
		} catch {
			Logger.rain.error("Could not load \(url.lastPathComponent, privacy: .public): \(error)")
			return nil
		}
	}

	/// The longest side a background image is loaded at. Larger pictures are scaled down:
	/// there is nothing to gain from more detail than a display has, and Metal refuses
	/// textures beyond a certain size outright.
	nonisolated static let maxBackgroundLength = 4096

	/// Reads a picture the way a person expects to see it: turned the right way up (cameras
	/// often store photos sideways, with a note saying how to rotate them) and no larger
	/// than is useful.
	nonisolated static func loadImage(at url: URL, maxLength: Int = maxBackgroundLength) -> CGImage? {
		guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
		let options: [CFString: Any] = [
			kCGImageSourceCreateThumbnailFromImageAlways: true,
			kCGImageSourceCreateThumbnailWithTransform: true,
			kCGImageSourceThumbnailMaxPixelSize: maxLength,
			kCGImageSourceShouldCacheImmediately: true,
		]
		return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
	}

	/// Copies a picture into a texture. The picture is drawn into a bitmap of a known layout
	/// first, since pictures come in many layouts and the texture needs exactly one.
	private func makeTexture(image: CGImage) -> MTLTexture? {
		let width = image.width
		let height = image.height
		var pixels = [UInt8](repeating: 0, count: width * height * 4)
		let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
			guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
				data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
				space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
			) else { return false }
			context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
			return true
		}
		return drawn ? Self.makeTexture(device: device, rgba: pixels, width: width, height: height) : nil
	}

	private func loadBackground(path: String?) -> MTLTexture {
		if let path {
			if let image = Self.loadImage(at: URL(fileURLWithPath: path)), let texture = makeTexture(image: image) {
				return texture
			}
			Logger.rain.error("Could not load the background image \(URL(fileURLWithPath: path).lastPathComponent, privacy: .public)")
		}
		// No image chosen: a generated color wash stands in for the original's default picture.
		let size = 256
		var pixels = [UInt8](repeating: 255, count: size * size * 4)
		for y in 0..<size {
			for x in 0..<size {
				let u = Double(x) / Double(size - 1)
				let v = Double(y) / Double(size - 1)
				let color = RainColor.hsl((0.55 + 0.45 * u + 0.15 * v).truncatingRemainder(dividingBy: 1), 0.75, 0.35 + 0.3 * (1 - v))
				let i = (y * size + x) * 4
				pixels[i] = UInt8((color.r * 255).clamped(to: 0...255))
				pixels[i + 1] = UInt8((color.g * 255).clamped(to: 0...255))
				pixels[i + 2] = UInt8((color.b * 255).clamped(to: 0...255))
			}
		}
		return Self.makeTexture(device: device, rgba: pixels, width: size, height: size) ?? blackTexture
	}

	private func makePalette(_ stops: [PaletteStop]) -> MTLTexture {
		Self.makeTexture(device: device, colors: Self.paletteColors(stops, size: Self.paletteSize)) ?? blackTexture
	}

	/// Port of makePalette in palettePass.js: the color sequence becomes a 1D gradient that
	/// glyph brightness is mapped to. Returns `size` colors, or none if there are no stops.
	nonisolated static func paletteColors(_ stops: [PaletteStop], size: Int) -> [RainColor] {
		guard size > 0 else { return [] }
		struct Entry {
			var rgb: RainColor
			var index: Int
		}
		// Sort the gradient, capping the ends
		var entries = stops.sorted { $0.at < $1.at }.map {
			Entry(rgb: $0.color, index: Int(($0.at.clamped(to: 0...1, fallback: 0) * Double(size - 1)).rounded(.down)))
		}
		guard let first = entries.first, let last = entries.last else { return [] }
		entries.insert(Entry(rgb: first.rgb, index: 0), at: 0)
		entries.append(Entry(rgb: last.rgb, index: size - 1))

		// Interpolate between the sorted entries to generate the palette texture data
		var colors = [RainColor](repeating: .black, count: size)
		for (i, entry) in entries.enumerated() {
			colors[entry.index] = entry.rgb
			if i + 1 < entries.count {
				let next = entries[i + 1]
				let diff = next.index - entry.index
				for j in 0..<max(diff, 0) {
					let ratio = Double(j) / Double(diff)
					colors[entry.index + j] = RainColor(
						entry.rgb.r * (1 - ratio) + next.rgb.r * ratio,
						entry.rgb.g * (1 - ratio) + next.rgb.g * ratio,
						entry.rgb.b * (1 - ratio) + next.rgb.b * ratio
					)
				}
			}
		}
		return colors
	}

	private static func makeTexture(device: MTLDevice, colors: [RainColor]) -> MTLTexture? {
		let colors = colors.isEmpty ? [RainColor.black] : colors
		var pixels = [UInt8]()
		pixels.reserveCapacity(colors.count * 4)
		for color in colors {
			for component in [color.r, color.g, color.b] {
				pixels.append(UInt8((component * 255).rounded(.down).clamped(to: 0...255)))
			}
			pixels.append(255)
		}
		return makeTexture(device: device, rgba: pixels, width: colors.count, height: 1)
	}

	/// Returns nil if Metal can't make the texture, which can happen when memory is short or
	/// the GPU has gone away. Callers fall back to a black texture: a dull picture is better
	/// than bringing down the process that hosts the screen saver.
	private static func makeTexture(device: MTLDevice, rgba: [UInt8], width: Int, height: Int) -> MTLTexture? {
		precondition(rgba.count == width * height * 4)
		let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
		descriptor.usage = .shaderRead
		guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
		rgba.withUnsafeBytes { bytes in
			if let address = bytes.baseAddress {
				texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: address, bytesPerRow: width * 4)
			}
		}
		return texture
	}

	/// The largest texture side Metal allows on the Macs this runs on.
	private static let maxTextureLength = 16384

	/// A length in pixels that is safe to make a texture with.
	private static func targetLength(_ length: Double) -> Int {
		guard length.isFinite else { return 1 }
		return Int(length.rounded(.up).clamped(to: 1...Double(maxTextureLength)))
	}

	private func makeTarget(width: Int, height: Int, format: MTLPixelFormat) -> MTLTexture? {
		let width = width.clamped(to: 1...Self.maxTextureLength)
		let height = height.clamped(to: 1...Self.maxTextureLength)
		let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
		descriptor.usage = [.renderTarget, .shaderRead]
		descriptor.storageMode = .private
		return device.makeTexture(descriptor: descriptor)
	}

	/// The glow is skipped when it would add nothing (and in the debug view, which doesn't show it).
	private var isBloomEnabled: Bool {
		config.bloomSize > 0 && config.bloomStrength > 0 && config.effect != .none
	}

	/// Makes the screen-sized textures that the current settings need, and lets go of the
	/// ones they don't. Each is as large as the picture, so on a big display the ones a
	/// setting leaves unused are worth tens of megabytes apiece.
	private func ensureTargets(width: Int, height: Int) {
		let format: MTLPixelFormat = config.useHalfFloat ? .rgba16Float : .rgba8Unorm
		if width != targetWidth || height != targetHeight || format != targetFormat {
			targetWidth = width
			targetHeight = height
			targetFormat = format
			rainOutput = makeTarget(width: width, height: height, format: format)
			effectOutput = nil
			bloomOutput = nil
			targetBloomSize = -1
		}

		// The debug view shows the rain as it is, before any color is applied. (Otherwise
		// this texture is made when a frame turns out to need it: see `encodeFrame`.)
		if config.effect == .none {
			effectOutput = nil
		}

		guard isBloomEnabled else {
			bloomOutput = nil
			highPassPyramid = []
			hBlurPyramid = []
			vBlurPyramid = []
			targetBloomSize = -1
			return
		}
		if bloomOutput == nil {
			bloomOutput = makeTarget(width: width, height: height, format: format)
		}
		if config.bloomSize != targetBloomSize {
			targetBloomSize = config.bloomSize
			// A pyramid is just an array of textures, where each is half the width
			// and half the height of the one below it. They can be lower resolution than the screen.
			func makePyramid() -> [MTLTexture] {
				(0..<Self.pyramidHeight).compactMap { level in
					let scale = config.bloomSize / pow(2, Double(level))
					return makeTarget(width: Int(Double(width) * scale), height: Int(Double(height) * scale), format: format)
				}
			}
			highPassPyramid = makePyramid()
			hBlurPyramid = makePyramid()
			vBlurPyramid = makePyramid()
		}
	}

	private func resetSimulation(_ commandBuffer: MTLCommandBuffer, now: Double) {
		needsSimulationReset = false
		tick = 1
		startTime = now
		lastRenderTime = .nan
		clicks = [SIMD4<Float>](repeating: SIMD4<Float>(0, 0, -1e9, 0), count: 5)

		// Start from blank state
		for texture in introState + raindropState + symbolState + [effectState].compactMap({ $0 }) {
			let descriptor = MTLRenderPassDescriptor()
			descriptor.colorAttachments[0].texture = texture
			descriptor.colorAttachments[0].loadAction = .clear
			descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
			descriptor.colorAttachments[0].storeAction = .store
			commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)?.endEncoding()
		}
	}

	private func pipeline(_ fragment: String, format: MTLPixelFormat, vertex: String = "fullscreenVertex", additive: Bool = false) -> MTLRenderPipelineState? {
		let key = PipelineKey(vertex: vertex, fragment: fragment, format: format, additive: additive)
		// A pipeline that failed to build is remembered too, so it is reported once rather
		// than rebuilt on every pass of every frame.
		if let cached = pipelines[key] {
			return cached
		}
		let descriptor = MTLRenderPipelineDescriptor()
		descriptor.label = key.description
		descriptor.vertexFunction = library.makeFunction(name: vertex)
		descriptor.fragmentFunction = library.makeFunction(name: fragment)
		descriptor.colorAttachments[0].pixelFormat = format
		if additive {
			let attachment = descriptor.colorAttachments[0]!
			attachment.isBlendingEnabled = true
			attachment.rgbBlendOperation = .add
			attachment.alphaBlendOperation = .add
			attachment.sourceRGBBlendFactor = .one
			attachment.sourceAlphaBlendFactor = .one
			attachment.destinationRGBBlendFactor = .one
			attachment.destinationAlphaBlendFactor = .one
		}
		do {
			let state = try device.makeRenderPipelineState(descriptor: descriptor)
			pipelines[key] = state
			return state
		} catch {
			Logger.rain.error("Could not build pipeline \(key.description, privacy: .public): \(error)")
			pipelines[key] = .some(nil)
			resourceFailures.append("pipeline \(key)")
			return nil
		}
	}
}

// MARK: - Matrix math

/// The handful of gl-matrix functions the original uses, adjusted for Metal's 0...1 depth range.
enum Matrix {
	static func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
		var m = matrix_identity_float4x4
		m.columns.3 = SIMD4<Float>(x, y, z, 1)
		return m
	}

	static func scale(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
		simd_float4x4(diagonal: SIMD4<Float>(x, y, z, 1))
	}

	static func rotationX(_ angle: Float) -> simd_float4x4 {
		let (s, c) = (sin(angle), cos(angle))
		return simd_float4x4(columns: (
			SIMD4<Float>(1, 0, 0, 0), SIMD4<Float>(0, c, s, 0), SIMD4<Float>(0, -s, c, 0), SIMD4<Float>(0, 0, 0, 1)
		))
	}

	static func rotationY(_ angle: Float) -> simd_float4x4 {
		let (s, c) = (sin(angle), cos(angle))
		return simd_float4x4(columns: (
			SIMD4<Float>(c, 0, -s, 0), SIMD4<Float>(0, 1, 0, 0), SIMD4<Float>(s, 0, c, 0), SIMD4<Float>(0, 0, 0, 1)
		))
	}

	static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
		let f = 1 / tan(fovY / 2)
		return simd_float4x4(columns: (
			SIMD4<Float>(f / aspect, 0, 0, 0),
			SIMD4<Float>(0, f, 0, 0),
			SIMD4<Float>(0, 0, far / (near - far), -1),
			SIMD4<Float>(0, 0, far * near / (near - far), 0)
		))
	}

	static func orthographic(left: Float, right: Float, bottom: Float, top: Float, near: Float, far: Float) -> simd_float4x4 {
		simd_float4x4(columns: (
			SIMD4<Float>(2 / (right - left), 0, 0, 0),
			SIMD4<Float>(0, 2 / (top - bottom), 0, 0),
			SIMD4<Float>(0, 0, 1 / (near - far), 0),
			SIMD4<Float>(-(right + left) / (right - left), -(top + bottom) / (top - bottom), near / (near - far), 1)
		))
	}
}
