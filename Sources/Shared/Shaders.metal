// Digital Rain — a Metal port of Rezmason's "matrix" (https://github.com/Rezmason/matrix).
// This file is an AI-generated conversion of the GLSL shaders in that project's
// shaders/glsl directory. The original comments are kept where they still apply.
//
// Coordinate convention: the original is written for WebGL, where texture coordinates
// and gl_FragCoord have their origin at the bottom left. To keep the shader math identical,
// every "uv" below is in that bottom-left convention, and glTex() flips it when sampling
// (Metal's texture origin is the top left).

#include <metal_stdlib>
using namespace metal;

#define PI 3.14159265359f
#define SQRT_2 1.4142135623730951f
#define SQRT_5 2.23606797749979f

// Must match `Uniforms` in Renderer.swift, field for field.
struct Uniforms {
	float4x4 camera;
	float4x4 transform;
	float4 backgroundColor;
	float4 cursorColor;
	float4 glintColor;
	float4 glyphTransform; // a 2x2 matrix: (column 0, column 1)
	float4 clicks[5];
	float2 glyphTextureGridSize;
	float2 glyphMSDFSize;
	float2 glintMSDFSize;
	float2 slantVec;
	float2 screenSize;
	float2 quadSize;
	float time;
	float tick;
	float animationSpeed;
	float fallSpeed;
	float forwardSpeed;
	float cycleSpeed;
	float cycleFrameSkip;
	float numColumns;
	float numRows;
	float glyphHeightToWidth;
	float glyphVerticalSpacing;
	float glyphSequenceLength;
	float glyphEdgeCrop;
	float baseContrast;
	float baseBrightness;
	float glintContrast;
	float glintBrightness;
	float brightnessOverride;
	float brightnessThreshold;
	float brightnessDecay;
	float raindropLength;
	float slantScale;
	float density;
	float rippleScale;
	float rippleSpeed;
	float rippleThickness;
	float bloomStrength;
	float highPassThreshold;
	float ditherMagnitude;
	float cursorIntensity;
	float glintIntensity;
	float msdfPxRange;
	float aspectRatio;
	float cameraAspectRatio;
	int rippleType;
	int numQuadColumns;
	int numQuadRows;
	int isFirstFrame;
	int hasBaseTexture;
	int hasGlintTexture;
	int isPolar;
	int showDebugView;
	int volumetric;
	int isolateCursor;
	int isolateGlint;
	int loops;
	int skipIntro;
	int hasThunder;
};

// MARK: - Helpers

// GLSL's mod(), which differs from fmod() for negative numbers
static inline float glMod(float x, float y) {
	return x - y * floor(x / y);
}

// Samples a texture using bottom-left-origin coordinates
static inline float4 glTex(texture2d<float> tex, sampler s, float2 uv) {
	return tex.sample(s, float2(uv.x, 1.0 - uv.y));
}

// Helper functions for generating randomness, borrowed from elsewhere

static inline float randomFloat(float2 uv) {
	const float a = 12.9898, b = 78.233, c = 43758.5453;
	float dt = dot(uv, float2(a, b));
	float sn = glMod(dt, PI);
	return fract(sin(sn) * c);
}

static inline float randomFloatT(float2 uv, float t) {
	const float a = 12.9898, b = 78.233, c = 43758.5453;
	float dt = dot(uv, float2(a, b));
	float sn = glMod(dt, PI);
	return fract(sin(sn) * c + t);
}

static inline float2 randomVec2(float2 uv) {
	return fract(float2(sin(uv.x * 591.32 + uv.y * 154.077), cos(uv.x * 391.32 + uv.y * 49.077)));
}

static inline float wobble(float x) {
	return x + 0.3 * sin(SQRT_2 * x) + 0.2 * sin(SQRT_5 * x);
}

static inline float median3(float3 i) {
	return max(min(i.r, i.g), min(max(i.r, i.g), i.b));
}

static inline float modI(float a, float b) {
	float m = a - floor((a + 0.5) / b) * b;
	return floor(m + 0.5);
}

