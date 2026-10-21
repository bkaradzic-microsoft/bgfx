/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 *
 * AMD FidelityFX Super Resolution 3 (FSR3) temporal upscaler.
 * Based on https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK (v1.1.4, MIT license).
 *
 * Host side is port of sdk/src/components/fsr3upscaler/ffx_fsr3upscaler.cpp, GPU side uses
 * unmodified FidelityFX headers from fsr3/ directory via bgfx callbacks in cs_fsr3.sh.
 */

#include "fsr3.h"

#include <bgfx_utils.h>
#include <bx/math.h>

namespace
{
	struct Sampler
	{
		enum Enum
		{
			InputColor,
			InputDepth,
			InputMotionVectors,
			InputExposure,
			ReactiveMask,
			TransparencyAndCompositionMask,
			CurrentLuma,
			PreviousLuma,
			FarthestDepth,
			FarthestDepthMip1,
			SpdMips,
			DilatedMotionVectors,
			DilatedDepth,
			ReconstructedPrevNearestDepth,
			Accumulation,
			ShadingChange,
			DilatedReactiveMasks,
			FrameInfo,
			LumaHistory,
			LumaInstability,
			InternalUpscaled,
			RcasInput,

			Count
		};
	};

	// Names must match sampler names in cs_fsr3.sh (OpenGL binds samplers by name).
	static const char* s_samplerName[] =
	{
		"s_fsr3InputColor",
		"s_fsr3InputDepth",
		"s_fsr3InputMotionVectors",
		"s_fsr3InputExposure",
		"s_fsr3ReactiveMask",
		"s_fsr3TransparencyAndCompositionMask",
		"s_fsr3CurrentLuma",
		"s_fsr3PreviousLuma",
		"s_fsr3FarthestDepth",
		"s_fsr3FarthestDepthMip1",
		"s_fsr3SpdMips",
		"s_fsr3DilatedMotionVectors",
		"s_fsr3DilatedDepth",
		"s_fsr3ReconstructedPrevNearestDepth",
		"s_fsr3Accumulation",
		"s_fsr3ShadingChange",
		"s_fsr3DilatedReactiveMasks",
		"s_fsr3FrameInfo",
		"s_fsr3LumaHistory",
		"s_fsr3LumaInstability",
		"s_fsr3InternalUpscaled",
		"s_fsr3RcasInput",
	};
	static_assert(BX_COUNTOF(s_samplerName) == Sampler::Count);

	struct Pass
	{
		enum Enum
		{
			PrepareInputs,
			LumaPyramid,
			ShadingChangePyramid,
			ShadingChange,
			PrepareReactivity,
			LumaInstability,
			Accumulate,
			AccumulateSharpen,
			Rcas,

			Count
		};
	};

	static const char* s_passName[] =
	{
		"cs_fsr3_prepare_inputs",
		"cs_fsr3_luma_pyramid",
		"cs_fsr3_shading_change_pyramid",
		"cs_fsr3_shading_change",
		"cs_fsr3_prepare_reactivity",
		"cs_fsr3_luma_instability",
		"cs_fsr3_accumulate",
		"cs_fsr3_accumulate_sharpen",
		"cs_fsr3_rcas",
	};
	static_assert(BX_COUNTOF(s_passName) == Pass::Count);

	struct ClearFormat
	{
		enum Enum
		{
			R32U,
			R32F,
			R16F,
			R8,
			RG16F,
			RGBA16F,

			Count
		};
	};

	static const char* s_clearName[] =
	{
		"cs_fsr3_clear_r32ui",
		"cs_fsr3_clear_r32f",
		"cs_fsr3_clear_r16f",
		"cs_fsr3_clear_r8",
		"cs_fsr3_clear_rg16f",
		"cs_fsr3_clear_rgba16f",
	};
	static_assert(BX_COUNTOF(s_clearName) == ClearFormat::Count);

	static const float s_upscaleRatio[] =
	{
		1.0f, // NativeAA
		1.5f, // Quality
		1.7f, // Balanced
		2.0f, // Performance
		3.0f, // UltraPerformance
	};
	static_assert(BX_COUNTOF(s_upscaleRatio) == Fsr3::QualityMode::Count);

	float halton(int32_t _index, int32_t _base)
	{
		float ff = 1.0f;
		float result = 0.0f;

		for (int32_t ii = _index; 0 < ii; ii /= _base)
		{
			ff /= float(_base);
			result += ff * float(ii % _base);
		}

		return result;
	}

	int32_t getJitterPhaseCount(int32_t _renderWidth, int32_t _displayWidth)
	{
		const float ratio = float(_displayWidth) / float(_renderWidth);
		return int32_t(8.0f * ratio * ratio);
	}

	uint16_t dispatchSize(uint32_t _size, uint32_t _groupSize)
	{
		return uint16_t( (_size + _groupSize - 1) / _groupSize);
	}

