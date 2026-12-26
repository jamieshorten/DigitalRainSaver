import Foundation
import Metal
import simd
import Testing

/// The Swift structs handed to the shaders must match the Metal structs field for field.
/// Nothing checks that when building: a field added, moved or retyped on one side only
/// quietly corrupts every value after it. These tests ask Metal how it laid the structs out.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a Metal device"))
struct ShaderLayoutTests {
	private struct Field {
		var name: String
		var offset: Int
	}

	/// The fields of a Metal struct bound as a buffer, as the compiled shader sees them.
	private func metalLayout(fragment: String, vertex: String = "fullscreenVertex", bufferIndex: Int) throws -> (size: Int, fields: [Field]) {
		let device = try #require(MTLCreateSystemDefaultDevice())
		let library = try device.makeDefaultLibrary(bundle: Bundle(for: RainRenderer.self))
		let descriptor = MTLRenderPipelineDescriptor()
		descriptor.vertexFunction = try #require(library.makeFunction(name: vertex))
		descriptor.fragmentFunction = try #require(library.makeFunction(name: fragment))
		descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
		var reflection: MTLRenderPipelineReflection?
		_ = try device.makeRenderPipelineState(descriptor: descriptor, options: [.bindingInfo, .bufferTypeInfo], reflection: &reflection)
		let bindings = try #require(reflection).fragmentBindings.compactMap { $0 as? MTLBufferBinding }
		let binding = try #require(bindings.first { $0.index == bufferIndex })
		let members = try #require(binding.bufferStructType).members
		return (binding.bufferDataSize, members.map { Field(name: $0.name, offset: $0.offset) })
	}

	/// The fields of a Swift struct, with offsets worked out the way Swift lays structs out.
	private func swiftLayout(_ value: Any) throws -> [Field] {
		var offset = 0
		return try Mirror(reflecting: value).children.map { child in
			let (size, alignment): (Int, Int)
			switch child.value {
			case is simd_float4x4: (size, alignment) = (64, 16)
			case is SIMD4<Float>: (size, alignment) = (16, 16)
			case is (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>): (size, alignment) = (80, 16)
			case is SIMD2<Float>: (size, alignment) = (8, 8)
			case is Float, is Int32: (size, alignment) = (4, 4)
			default:
				Issue.record("\(child.label ?? "?") has a type this test doesn't know")
				(size, alignment) = (0, 1)
			}
			offset = (offset + alignment - 1) / alignment * alignment
			defer { offset += size }
			return Field(name: try #require(child.label), offset: offset)
		}
	}

	private func expectSameFields(_ swift: [Field], _ metal: [Field]) {
		#expect(swift.map(\.name) == metal.map(\.name))
		for (a, b) in zip(swift, metal) {
			#expect(a.offset == b.offset, "\(a.name) is at \(a.offset) in Swift but \(b.offset) in Metal")
		}
	}

	@Test func uniformsMatch() throws {
		let metal = try metalLayout(fragment: "rainFragment", vertex: "rainVertex", bufferIndex: 0)
		let swift = try swiftLayout(Uniforms())
		#expect(MemoryLayout<Uniforms>.stride == metal.size)
		expectSameFields(swift, metal.fields)

		// Check the worked-out offsets against the real ones
		func offset(_ name: String) -> Int? { swift.first { $0.name == name }?.offset }
		#expect(offset("clicks") == MemoryLayout<Uniforms>.offset(of: \.clicks))
		#expect(offset("glyphTextureGridSize") == MemoryLayout<Uniforms>.offset(of: \.glyphTextureGridSize))
		#expect(offset("time") == MemoryLayout<Uniforms>.offset(of: \.time))
		#expect(offset("hasThunder") == MemoryLayout<Uniforms>.offset(of: \.hasThunder))
	}

	@Test func crtParametersMatch() throws {
		let metal = try metalLayout(fragment: "crtFragment", bufferIndex: 1)
		let swift = try swiftLayout(CRTParams())
		#expect(MemoryLayout<CRTParams>.stride == metal.size)
		expectSameFields(swift, metal.fields)
		#expect(swift.last?.offset == MemoryLayout<CRTParams>.offset(of: \.time))
	}

	/// Every fragment function builds for every pixel format it is used with.
	@Test func everyShaderBuilds() throws {
		let device = try #require(MTLCreateSystemDefaultDevice())
		let library = try device.makeDefaultLibrary(bundle: Bundle(for: RainRenderer.self))
		let fragments = library.functionNames.filter { library.makeFunction(name: $0)?.functionType == .fragment }
		#expect(fragments.count >= 14)
		for fragment in fragments {
			for format in [MTLPixelFormat.rgba8Unorm, .rgba16Float, .bgra8Unorm] {
				let descriptor = MTLRenderPipelineDescriptor()
				descriptor.vertexFunction = library.makeFunction(name: fragment == "rainFragment" ? "rainVertex" : "fullscreenVertex")
				descriptor.fragmentFunction = library.makeFunction(name: fragment)
				descriptor.colorAttachments[0].pixelFormat = format
				#expect(throws: Never.self, "\(fragment) for format \(format.rawValue)") {
					_ = try device.makeRenderPipelineState(descriptor: descriptor)
				}
			}
		}
	}
}