// MARK: - Full screen triangle

struct FullscreenOut {
	float4 position [[position]];
	float2 uv; // bottom-left origin
};

vertex FullscreenOut fullscreenVertex(uint vid [[vertex_id]]) {
	float2 p = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
	FullscreenOut out;
	out.position = float4(p, 0.0, 1.0);
	out.uv = 0.5 * (p + 1.0);
	return out;
}

fragment float4 copyFragment(FullscreenOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler linearSampler [[sampler(0)]]) {
	return float4(glTex(tex, linearSampler, in.uv).rgb, 1.0);
}

// MARK: - Rain pass: intro

// This shader governs the "intro"— the initial stream of rain from a blank screen.
// It writes falling rain to the channels of a data texture:
// 		R: raindrop length
// 		G: unused
// 		B: unused
// 		A: unused

fragment float4 introFragment(FullscreenOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
	float simTime = u.time * u.animationSpeed;
	float2 glyphPos = float2(in.position.x, 0.5);

	if (u.skipIntro) {
		return float4(2.0, 0.0, 0.0, 0.0);
	}

	float columnTimeOffset;
	int column = int(glyphPos.x);
	if (column == int(u.numColumns / 2.0)) {
		columnTimeOffset = -1.0;
	} else if (column == int(u.numColumns * 0.75)) {
		columnTimeOffset = -2.0;
	} else {
		columnTimeOffset = randomFloat(float2(glyphPos.x, 0.0)) * -4.0;
		columnTimeOffset += (sin(glyphPos.x / u.numColumns * PI) - 1.0) * 2.0 - 2.5;
	}
	float introTime = (simTime + columnTimeOffset) * u.fallSpeed / u.numRows * 100.0;

	return float4(introTime, 0.0, 0.0, 0.0);
}

// MARK: - Rain pass: raindrop

// This shader is the star of the show.
// It writes falling rain to the channels of a data texture:
// 		R: raindrop brightness
// 		G: whether the cell is a "cursor"
// 		B: whether the cell is "activated" — to animate the intro
// 		A: unused

// Listen.
// I understand if this shader looks confusing. Please don't be discouraged!
// It's just a handful of sine and fract functions. Try commenting parts out to learn
// how the different steps combine to produce the result. And feel free to reach out. -RM

// This is the code rain's key underlying concept.
// It's why glyphs that share a column are lit simultaneously, and are brighter toward the bottom.
// It's also why those bright areas are truncated into raindrops.
static float getRainBrightness(constant Uniforms &u, float simTime, float2 glyphPos) {
	float columnTimeOffset = randomFloat(float2(glyphPos.x, 0.0)) * 1000.0;
	float columnSpeedOffset = randomFloat(float2(glyphPos.x + 0.1, 0.0)) * 0.5 + 0.5;
	if (u.loops) {
		columnSpeedOffset = 0.5;
	}
	float columnTime = columnTimeOffset + simTime * u.fallSpeed * columnSpeedOffset;
	float rainTime = (glyphPos.y * 0.01 + columnTime) / u.raindropLength;
	if (!u.loops) {
		rainTime = wobble(rainTime);
	}
	return 1.0 - fract(rainTime);
}

fragment float4 raindropFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> previousRaindropState [[texture(0)]],
	texture2d<float> introState [[texture(1)]]
) {
	float simTime = u.time * u.animationSpeed;
	bool isFirstFrame = u.isFirstFrame != 0;
	float2 glyphPos = float2(in.position.x, u.numRows - in.position.y);
	uint2 texel = uint2(in.position.xy);
	float4 previous = previousRaindropState.read(texel);
	float4 intro = introState.read(uint2(texel.x, 0));

	float brightness = getRainBrightness(u, simTime, glyphPos);
	float brightnessBelow = getRainBrightness(u, simTime, glyphPos + float2(0.0, -1.0));

	float introProgress = intro.r - (1.0 - glyphPos.y / u.numRows);
	float introProgressBelow = intro.r - (1.0 - (glyphPos.y - 1.0) / u.numRows);

	bool activated = previous.b != 0.0 || u.skipIntro || introProgress > 0.0;
	bool activatedBelow = u.skipIntro || introProgressBelow > 0.0;

	bool cursor = brightness > brightnessBelow || (activated && !activatedBelow);

	// Blend the glyph's brightness with its previous brightness, so it winks on and off organically
	if (!isFirstFrame) {
		float previousBrightness = previous.r;
		brightness = mix(previousBrightness, brightness, u.brightnessDecay);
	}

	return float4(brightness, cursor ? 1.0 : 0.0, activated ? 1.0 : 0.0, introProgress);
}