	uint16_t half(uint32_t _size)
	{
		return uint16_t(bx::max<uint32_t>(_size / 2, 1) );
	}

} // namespace

struct Fsr3Resources
{
	enum
	{
		NumParamsVec4 = 11,
		NumClearVec4  = 2,
	};

	void init(uint32_t _width, uint32_t _height)
	{
		const bgfx::Caps* caps = bgfx::getCaps();

		const bool gles = bgfx::RendererType::OpenGLES == caps->rendererType;

		// Must match cs_fsr3_formats.sh.
		m_formatR8    = gles ? bgfx::TextureFormat::RGBA8   : bgfx::TextureFormat::R8;
		m_formatR16F  = gles ? bgfx::TextureFormat::R32F    : bgfx::TextureFormat::R16F;
		m_formatRG16F = gles ? bgfx::TextureFormat::RGBA16F : bgfx::TextureFormat::RG16F;

		const uint16_t imageWrite = BGFX_CAPS_FORMAT_TEXTURE_IMAGE_WRITE;
		const uint16_t imageRw    = BGFX_CAPS_FORMAT_TEXTURE_IMAGE_READ | BGFX_CAPS_FORMAT_TEXTURE_IMAGE_WRITE;

		m_supported = true
			&& 0 != (caps->supported & BGFX_CAPS_COMPUTE)
			&& imageWrite == (caps->formats[m_formatR8]                      & imageWrite)
			&& imageWrite == (caps->formats[m_formatR16F]                    & imageWrite)
			&& imageWrite == (caps->formats[m_formatRG16F]                   & imageWrite)
			&& imageWrite == (caps->formats[bgfx::TextureFormat::RGBA8]      & imageWrite)
			&& imageWrite == (caps->formats[bgfx::TextureFormat::RGBA16F]    & imageWrite)
			&& imageRw    == (caps->formats[bgfx::TextureFormat::R32F]       & imageRw)
			&& imageRw    == (caps->formats[bgfx::TextureFormat::R32U]       & imageRw)
			;

		if (!m_supported)
		{
			return;
		}

		u_params = bgfx::createUniform("u_fsr3Params", bgfx::UniformType::Vec4, NumParamsVec4);
		u_clear  = bgfx::createUniform("u_fsr3Clear",  bgfx::UniformType::Vec4, NumClearVec4);

		for (uint32_t ii = 0; ii < Sampler::Count; ++ii)
		{
			s_sampler[ii] = bgfx::createUniform(s_samplerName[ii], bgfx::UniformType::Sampler);
		}

		for (uint32_t ii = 0; ii < Pass::Count; ++ii)
		{
			m_pass[ii] = bgfx::createProgram(loadShader(s_passName[ii]), true);
		}

		for (uint32_t ii = 0; ii < ClearFormat::Count; ++ii)
		{
			m_clear[ii] = bgfx::createProgram(loadShader(s_clearName[ii]), true);
		}

		// Default reactive and transparency & composition masks, used when application doesn't
		// provide them.
		const uint8_t zero = 0;
		m_defaultReactive = bgfx::createTexture2D(
			  1
			, 1
			, false
			, 1
			, bgfx::TextureFormat::R8
			, BGFX_SAMPLER_POINT | BGFX_SAMPLER_UVW_CLAMP
			, bgfx::copy(&zero, sizeof(zero) )
			);
		bgfx::setName(m_defaultReactive, "fsr3 DefaultReactivity");

		// Default exposure (no auto-exposure, color is already pre-exposed).
		const float one = 1.0f;
		m_defaultExposure = bgfx::createTexture2D(
			  1
			, 1
			, false
			, 1
			, bgfx::TextureFormat::R32F
			, BGFX_SAMPLER_POINT | BGFX_SAMPLER_UVW_CLAMP
			, bgfx::copy(&one, sizeof(one) )
			);
		bgfx::setName(m_defaultExposure, "fsr3 DefaultExposure");

		resize(_width, _height);
	}

	void destroy()
	{
		if (!m_supported)
		{
			return;
		}

		destroyTextures();

		bgfx::destroy(m_defaultReactive);
		bgfx::destroy(m_defaultExposure);

		for (uint32_t ii = 0; ii < ClearFormat::Count; ++ii)
		{
			bgfx::destroy(m_clear[ii]);
		}

		for (uint32_t ii = 0; ii < Pass::Count; ++ii)
		{
			bgfx::destroy(m_pass[ii]);
		}

		for (uint32_t ii = 0; ii < Sampler::Count; ++ii)
		{
			bgfx::destroy(s_sampler[ii]);
		}

		bgfx::destroy(u_clear);
		bgfx::destroy(u_params);
	}

