/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 *
 * AMD FidelityFX Super Resolution 3 (FSR3) temporal upscaler.
 * Based on https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK (v1.1.4, MIT license).
 */

#ifndef FSR3_H_HEADER_GUARD
#define FSR3_H_HEADER_GUARD

#include <bgfx/bgfx.h>

class Fsr3
{
public:
	struct QualityMode
	{
		enum Enum
		{
			NativeAA,
			Quality,
			Balanced,
			Performance,
			UltraPerformance,

			Count
		};
	};

	struct Config
	{
		QualityMode::Enum m_qualityMode = QualityMode::Quality;
		float m_sharpness   = 0.8f;
		bool  m_sharpening  = true;
	};

	struct DispatchDesc
	{
		bgfx::TextureHandle m_color;         // HDR color, render resolution.
		bgfx::TextureHandle m_depth;         // Device depth, non-inverted.
		bgfx::TextureHandle m_motionVectors; // UV-space motion vectors (previous - current), render resolution.

		float    m_motionVectorScale[2]; // Scale applied to motion vectors.
		uint32_t m_renderWidth;
		uint32_t m_renderHeight;
		float    m_deltaTime;            // Seconds.
		float    m_cameraNear;
		float    m_cameraFar;
		float    m_cameraFovY;           // Radians.
		bool     m_reset;
	};

	Config m_config;

	Fsr3();
	~Fsr3();

	void init(uint32_t _width, uint32_t _height);
	void destroy();
	void resize(uint32_t _width, uint32_t _height);

	static float getUpscaleRatio(QualityMode::Enum _qualityMode);

	// Returns render resolution for display resolution and current quality mode.
	void getRenderResolution(uint32_t& _outWidth, uint32_t& _outHeight) const;

	// Advances jitter sequence, returns sub-pixel jitter in pixels [-0.5, 0.5] for this frame.
	void nextJitterOffset(float& _outX, float& _outY, uint32_t _renderWidth);

	bgfx::ViewId compute(bgfx::ViewId _view, const DispatchDesc& _desc);
	bgfx::TextureHandle getResultTexture() const;

	bool isSupported() const;

private:
	struct Fsr3Resources* m_resources;
};

#endif // FSR3_H_HEADER_GUARD