// MARK: - Rain pass: symbol

// This shader governs the glyphs appearing in the rain.
// It writes each glyph's state to the channels of a data texture:
// 		R: symbol
// 		G: age
// 		B: unused
// 		A: unused

fragment float4 symbolFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> previousSymbolState [[texture(0)]],
	texture2d<float> raindropState [[texture(1)]]
) {
	float simTime = u.time * u.animationSpeed;
	bool isFirstFrame = u.isFirstFrame != 0;
	float2 glyphPos = float2(in.position.x, u.numRows - in.position.y);
	float2 screenPos = glyphPos / float2(u.numColumns, u.numRows);
	uint2 texel = uint2(in.position.xy);
	float4 previous = previousSymbolState.read(texel);
	float4 raindrop = raindropState.read(texel);

	float previousSymbol = previous.r;
	float previousAge = previous.g;
	bool resetGlyph = isFirstFrame;
	if (u.loops) {
		resetGlyph = resetGlyph || raindrop.r <= 0.0;
	}
	if (resetGlyph) {
		previousAge = randomFloat(screenPos + 0.5);
		previousSymbol = floor(u.glyphSequenceLength * randomFloat(screenPos));
	}
	float cycleSpeed = u.animationSpeed * u.cycleSpeed;
	float age = previousAge;
	float symbol = previousSymbol;
	if (glMod(u.tick, u.cycleFrameSkip) == 0.0) {
		age += cycleSpeed * u.cycleFrameSkip;
		if (age >= 1.0) {
			symbol = floor(u.glyphSequenceLength * randomFloat(screenPos + simTime));
			age = fract(age);
		}
	}

	return float4(symbol, age, 0.0, 0.0);
}

// MARK: - Rain pass: effect

// These effects are used to spice up the non-canon versions of the code rain.
// The shader writes them to the channels of a data texture:
// 		R: multiplied effects— magnify the cell's brightness
// 		G: added effects— offset the cell's brightness
// 		B: unused
// 		A: unused

static float getThunder(constant Uniforms &u, float simTime, float2 screenPos) {
	if (!u.hasThunder) {
		return 0.0;
	}

	// Not part of the original: however fast the animation is set to run, lightning flashes
	// no more often than it does at normal speed.
	float thunderTime = u.time * clamp(u.animationSpeed, -1.0, 1.0) * 0.5;
	float thunder = 1.0 - fract(wobble(thunderTime));
	if (u.loops) {
		thunder = 1.0 - fract(thunderTime + 0.3);
	}

	thunder = log(thunder * 1.5) * 4.0;
	thunder = clamp(thunder, 0.0, 1.0) * 10.0 * pow(screenPos.y, 2.0);
	return thunder;
}

static float getRipple(constant Uniforms &u, float simTime, float2 screenPos) {
	if (u.rippleType == -1) {
		return 0.0;
	}

	float rippleTime = (simTime * 0.5 + sin(simTime) * 0.2) * u.rippleSpeed + 1.0; // TODO: clarify
	if (u.loops) {
		rippleTime = (simTime * 0.5) * u.rippleSpeed + 1.0;
	}

	float2 offset = randomVec2(float2(floor(rippleTime), 0.0)) - 0.5;
	if (u.loops) {
		offset = float2(0.0);
	}
	float2 ripplePos = screenPos * 2.0 - 1.0 + offset;
	float rippleDistance = 0.0;
	if (u.rippleType == 0) {
		float2 boxDistance = abs(ripplePos) * float2(1.0, u.glyphHeightToWidth);
		rippleDistance = max(boxDistance.x, boxDistance.y);
	} else if (u.rippleType == 1) {
		rippleDistance = length(ripplePos);
	}

	float rippleValue = fract(rippleTime) * u.rippleScale - rippleDistance;

	if (rippleValue > 0.0 && rippleValue < u.rippleThickness) {
		return 0.75;
	}

	return 0.0;
}