	bgfx::TextureHandle createTexture(
		  uint32_t _width
		, uint32_t _height
		, bgfx::TextureFormat::Enum _format
		, const char* _name
		, bool _hasMips = false
		)
	{
		const bool isUint = bgfx::TextureFormat::R32U == _format;

		bgfx::TextureHandle handle = bgfx::createTexture2D(
			  uint16_t(_width)
			, uint16_t(_height)
			, _hasMips
			, 1
			, _format
			, 0
			| BGFX_TEXTURE_COMPUTE_WRITE
			| BGFX_SAMPLER_UVW_CLAMP
			// Integer textures are not filterable, and are incomplete in OpenGL with linear filter.
			| (isUint ? BGFX_SAMPLER_POINT : 0)
			);
		bgfx::setName(handle, _name);

		return handle;
	}

	void resize(uint32_t _width, uint32_t _height)
	{
		if (!m_supported)
		{
			return;
		}

		destroyTextures();

		// Max render resolution is display resolution, which allows NativeAA quality mode.
		m_width  = _width;
		m_height = _height;

		const uint32_t rw = _width;
		const uint32_t rh = _height;
		const uint32_t uw = _width;
		const uint32_t uh = _height;

		m_accumulation[0]      = createTexture(rw, rh, m_formatR8,   "fsr3 Accumulation1");
		m_accumulation[1]      = createTexture(rw, rh, m_formatR8,   "fsr3 Accumulation2");
		m_luma[0]              = createTexture(rw, rh, m_formatR16F, "fsr3 Luma1");
		m_luma[1]              = createTexture(rw, rh, m_formatR16F, "fsr3 Luma2");
		m_intermediate         = createTexture(rw, rh, m_formatR16F, "fsr3 IntermediateFp16x1");
		m_shadingChange        = createTexture(half(rw), half(rh), m_formatR8, "fsr3 ShadingChange");
		m_newLocks             = createTexture(uw, uh, bgfx::TextureFormat::R32F,    "fsr3 NewLocks");
		m_internalUpscaled[0]  = createTexture(uw, uh, bgfx::TextureFormat::RGBA16F, "fsr3 InternalUpscaled1");
		m_internalUpscaled[1]  = createTexture(uw, uh, bgfx::TextureFormat::RGBA16F, "fsr3 InternalUpscaled2");
		m_spdMips              = createTexture(half(rw), half(rh), m_formatRG16F, "fsr3 SpdMips", true);
		m_farthestDepthMip1    = createTexture(half(rw), half(rh), m_formatR16F,  "fsr3 FarthestDepthMip1");
		m_lumaHistory[0]       = createTexture(rw, rh, bgfx::TextureFormat::RGBA16F, "fsr3 LumaHistory1");
		m_lumaHistory[1]       = createTexture(rw, rh, bgfx::TextureFormat::RGBA16F, "fsr3 LumaHistory2");
		m_spdAtomic            = createTexture(1, 1,   bgfx::TextureFormat::R32U,    "fsr3 SpdAtomicCounter");
		m_dilatedReactiveMasks = createTexture(rw, rh, bgfx::TextureFormat::RGBA8,   "fsr3 DilatedReactiveMasks");
		m_dilatedDepth         = createTexture(rw, rh, bgfx::TextureFormat::R32F,    "fsr3 DilatedDepth");
		m_dilatedMotionVectors = createTexture(rw, rh, m_formatRG16F,                "fsr3 DilatedVelocity");
		m_reconstructedPrevNearestDepth = createTexture(rw, rh, bgfx::TextureFormat::R32U, "fsr3 ReconstructedPrevNearestDepth");
		m_frameInfo            = createTexture(4, 1,   bgfx::TextureFormat::R32F,    "fsr3 FrameInfo");
		m_output               = createTexture(uw, uh, bgfx::TextureFormat::RGBA16F, "fsr3 Output");

		// SPD mip 5 is read back by the last active thread group, it's stored in separate
		// coherent R32U texture as packed half2 (see cs_fsr3.sh).
		m_spdMip5Width  = bx::max<uint32_t>(half(rw) >> 5, 1);
		m_spdMip5Height = bx::max<uint32_t>(half(rh) >> 5, 1);
		m_spdMip5 = createTexture(m_spdMip5Width, m_spdMip5Height, bgfx::TextureFormat::R32U, "fsr3 SpdMip5");

		m_firstExecution = true;
	}

