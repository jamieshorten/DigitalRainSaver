import Foundation
import simd
import Testing

/// The gradient that glyph brightness is mapped to. People edit it by hand, so odd input
/// must never crash: a crash here would take the screen saver host down with it.
@Suite struct PaletteTests {
	private let size = 2048

	@Test func hasTheRequestedSize() {
		#expect(RainRenderer.paletteColors(RainConfig().palette, size: size).count == size)
		#expect(RainRenderer.paletteColors(RainConfig().palette, size: 1).count == 1)
		#expect(RainRenderer.paletteColors(RainConfig().palette, size: 0).isEmpty)
	}

	@Test func noStopsGiveNoColors() {
		#expect(RainRenderer.paletteColors([], size: size).isEmpty)
	}

	@Test func endsAreCappedWithTheNearestStop() {
		let red = RainColor(1, 0, 0)
		let blue = RainColor(0, 0, 1)
		let colors = RainRenderer.paletteColors([PaletteStop(red, at: 0.25), PaletteStop(blue, at: 0.75)], size: size)
		#expect(colors.first == red)
		#expect(colors[100] == red)
		#expect(colors.last == blue)
		#expect(colors[size - 100] == blue)
	}

	@Test func orderOfStopsDoesNotMatter() {
		let stops = [PaletteStop(RainColor(1, 0, 0), at: 0.1), PaletteStop(RainColor(0, 1, 0), at: 0.5), PaletteStop(RainColor(0, 0, 1), at: 0.9)]
		#expect(RainRenderer.paletteColors(stops.reversed(), size: size) == RainRenderer.paletteColors(stops, size: size))
	}

	@Test func oneStopGivesAFlatColor() {
		let color = RainColor(0.2, 0.4, 0.6)
		let colors = RainRenderer.paletteColors([PaletteStop(color, at: 0.3)], size: size)
		#expect(colors.allSatisfy { abs($0.r - color.r) < 1e-12 && abs($0.g - color.g) < 1e-12 && abs($0.b - color.b) < 1e-12 })
	}

	@Test func midpointOfTwoStopsIsTheirAverage() {
		let colors = RainRenderer.paletteColors([PaletteStop(.black, at: 0), PaletteStop(.white, at: 1)], size: size)
		let middle = colors[(size - 1) / 2]
		#expect(abs(middle.r - 0.5) < 0.001 && abs(middle.g - 0.5) < 0.001 && abs(middle.b - 0.5) < 0.001)
	}

	@Test func awkwardStopsDoNotCrash() {
		let awkward: [[PaletteStop]] = [
			[PaletteStop(.white, at: 0.5), PaletteStop(.black, at: 0.5), PaletteStop(.white, at: 0.5)],
			[PaletteStop(.white, at: -3), PaletteStop(.black, at: 12)],
			[PaletteStop(.white, at: 1), PaletteStop(.black, at: 1)],
			[PaletteStop(.white, at: 0), PaletteStop(.black, at: 0)],
			[PaletteStop(.white, at: .nan), PaletteStop(.black, at: 0.5)],
			[PaletteStop(.white, at: .infinity), PaletteStop(.black, at: -.infinity)],
		]
		for stops in awkward {
			#expect(RainRenderer.paletteColors(stops, size: size).count == size)
		}
	}
}

@Suite struct MatrixTests {
	/// Metal's clip space runs from 0 at the near plane to 1 at the far plane, unlike WebGL's
	/// −1 to 1, which is what the original's matrices are written for.
	@Test func perspectiveMapsDepthToZeroToOne() {
		let matrix = Matrix.perspective(fovY: .pi / 2, aspect: 1.6, near: 0.5, far: 100)
		let near = matrix * SIMD4<Float>(0, 0, -0.5, 1)
		let far = matrix * SIMD4<Float>(0, 0, -100, 1)
		#expect(abs(near.z / near.w) < 1e-5)
		#expect(abs(far.z / far.w - 1) < 1e-5)
	}

	@Test func orthographicMapsDepthToZeroToOne() {
		let matrix = Matrix.orthographic(left: -2, right: 2, bottom: -1, top: 1, near: -10, far: 10)
		let near = matrix * SIMD4<Float>(0, 0, 10, 1)
		let far = matrix * SIMD4<Float>(0, 0, -10, 1)
		#expect(abs(near.z / near.w) < 1e-5)
		#expect(abs(far.z / far.w - 1) < 1e-5)
		let corner = matrix * SIMD4<Float>(2, 1, 0, 1)
		#expect(abs(corner.x - 1) < 1e-5 && abs(corner.y - 1) < 1e-5)
	}
}