fragment float4 effectFragment(FullscreenOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
	float simTime = u.time * u.animationSpeed;
	float2 glyphPos = float2(in.position.x, u.numRows - in.position.y);
	float2 screenPos = glyphPos / float2(u.numColumns, u.numRows);

	float multipliedEffects = 1.0 + getThunder(u, simTime, screenPos);
	float addedEffects = getRipple(u, simTime, screenPos); // Round or square ripples across the grid

	return float4(multipliedEffects, addedEffects, 0.0, 0.0);
}

// MARK: - Rain pass: render

struct RainOut {
	float4 position [[position]];
	float2 uv;
	float4 raindrop;
	float4 symbol;
	float4 effect;
	float depth;
};

vertex RainOut rainVertex(
	uint vid [[vertex_id]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> raindropState [[texture(0)]],
	texture2d<float> symbolState [[texture(1)]],
	texture2d<float> effectState [[texture(2)]]
) {
	const float2 corners[6] = {
		float2(0.0, 0.0), float2(0.0, 1.0), float2(1.0, 1.0),
		float2(0.0, 0.0), float2(1.0, 1.0), float2(1.0, 0.0),
	};

	uint quad = vid / 6;
	float2 aCorner = corners[vid % 6];
	uint column = quad % uint(u.numQuadColumns);
	uint row = quad / uint(u.numQuadColumns);
	float2 aPosition = float2(float(column), float(row));

	RainOut out;
	out.uv = (aPosition + aCorner) * u.quadSize;
	out.raindrop = float4(0.0);
	out.symbol = float4(0.0);
	out.effect = float4(0.0);
	out.depth = 0.0;

	// Calculate the world space position
	float quadDepth = 0.0;
	if (u.volumetric) {
		// Each quad looks up its own cell in the data textures (whose rows are stored top-down)
		uint2 texel = uint2(column, uint(u.numQuadRows) - 1 - row);
		out.raindrop = raindropState.read(texel);
		out.symbol = symbolState.read(texel);
		out.effect = effectState.read(texel);

		float startDepth = randomFloat(float2(aPosition.x, 0.0));
		quadDepth = fract(startDepth + u.time * u.animationSpeed * u.forwardSpeed);
		out.depth = quadDepth;
	}
	float2 position = (aPosition * float2(1.0, u.glyphVerticalSpacing) + aCorner * float2(u.density, 1.0)) * u.quadSize;
	if (u.volumetric) {
		position.y += randomFloat(float2(aPosition.x, 1.0)) * u.quadSize.y;
	}
	float4 pos = float4((position - 0.5) * 2.0, quadDepth, 1.0);

	// Convert the world space position to screen space
	if (u.volumetric) {
		pos.x /= u.glyphHeightToWidth;
		pos = u.camera * u.transform * pos;
	} else {
		pos.xy *= u.screenSize;
		pos.z = 0.0;
	}

	out.position = pos;
	return out;
}

static float2 getUV(constant Uniforms &u, float2 uv) {
	if (u.volumetric) {
		return uv;
	}

	if (u.isPolar) {
		// Curved space that makes letters appear to radiate from up above
		uv -= 0.5;
		uv *= 0.5;
		uv.y -= 0.5;
		float radius = length(uv);
		float angle = atan2(uv.y, uv.x) / (2.0 * PI) + 0.5;
		uv = float2(fract(angle * 4.0 - 0.5), 1.5 * (1.0 - sqrt(radius)));
	} else {
		// Applies the slant and scales space so the viewport is fully covered
		uv = float2(
			(uv.x - 0.5) * u.slantVec.x + (uv.y - 0.5) * u.slantVec.y,
			(uv.y - 0.5) * u.slantVec.x - (uv.x - 0.5) * u.slantVec.y
		) * u.slantScale + 0.5;
	}

	uv.y /= u.glyphHeightToWidth;

	return uv;
}

static float3 getBrightness(
	constant Uniforms &u, float4 raindrop, float4 effect, float quadDepth, float2 uv,
	texture2d<float> baseTexture, texture2d<float> glintTexture, sampler linearSampler
) {
	float base = raindrop.r + max(0.0, 1.0 - raindrop.a * 5.0);
	bool isCursor = raindrop.g != 0.0 && u.isolateCursor;
	float glint = base;
	float multipliedEffects = effect.r;
	float addedEffects = effect.g;

	float2 textureUV = fract(uv * float2(u.numColumns, u.numRows));
	base = base * u.baseContrast + u.baseBrightness;
	if (u.hasBaseTexture) {
		base *= glTex(baseTexture, linearSampler, textureUV).r;
	}
	glint = glint * u.glintContrast + u.glintBrightness;
	if (u.hasGlintTexture) {
		glint *= glTex(glintTexture, linearSampler, textureUV).r;
	}

	// Modes that don't fade glyphs set their actual brightness here
	if (u.brightnessOverride > 0.0 && base > u.brightnessThreshold && !isCursor) {
		base = u.brightnessOverride;
	}

	base = base * multipliedEffects + addedEffects;
	glint = glint * multipliedEffects + addedEffects;

	// In volumetric mode, distant glyphs are dimmer
	if (u.volumetric && !u.showDebugView) {
		base = base * min(1.0, quadDepth);
		glint = glint * min(1.0, quadDepth);
	}

	return float3((isCursor ? float2(0.0, 1.0) : float2(1.0, 0.0)) * base, glint) * raindrop.b;
}

static float2 getSymbolUV(constant Uniforms &u, float index) {
	float symbolX = modI(index, u.glyphTextureGridSize.x);
	float symbolY = (index - symbolX) / u.glyphTextureGridSize.x;
	symbolY = u.glyphTextureGridSize.y - symbolY - 1.0;
	return float2(symbolX, symbolY);
}

static float2 getSymbol(
	constant Uniforms &u, float2 uv, float index,
	texture2d<float> glyphMSDF, texture2d<float> glintMSDF, sampler linearSampler
) {
	// resolve UV to cropped position of glyph in MSDF texture
	uv = fract(uv * float2(u.numColumns, u.numRows));
	uv -= 0.5;
	uv = float2x2(u.glyphTransform.xy, u.glyphTransform.zw) * uv;
	uv *= clamp(1.0 - u.glyphEdgeCrop, 0.0, 1.0);
	uv += 0.5;
	uv = (uv + getSymbolUV(u, index)) / u.glyphTextureGridSize;

	// MSDF: calculate brightness of fragment based on distance to shape
	float2 symbol = float2(0.0);
	{
		float2 unitRange = float2(u.msdfPxRange) / u.glyphMSDFSize;
		float2 screenTexSize = float2(1.0) / fwidth(uv);
		float screenPxRange = max(0.5 * dot(unitRange, screenTexSize), 1.0);

		float signedDistance = median3(glTex(glyphMSDF, linearSampler, uv).rgb);
		float screenPxDistance = screenPxRange * (signedDistance - 0.5);
		symbol.r = clamp(screenPxDistance + 0.5, 0.0, 1.0);
	}

	if (u.isolateGlint) {
		float2 unitRange = float2(u.msdfPxRange) / u.glintMSDFSize;
		float2 screenTexSize = float2(1.0) / fwidth(uv);
		float screenPxRange = max(0.5 * dot(unitRange, screenTexSize), 1.0);

		float signedDistance = median3(glTex(glintMSDF, linearSampler, uv).rgb);
		float screenPxDistance = screenPxRange * (signedDistance - 0.5);
		symbol.g = clamp(screenPxDistance + 0.5, 0.0, 1.0);
	}

	return symbol;
}

fragment float4 rainFragment(
	RainOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> raindropState [[texture(0)]],
	texture2d<float> symbolState [[texture(1)]],
	texture2d<float> effectState [[texture(2)]],
	texture2d<float> glyphMSDF [[texture(3)]],
	texture2d<float> glintMSDF [[texture(4)]],
	texture2d<float> baseTexture [[texture(5)]],
	texture2d<float> glintTexture [[texture(6)]],
	sampler linearSampler [[sampler(0)]],
	sampler nearestSampler [[sampler(1)]]
) {
	float2 uv = getUV(u, in.uv);

	// Unpack the values from the data textures
	float4 raindropData = u.volumetric ? in.raindrop : glTex(raindropState, nearestSampler, uv);
	float4 symbolData = u.volumetric ? in.symbol : glTex(symbolState, nearestSampler, uv);
	float4 effectData = u.volumetric ? in.effect : glTex(effectState, nearestSampler, uv);

	float3 brightness = getBrightness(u, raindropData, effectData, in.depth, uv, baseTexture, glintTexture, linearSampler);
	float2 symbol = getSymbol(u, uv, symbolData.r, glyphMSDF, glintMSDF, linearSampler);

	if (u.showDebugView) {
		return float4(
			float3(
				raindropData.g,
				float2(
					1.0 - ((1.0 - raindropData.r) * 3.0),
					1.0 - ((1.0 - raindropData.r) * 8.0)
				) * (1.0 - raindropData.g)
			) * symbol.r,
			1.0
		);
	}

	return float4(brightness.rg * symbol.r, brightness.b * symbol.g, 0.0);
}

// MARK: - Bloom pass

// The bloom pass is basically an added high-pass blur.
// The blur approximation is the sum of a pyramid of downscaled, blurred textures.

fragment float4 highPassFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> tex [[texture(0)]],
	sampler linearSampler [[sampler(0)]]
) {
	float4 color = glTex(tex, linearSampler, in.uv);
	if (color.r < u.highPassThreshold) color.r = 0.0;
	if (color.g < u.highPassThreshold) color.g = 0.0;
	if (color.b < u.highPassThreshold) color.b = 0.0;
	return color;
}