	void destroyTextures()
	{
		bgfx::TextureHandle* textures[] =
		{
			&m_accumulation[0],
			&m_accumulation[1],
			&m_luma[0],
			&m_luma[1],
			&m_intermediate,
			&m_shadingChange,
			&m_newLocks,
			&m_internalUpscaled[0],
			&m_internalUpscaled[1],
			&m_spdMips,
			&m_spdMip5,
			&m_farthestDepthMip1,
			&m_lumaHistory[0],
			&m_lumaHistory[1],
			&m_spdAtomic,
			&m_dilatedReactiveMasks,
			&m_dilatedDepth,
			&m_dilatedMotionVectors,
			&m_reconstructedPrevNearestDepth,
			&m_frameInfo,
			&m_output,
		};

		for (uint32_t ii = 0; ii < BX_COUNTOF(textures); ++ii)
		{
			if (bgfx::isValid(*textures[ii]) )
			{
				bgfx::destroy(*textures[ii]);
				*textures[ii] = BGFX_INVALID_HANDLE;
			}
		}
	}

	void clear(
		  bgfx::ViewId _view
		, ClearFormat::Enum _format
		, bgfx::TextureHandle _handle
		, uint32_t _width
		, uint32_t _height
		, const float _value[4]
		, uint8_t _mip = 0
		, bool _perTexelComponent = false
		)
	{
		const float params[NumClearVec4 * 4] =
		{
			_value[0], _value[1], _value[2], _value[3],
			_perTexelComponent ? 1.0f : 0.0f, 0.0f, float(_width), float(_height),
		};

		bgfx::setUniform(u_clear, params, NumClearVec4);
		bgfx::setImage(0, _handle, _mip, bgfx::Access::Write);
		bgfx::dispatch(_view, m_clear[_format], dispatchSize(_width, 8), dispatchSize(_height, 8), 1);
	}

	void setTexture(uint8_t _stage, Sampler::Enum _sampler, bgfx::TextureHandle _handle)
	{
		bgfx::setTexture(_stage, s_sampler[_sampler], _handle);
	}

	void dispatch(bgfx::ViewId _view, Pass::Enum _pass, uint32_t _numX, uint32_t _numY)
	{
		bgfx::setUniform(u_params, m_params, NumParamsVec4);
		bgfx::dispatch(_view, m_pass[_pass], _numX, _numY, 1);
	}

	bool m_supported      = false;
	bool m_firstExecution = true;

	uint32_t m_width  = 0;
	uint32_t m_height = 0;

	bgfx::TextureFormat::Enum m_formatR8    = bgfx::TextureFormat::R8;
	bgfx::TextureFormat::Enum m_formatR16F  = bgfx::TextureFormat::R16F;
	bgfx::TextureFormat::Enum m_formatRG16F = bgfx::TextureFormat::RG16F;

	// Per-frame state (ffx_fsr3upscaler_private.h Fsr3UpscalerConstants).
	float    m_params[NumParamsVec4 * 4] = {};
	uint32_t m_resourceFrameIndex = 0;
	float    m_frameIndex         = 0.0f;
	float    m_jitterPhaseCount   = 0.0f;
	int32_t  m_jitterIndex        = 0;
	float    m_jitter[2]          = {};
	float    m_prevJitter[2]      = {};
	uint32_t m_renderSize[2]      = {};

	uint32_t m_spdDispatch[2]     = { 1, 1 };

	uint32_t m_spdMip5Width  = 1;
	uint32_t m_spdMip5Height = 1;

	bgfx::UniformHandle u_params = BGFX_INVALID_HANDLE;
	bgfx::UniformHandle u_clear  = BGFX_INVALID_HANDLE;
	bgfx::UniformHandle s_sampler[Sampler::Count];

	bgfx::ProgramHandle m_pass[Pass::Count];
	bgfx::ProgramHandle m_clear[ClearFormat::Count];

	bgfx::TextureHandle m_defaultReactive = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_defaultExposure = BGFX_INVALID_HANDLE;

	bgfx::TextureHandle m_accumulation[2]      = { BGFX_INVALID_HANDLE, BGFX_INVALID_HANDLE };
	bgfx::TextureHandle m_luma[2]              = { BGFX_INVALID_HANDLE, BGFX_INVALID_HANDLE };
	bgfx::TextureHandle m_internalUpscaled[2]  = { BGFX_INVALID_HANDLE, BGFX_INVALID_HANDLE };
	bgfx::TextureHandle m_lumaHistory[2]       = { BGFX_INVALID_HANDLE, BGFX_INVALID_HANDLE };
	bgfx::TextureHandle m_intermediate         = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_shadingChange        = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_newLocks             = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_spdMips              = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_spdMip5              = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_farthestDepthMip1    = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_spdAtomic            = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_dilatedReactiveMasks = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_dilatedDepth         = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_dilatedMotionVectors = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_reconstructedPrevNearestDepth = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_frameInfo            = BGFX_INVALID_HANDLE;
	bgfx::TextureHandle m_output               = BGFX_INVALID_HANDLE;
};

Fsr3::Fsr3()
{
	m_resources = new Fsr3Resources();
}

Fsr3::~Fsr3()
{
	delete m_resources;
}