struct BlurParams {
	float2 direction;
};

// A 2D gaussian blur is just a 1D blur done horizontally, then done vertically.
// (The original's width/height arithmetic works out to a one-texel step in either direction.)
fragment float4 blurFragment(
	FullscreenOut in [[stage_in]],
	constant BlurParams &params [[buffer(1)]],
	texture2d<float> tex [[texture(0)]],
	sampler linearSampler [[sampler(0)]]
) {
	float2 step = params.direction / float2(tex.get_width(), tex.get_height());
	return glTex(tex, linearSampler, in.uv) * 0.442
		+ (glTex(tex, linearSampler, in.uv + step) + glTex(tex, linearSampler, in.uv - step)) * 0.279;
}

// The pyramid of textures gets flattened (summed) into a final blurry "bloom" texture
fragment float4 combineFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> pyr0 [[texture(0)]],
	texture2d<float> pyr1 [[texture(1)]],
	texture2d<float> pyr2 [[texture(2)]],
	texture2d<float> pyr3 [[texture(3)]],
	texture2d<float> pyr4 [[texture(4)]],
	sampler linearSampler [[sampler(0)]]
) {
	float4 total = float4(0.0);
	total += glTex(pyr0, linearSampler, in.uv) * 0.96549;
	total += glTex(pyr1, linearSampler, in.uv) * 0.92832;
	total += glTex(pyr2, linearSampler, in.uv) * 0.88790;
	total += glTex(pyr3, linearSampler, in.uv) * 0.84343;
	total += glTex(pyr4, linearSampler, in.uv) * 0.79370;
	return total * u.bloomStrength;
}

// MARK: - Color passes

static float4 getCombinedBrightness(texture2d<float> tex, texture2d<float> bloomTex, sampler s, float2 uv) {
	return glTex(tex, s, uv) + glTex(bloomTex, s, uv);
}

// Maps the brightness of the rendered rain and bloom to colors
// in a 1D gradient palette texture generated from the passed-in color sequence.
// A little noise is introduced, to hide the banding that appears
// in subtle gradients. The noise is also time-driven, so its grain
// won't persist across subsequent frames. This is a safe trick
// in screen space.
fragment float4 paletteFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> tex [[texture(0)]],
	texture2d<float> bloomTex [[texture(1)]],
	texture2d<float> paletteTex [[texture(2)]],
	sampler linearSampler [[sampler(0)]]
) {
	float4 brightness = getCombinedBrightness(tex, bloomTex, linearSampler, in.uv);

	// Dither: subtract a random value from the brightness
	float2 fragCoord = float2(in.position.x, float(tex.get_height()) - in.position.y);
	brightness -= randomFloatT(fragCoord, u.time) * u.ditherMagnitude / 3.0;

	// Map the brightness to a position in the palette texture
	return float4(
		paletteTex.sample(linearSampler, float2(brightness.r, 0.5)).rgb
			+ min(u.cursorColor.rgb * u.cursorIntensity * brightness.g, float3(1.0))
			+ min(u.glintColor.rgb * u.glintIntensity * brightness.b, float3(1.0))
			+ u.backgroundColor.rgb,
		1.0
	);
}