void Fsr3::init(uint32_t _width, uint32_t _height)
{
	m_resources->init(_width, _height);
}

void Fsr3::destroy()
{
	m_resources->destroy();
}

void Fsr3::resize(uint32_t _width, uint32_t _height)
{
	m_resources->resize(_width, _height);
}

float Fsr3::getUpscaleRatio(QualityMode::Enum _qualityMode)
{
	return s_upscaleRatio[_qualityMode];
}

void Fsr3::getRenderResolution(uint32_t& _outWidth, uint32_t& _outHeight) const
{
	const float ratio = getUpscaleRatio(m_config.m_qualityMode);
	_outWidth  = bx::max<uint32_t>(uint32_t(float(m_resources->m_width ) / ratio), 1);
	_outHeight = bx::max<uint32_t>(uint32_t(float(m_resources->m_height) / ratio), 1);
}

void Fsr3::nextJitterOffset(float& _outX, float& _outY, uint32_t _renderWidth)
{
	Fsr3Resources& res = *m_resources;

	const int32_t phaseCount = bx::max(getJitterPhaseCount(int32_t(_renderWidth), int32_t(res.m_width) ), 1);
	const int32_t index      = res.m_jitterIndex % phaseCount;
	res.m_jitterIndex = index + 1;

	res.m_jitter[0] = halton(index + 1, 2) - 0.5f;
	res.m_jitter[1] = halton(index + 1, 3) - 0.5f;

	_outX = res.m_jitter[0];
	_outY = res.m_jitter[1];
}