// Multiplies the rendered rain and bloom by a 1D gradient texture
// generated from the passed-in color sequence
fragment float4 stripeFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> tex [[texture(0)]],
	texture2d<float> bloomTex [[texture(1)]],
	texture2d<float> stripeTex [[texture(2)]],
	sampler linearSampler [[sampler(0)]]
) {
	float3 color = stripeTex.sample(linearSampler, float2(in.uv.x, 0.5)).rgb;

	float4 brightness = getCombinedBrightness(tex, bloomTex, linearSampler, in.uv);

	// Dither: subtract a random value from the brightness
	float2 fragCoord = float2(in.position.x, float(tex.get_height()) - in.position.y);
	brightness -= randomFloatT(fragCoord, u.time) * u.ditherMagnitude / 3.0;

	return float4(
		color * brightness.r
			+ min(u.cursorColor.rgb * u.cursorIntensity * brightness.g, float3(1.0))
			+ min(u.glintColor.rgb * u.glintIntensity * brightness.b, float3(1.0))
			+ u.backgroundColor.rgb,
		1.0
	);
}

// Multiplies the rendered rain and bloom by a loaded in image
fragment float4 imageFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> tex [[texture(0)]],
	texture2d<float> bloomTex [[texture(1)]],
	texture2d<float> backgroundTex [[texture(2)]],
	sampler linearSampler [[sampler(0)]]
) {
	float3 bgColor = glTex(backgroundTex, linearSampler, in.uv).rgb;

	// Combine the texture and bloom, then blow it out to reveal more of the image
	float4 brightness = getCombinedBrightness(tex, bloomTex, linearSampler, in.uv);

	return float4(bgColor * (brightness.r + brightness.g * 2.0), 1.0);
}

// Blends the rain with the camera feed, rippling wherever the view has been clicked
fragment float4 mirrorFragment(
	FullscreenOut in [[stage_in]],
	constant Uniforms &u [[buffer(0)]],
	texture2d<float> tex [[texture(0)]],
	texture2d<float> bloomTex [[texture(1)]],
	texture2d<float> cameraTex [[texture(2)]],
	sampler linearSampler [[sampler(0)]]
) {
	float intensity = 0.0;
	for (int i = 0; i < 5; i++) {
		float3 click = u.clicks[i].xyz;
		float distanceToClick = length((click.xy - in.uv) * float2(u.aspectRatio, 1.0));
		float elapsedTime = clamp(u.time - click.z, -100.0, 100.0);
		float t = distanceToClick - elapsedTime * 0.5;
		intensity += sin(t * 40.0) / t;
	}
	intensity *= 0.2;

	float2 uv = in.uv + intensity * 0.001;

	float webcamAspectAdjust = u.cameraAspectRatio / u.aspectRatio;
	float2 webcamTransform = float2(1.0, webcamAspectAdjust);
	if (webcamAspectAdjust > 1.0) {
		webcamTransform = float2(1.0 / webcamAspectAdjust, 1.0);
	}
	float2 webcamUV = ((uv - 0.5) * webcamTransform) + 0.5;

	// The camera image is stored top-down, and is shown mirrored left to right
	float3 webcam = cameraTex.sample(linearSampler, 1.0 - webcamUV).rgb;
	webcam *= mix(float3(0.1, 0.3, 0.0), float3(0.9, 1.0, 0.7), 1.0 - length(in.uv - 0.5) * 1.5);

	float3 code = mix(
		webcam,
		float3(0.7, 1.0, 0.4),
		glTex(tex, linearSampler, uv).r * (1.0 + intensity * 0.3) + glTex(bloomTex, linearSampler, uv).r * 0.5
	);

	return float4(code, 1.0);
}

// MARK: - CRT pass

// Not part of the original project. This is the last step before the screen: it draws the
// finished picture as if on a cathode ray tube. Every term is scaled by `intensity`.

// Must match `CRTParams` in Renderer.swift
struct CRTParams {
	float2 outputSize;
	float intensity;
	float curvature;
	float scanlines;
	float scanlineCount;
	float mask;
	float aberration;
	float vignette;
	float flicker;
	float time;
};

fragment float4 crtFragment(
	FullscreenOut in [[stage_in]],
	constant CRTParams &p [[buffer(1)]],
	texture2d<float> tex [[texture(0)]],
	sampler linearSampler [[sampler(0)]]
) {
	// Bulge the picture, keeping the middle of each edge in place; the corners fall off screen
	float2 centered = in.uv * 2.0 - 1.0;
	float bulge = p.curvature * p.intensity * 0.15;
	float2 curved = centered * (1.0 + bulge * dot(centered, centered)) / (1.0 + bulge);
	float2 uv = curved * 0.5 + 0.5;

	// Color fringing: red and blue separate slightly, more so toward the edges
	float2 fringe = curved * p.aberration * p.intensity * 0.004;
	float3 color = float3(
		glTex(tex, linearSampler, uv + fringe).r,
		glTex(tex, linearSampler, uv).g,
		glTex(tex, linearSampler, uv - fringe).b
	);

	// Scanlines, never finer than three pixels each, so they can't shimmer.
	// The picture is brightened to make up for the light the gaps take away.
	float lines = min(p.scanlineCount, p.outputSize.y / 3.0);
	float scanStrength = p.scanlines * p.intensity;
	float scan = 0.5 + 0.5 * cos(uv.y * lines * 2.0 * PI);
	color *= (1.0 - scanStrength * (1.0 - scan)) / (1.0 - scanStrength * 0.5);

	// Phosphor stripes: each screen pixel column passes mostly red, green or blue
	float maskStrength = p.mask * p.intensity;
	int stripe = int(in.position.x) % 3;
	float3 stripeColor = float3(stripe == 0 ? 1.0 : 0.0, stripe == 1 ? 1.0 : 0.0, stripe == 2 ? 1.0 : 0.0);
	color *= mix(float3(1.0), stripeColor, maskStrength * 0.6) / (1.0 - maskStrength * 0.4);

	// Darker corners
	color *= 1.0 - p.vignette * p.intensity * smoothstep(0.5, 1.6, length(curved));

	// A slight, irregular change in brightness from frame to frame
	color *= 1.0 - p.flicker * p.intensity * 0.06 * randomFloat(float2(p.time, 0.5));

	// Black beyond the edge of the tube, with a soft border
	float2 edge = smoothstep(float2(0.0), float2(2.0) / p.outputSize, 0.5 - abs(uv - 0.5));
	color *= edge.x * edge.y;

	return float4(color, 1.0);
}