bgfx::ViewId Fsr3::compute(bgfx::ViewId _view, const DispatchDesc& _desc)
{
	Fsr3Resources& res = *m_resources;

	if (!res.m_supported)
	{
		return _view;
	}

	const bool resetAccumulation = _desc.m_reset || res.m_firstExecution;
	res.m_firstExecution = false;

	// Ping-pong resources.
	const bool     isOddFrame = !!(res.m_resourceFrameIndex & 1);
	const uint32_t srcIdx     = isOddFrame ? 1 : 0;
	const uint32_t dstIdx     = isOddFrame ? 0 : 1;
	res.m_resourceFrameIndex  = (res.m_resourceFrameIndex + 1) % 2;

	const bgfx::TextureHandle accumulationSrv     = res.m_accumulation[srcIdx];
	const bgfx::TextureHandle accumulationUav     = res.m_accumulation[dstIdx];
	const bgfx::TextureHandle internalUpscaledSrv = res.m_internalUpscaled[srcIdx];
	const bgfx::TextureHandle internalUpscaledUav = res.m_internalUpscaled[dstIdx];
	const bgfx::TextureHandle lumaHistorySrv      = res.m_lumaHistory[srcIdx];
	const bgfx::TextureHandle lumaHistoryUav      = res.m_lumaHistory[dstIdx];
	const bgfx::TextureHandle currentLuma         = res.m_luma[srcIdx];
	const bgfx::TextureHandle previousLuma        = res.m_luma[dstIdx];

	// Aliased resources.
	const bgfx::TextureHandle farthestDepth   = res.m_intermediate;
	const bgfx::TextureHandle lumaInstability = res.m_intermediate;

	const bgfx::TextureHandle inputExposure = res.m_defaultExposure;
	const bgfx::TextureHandle reactiveMask  = res.m_defaultReactive;
	const bgfx::TextureHandle transparencyAndCompositionMask = res.m_defaultReactive;

	const uint32_t renderWidth  = bx::min(_desc.m_renderWidth,  res.m_width);
	const uint32_t renderHeight = bx::min(_desc.m_renderHeight, res.m_height);
	const uint32_t upscaleWidth  = res.m_width;
	const uint32_t upscaleHeight = res.m_height;

	// Constants.
	{
		const float jitterPhaseCount = float(getJitterPhaseCount(int32_t(renderWidth), int32_t(upscaleWidth) ) );

		if (resetAccumulation
		||  0.0f == res.m_jitterPhaseCount)
		{
			res.m_jitterPhaseCount = jitterPhaseCount;
		}
		else if (jitterPhaseCount > res.m_jitterPhaseCount)
		{
			res.m_jitterPhaseCount += 1.0f;
		}
		else if (jitterPhaseCount < res.m_jitterPhaseCount)
		{
			res.m_jitterPhaseCount -= 1.0f;
		}

		res.m_frameIndex = resetAccumulation ? 0.0f : res.m_frameIndex + 1.0f;

		// Device depth to view space depth (non-inverted, non-infinite).
		const float zNear = bx::min(_desc.m_cameraNear, _desc.m_cameraFar);
		const float zFar  = bx::max(_desc.m_cameraNear, _desc.m_cameraFar);
		const float fQ    = zFar / (zNear - zFar);

		const float aspect      = float(renderWidth) / float(renderHeight);
		const float tanHalfFovY = bx::tan(0.5f * _desc.m_cameraFovY);
		const float cotHalfFovY = 1.0f / tanHalfFovY;

		// SPD setup (ffxSpdSetup) for render rect.
		const uint32_t workGroupOffset[2] = { 0, 0 };
		const uint32_t spdDispatchX  = (renderWidth  - 1) / 64 + 1 - workGroupOffset[0];
		const uint32_t spdDispatchY  = (renderHeight - 1) / 64 + 1 - workGroupOffset[1];
		const uint32_t numWorkGroups = spdDispatchX * spdDispatchY;
		const float    spdMips       = bx::min(bx::floor(bx::log2(float(bx::max(renderWidth, renderHeight) ) ) ), 12.0f);

		float* params = res.m_params;

		// [0] renderSize, previousFrameRenderSize
		params[ 0] = float(renderWidth);
		params[ 1] = float(renderHeight);
		params[ 2] = float(res.m_renderSize[0]);
		params[ 3] = float(res.m_renderSize[1]);

		// [1] upscaleSize, previousFrameUpscaleSize
		params[ 4] = float(upscaleWidth);
		params[ 5] = float(upscaleHeight);
		params[ 6] = float(upscaleWidth);
		params[ 7] = float(upscaleHeight);

		// [2] maxRenderSize, maxUpscaleSize
		params[ 8] = float(res.m_width);
		params[ 9] = float(res.m_height);
		params[10] = float(res.m_width);
		params[11] = float(res.m_height);

		// [3] deviceToViewDepth
		params[12] = -fQ;
		params[13] = fQ * zNear;
		params[14] = aspect / cotHalfFovY;
		params[15] = 1.0f / cotHalfFovY;

		// [4] jitterOffset, previousFrameJitterOffset
		params[16] = res.m_jitter[0];
		params[17] = res.m_jitter[1];
		params[18] = res.m_prevJitter[0];
		params[19] = res.m_prevJitter[1];

		// [5] motionVectorScale, downscaleFactor
		params[20] = _desc.m_motionVectorScale[0];
		params[21] = _desc.m_motionVectorScale[1];
		params[22] = float(renderWidth)  / float(upscaleWidth);
		params[23] = float(renderHeight) / float(upscaleHeight);

		// [6] motionVectorJitterCancellation, tanHalfFOV (horizontal), jitterPhaseCount
		params[24] = 0.0f;
		params[25] = 0.0f;
		params[26] = tanHalfFovY * aspect;
		params[27] = res.m_jitterPhaseCount;

		// [7] deltaTime, deltaPreExposure, viewSpaceToMetersFactor, frameIndex
		params[28] = bx::clamp(_desc.m_deltaTime, 0.0f, 1.0f);
		params[29] = 1.0f;
		params[30] = 1.0f;
		params[31] = res.m_frameIndex;

		// [8] velocityFactor, reactivenessScale, shadingChangeScale, accumulationAddedPerFrame
		params[32] = 1.0f;
		params[33] = 1.0f;
		params[34] = 1.0f;
		params[35] = 1.0f/3.0f;

		// [9] minDisocclusionAccumulation, RCAS sharpness, SPD mips, SPD num work groups
		params[36] = -1.0f/3.0f;
		params[37] = -2.0f * bx::clamp(m_config.m_sharpness, 0.0f, 1.0f) + 2.0f;
		params[38] = spdMips;
		params[39] = float(numWorkGroups);

		// [10] SPD workGroupOffset, SPD renderSize
		params[40] = float(workGroupOffset[0]);
		params[41] = float(workGroupOffset[1]);
		params[42] = float(renderWidth);
		params[43] = float(renderHeight);

		res.m_prevJitter[0] = res.m_jitter[0];
		res.m_prevJitter[1] = res.m_jitter[1];
		res.m_renderSize[0] = renderWidth;
		res.m_renderSize[1] = renderHeight;

		res.m_spdDispatch[0] = spdDispatchX;
		res.m_spdDispatch[1] = spdDispatchY;
	}

	bgfx::ViewId view = _view;

	// Clears.
	{
		bgfx::setViewName(view, "fsr3 clear");
		bgfx::setViewMode(view, bgfx::ViewMode::Sequential);

		const float zero[4] = { 0.0f, 0.0f, 0.0f, 0.0f };

		if (resetAccumulation)
		{
			for (uint32_t ii = 0; ii < 2; ++ii)
			{
				res.clear(view, ClearFormat::R8,      res.m_accumulation[ii],     res.m_width, res.m_height, zero);
				res.clear(view, ClearFormat::R16F,    res.m_luma[ii],             res.m_width, res.m_height, zero);
				res.clear(view, ClearFormat::RGBA16F, res.m_lumaHistory[ii],      res.m_width, res.m_height, zero);
				res.clear(view, ClearFormat::RGBA16F, res.m_internalUpscaled[ii], res.m_width, res.m_height, zero);
			}

			res.clear(view, ClearFormat::R32F, res.m_newLocks, res.m_width, res.m_height, zero);

			const float frameInfo[4] = { -1.0f, 1.0f, 0.0f, 0.0f };
			res.clear(view, ClearFormat::R32F, res.m_frameInfo, 4, 1, frameInfo, 0, true);
		}

		// Reconstructed previous nearest depth is cleared to farthest depth (1.0f bits) for atomic min.
		const float farthest[4] = { 1.0f, 1.0f, 1.0f, 1.0f };
		res.clear(view, ClearFormat::R32U, res.m_reconstructedPrevNearestDepth, res.m_width, res.m_height, farthest);

		res.clear(view, ClearFormat::R32U, res.m_spdAtomic, 1, 1, zero);

		// SPD mips are sampled with bilinear filter, clear them to avoid reading never written texels.
		for (uint8_t mip = 0; mip < 3; ++mip)
		{
			res.clear(
				  view
				, ClearFormat::RG16F
				, res.m_spdMips
				, bx::max<uint32_t>(half(res.m_width)  >> mip, 1)
				, bx::max<uint32_t>(half(res.m_height) >> mip, 1)
				, zero
				, mip
				);
		}

		++view;
	}

	const uint16_t dispatchSrcX = dispatchSize(renderWidth,  8);
	const uint16_t dispatchSrcY = dispatchSize(renderHeight, 8);
	const uint16_t dispatchDstX = dispatchSize(upscaleWidth,  8);
	const uint16_t dispatchDstY = dispatchSize(upscaleHeight, 8);

	// Prepare inputs.
	{
		bgfx::setViewName(view, "fsr3 prepare inputs");
		bgfx::setImage(0, res.m_dilatedMotionVectors,          0, bgfx::Access::Write);
		bgfx::setImage(1, res.m_dilatedDepth,                  0, bgfx::Access::Write);
		bgfx::setImage(2, res.m_reconstructedPrevNearestDepth, 0, bgfx::Access::ReadWrite);
		bgfx::setImage(3, farthestDepth,                       0, bgfx::Access::Write);
		bgfx::setImage(4, currentLuma,                         0, bgfx::Access::Write);
		res.setTexture(5, Sampler::InputMotionVectors, _desc.m_motionVectors);
		res.setTexture(6, Sampler::InputDepth,         _desc.m_depth);
		res.setTexture(7, Sampler::InputColor,         _desc.m_color);
		res.dispatch(view, Pass::PrepareInputs, dispatchSrcX, dispatchSrcY);
		++view;
	}

	// Luma pyramid (auto exposure, farthest depth mip 1).
	{
		bgfx::setViewName(view, "fsr3 luma pyramid");
		bgfx::setImage(0, res.m_spdAtomic,         0, bgfx::Access::ReadWrite);
		bgfx::setImage(1, res.m_frameInfo,         0, bgfx::Access::ReadWrite);
		bgfx::setImage(2, res.m_spdMip5,           0, bgfx::Access::ReadWrite);
		bgfx::setImage(3, res.m_farthestDepthMip1, 0, bgfx::Access::Write);
		res.setTexture(4, Sampler::CurrentLuma,   currentLuma);
		res.setTexture(5, Sampler::FarthestDepth, farthestDepth);
		res.dispatch(view, Pass::LumaPyramid, res.m_spdDispatch[0], res.m_spdDispatch[1]);
		++view;
	}

	// Shading change pyramid.
	{
		bgfx::setViewName(view, "fsr3 shading change pyramid");
		bgfx::setImage(0, res.m_spdAtomic, 0, bgfx::Access::ReadWrite);

		for (uint8_t mip = 0; mip < 5; ++mip)
		{
			bgfx::setImage(1 + mip, res.m_spdMips, mip, bgfx::Access::Write);
		}

		bgfx::setImage(6, res.m_spdMip5, 0, bgfx::Access::ReadWrite);
		res.setTexture( 7, Sampler::CurrentLuma,          currentLuma);
		res.setTexture( 8, Sampler::PreviousLuma,         previousLuma);
		res.setTexture( 9, Sampler::DilatedMotionVectors, res.m_dilatedMotionVectors);
		res.setTexture(10, Sampler::InputExposure,        inputExposure);
		res.dispatch(view, Pass::ShadingChangePyramid, res.m_spdDispatch[0], res.m_spdDispatch[1]);
		++view;
	}

	// Shading change.
	{
		bgfx::setViewName(view, "fsr3 shading change");
		bgfx::setImage(0, res.m_shadingChange, 0, bgfx::Access::Write);
		res.setTexture(1, Sampler::SpdMips, res.m_spdMips);
		res.dispatch(
			  view
			, Pass::ShadingChange
			, dispatchSize(uint32_t(renderWidth  * 0.5f), 8)
			, dispatchSize(uint32_t(renderHeight * 0.5f), 8)
			);
		++view;
	}

	// Prepare reactivity.
	{
		bgfx::setViewName(view, "fsr3 prepare reactivity");
		bgfx::setImage(0, res.m_dilatedReactiveMasks, 0, bgfx::Access::Write);
		bgfx::setImage(1, res.m_newLocks,             0, bgfx::Access::ReadWrite);
		bgfx::setImage(2, accumulationUav,            0, bgfx::Access::Write);
		res.setTexture( 3, Sampler::ReconstructedPrevNearestDepth,  res.m_reconstructedPrevNearestDepth);
		res.setTexture( 4, Sampler::DilatedMotionVectors,           res.m_dilatedMotionVectors);
		res.setTexture( 5, Sampler::DilatedDepth,                   res.m_dilatedDepth);
		res.setTexture( 6, Sampler::ReactiveMask,                   reactiveMask);
		res.setTexture( 7, Sampler::TransparencyAndCompositionMask, transparencyAndCompositionMask);
		res.setTexture( 8, Sampler::Accumulation,                   accumulationSrv);
		res.setTexture( 9, Sampler::ShadingChange,                  res.m_shadingChange);
		res.setTexture(10, Sampler::CurrentLuma,                    currentLuma);
		res.setTexture(11, Sampler::InputExposure,                  inputExposure);
		res.dispatch(view, Pass::PrepareReactivity, dispatchSrcX, dispatchSrcY);
		++view;
	}

	// Luma instability.
	{
		bgfx::setViewName(view, "fsr3 luma instability");
		bgfx::setImage(0, lumaHistoryUav,  0, bgfx::Access::Write);
		bgfx::setImage(1, lumaInstability, 0, bgfx::Access::Write);
		res.setTexture(2, Sampler::InputExposure,        inputExposure);
		res.setTexture(3, Sampler::DilatedReactiveMasks, res.m_dilatedReactiveMasks);
		res.setTexture(4, Sampler::DilatedMotionVectors, res.m_dilatedMotionVectors);
		res.setTexture(5, Sampler::FrameInfo,            res.m_frameInfo);
		res.setTexture(6, Sampler::LumaHistory,          lumaHistorySrv);
		res.setTexture(7, Sampler::FarthestDepthMip1,    res.m_farthestDepthMip1);
		res.setTexture(8, Sampler::CurrentLuma,          currentLuma);
		res.dispatch(view, Pass::LumaInstability, dispatchSrcX, dispatchSrcY);
		++view;
	}

	// Accumulate.
	{
		const bool sharpening = m_config.m_sharpening;

		bgfx::setViewName(view, "fsr3 accumulate");
		bgfx::setImage(0, internalUpscaledUav, 0, bgfx::Access::Write);

		if (!sharpening)
		{
			bgfx::setImage(1, res.m_output, 0, bgfx::Access::Write);
		}

		bgfx::setImage(2, res.m_newLocks, 0, bgfx::Access::ReadWrite);
		res.setTexture( 3, Sampler::InputExposure,        inputExposure);
		res.setTexture( 4, Sampler::DilatedReactiveMasks, res.m_dilatedReactiveMasks);
		res.setTexture( 5, Sampler::DilatedMotionVectors, res.m_dilatedMotionVectors);
		res.setTexture( 6, Sampler::InternalUpscaled,     internalUpscaledSrv);
		res.setTexture( 7, Sampler::FarthestDepthMip1,    res.m_farthestDepthMip1);
		res.setTexture( 8, Sampler::CurrentLuma,          currentLuma);
		res.setTexture( 9, Sampler::LumaInstability,      lumaInstability);
		res.setTexture(10, Sampler::InputColor,           _desc.m_color);
		res.dispatch(view, sharpening ? Pass::AccumulateSharpen : Pass::Accumulate, dispatchDstX, dispatchDstY);
		++view;

		// RCAS.
		if (sharpening)
		{
			bgfx::setViewName(view, "fsr3 rcas");
			bgfx::setImage(0, res.m_output, 0, bgfx::Access::Write);
			res.setTexture(1, Sampler::InputExposure, inputExposure);
			res.setTexture(2, Sampler::RcasInput,     internalUpscaledUav);
			res.dispatch(view, Pass::Rcas, dispatchSize(upscaleWidth, 16), dispatchSize(upscaleHeight, 16) );
			++view;
		}
	}

	return view;
}

bgfx::TextureHandle Fsr3::getResultTexture() const
{
	return m_resources->m_output;
}

bool Fsr3::isSupported() const
{
	return m_resources->m_supported;
}
