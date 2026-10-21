/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 *
 * AMD FidelityFX Super Resolution 3 (FSR3) upscaler, bgfx bindings.
 *
 * This file replaces ffx_fsr3upscaler_callbacks_hlsl.h / _glsl.h from the FidelityFX SDK. Every
 * compute pass (cs_fsr3_*.sc) defines the FSR3UPSCALER_BIND_* stages it uses and then includes
 * this file, followed by the unmodified FidelityFX GPU headers in fsr3/.
 *
 * Differences from the SDK callbacks, needed to run on D3D11 (Shader Model 5.0 only allows typed
 * UAV loads from single channel 32-bit formats):
 * - New locks are stored as r32f instead of r8.
 * - Frame info is stored as 4x1 r32f texture instead of 1x1 rgba32f.
 * - SPD mip 5, which SPD reads back through UAV, is stored as r32ui with packed half2.
 */

#ifndef CS_FSR3_SH_HEADER_GUARD
#define CS_FSR3_SH_HEADER_GUARD

#include "bgfx_compute.sh"
#include "cs_fsr3_formats.sh"

#define FFX_GPU 1

#if BGFX_SHADER_LANGUAGE_GLSL
#	define FFX_GLSL 1
#else
#	define FFX_HLSL 1
#endif // BGFX_SHADER_LANGUAGE_GLSL

#define FFX_HALF 0
#define FFX_SPD_NO_WAVE_OPERATIONS 1
#define FFX_PREFER_WAVE64

#ifndef FFX_FSR3UPSCALER_OPTION_HDR_COLOR_INPUT
#	define FFX_FSR3UPSCALER_OPTION_HDR_COLOR_INPUT 1
#endif // FFX_FSR3UPSCALER_OPTION_HDR_COLOR_INPUT

#ifndef FFX_FSR3UPSCALER_OPTION_LOW_RESOLUTION_MOTION_VECTORS
#	define FFX_FSR3UPSCALER_OPTION_LOW_RESOLUTION_MOTION_VECTORS 1
#endif // FFX_FSR3UPSCALER_OPTION_LOW_RESOLUTION_MOTION_VECTORS

#ifndef FFX_FSR3UPSCALER_OPTION_JITTERED_MOTION_VECTORS
#	define FFX_FSR3UPSCALER_OPTION_JITTERED_MOTION_VECTORS 0
#endif // FFX_FSR3UPSCALER_OPTION_JITTERED_MOTION_VECTORS

#ifndef FFX_FSR3UPSCALER_OPTION_INVERTED_DEPTH
#	define FFX_FSR3UPSCALER_OPTION_INVERTED_DEPTH 0
#endif // FFX_FSR3UPSCALER_OPTION_INVERTED_DEPTH

#ifndef FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING
#	define FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING 0
#endif // FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING

#include "fsr3upscaler/ffx_fsr3upscaler_resources.h"
#include "ffx_core.h"

// Integers are passed as floats, bgfx has only vec4 uniforms.
uniform vec4 u_fsr3Params[11];

#define FSR3_RENDER_SIZE                  u_fsr3Params[0].xy
#define FSR3_PREVIOUS_RENDER_SIZE         u_fsr3Params[0].zw
#define FSR3_UPSCALE_SIZE                 u_fsr3Params[1].xy
#define FSR3_PREVIOUS_UPSCALE_SIZE        u_fsr3Params[1].zw
#define FSR3_MAX_RENDER_SIZE              u_fsr3Params[2].xy
#define FSR3_MAX_UPSCALE_SIZE             u_fsr3Params[2].zw
#define FSR3_DEVICE_TO_VIEW_DEPTH         u_fsr3Params[3]
#define FSR3_JITTER                       u_fsr3Params[4].xy
#define FSR3_PREVIOUS_JITTER              u_fsr3Params[4].zw
#define FSR3_MOTION_VECTOR_SCALE          u_fsr3Params[5].xy
#define FSR3_DOWNSCALE_FACTOR             u_fsr3Params[5].zw
#define FSR3_MV_JITTER_CANCELLATION       u_fsr3Params[6].xy
#define FSR3_TAN_HALF_FOV                 u_fsr3Params[6].z
#define FSR3_JITTER_SEQUENCE_LENGTH       u_fsr3Params[6].w
#define FSR3_DELTA_TIME                   u_fsr3Params[7].x
#define FSR3_DELTA_PRE_EXPOSURE           u_fsr3Params[7].y
#define FSR3_VIEW_SPACE_TO_METERS         u_fsr3Params[7].z
#define FSR3_FRAME_INDEX                  u_fsr3Params[7].w
#define FSR3_VELOCITY_FACTOR              u_fsr3Params[8].x
#define FSR3_REACTIVENESS_SCALE           u_fsr3Params[8].y
#define FSR3_SHADING_CHANGE_SCALE         u_fsr3Params[8].z
#define FSR3_ACCUMULATION_ADDED_PER_FRAME u_fsr3Params[8].w
#define FSR3_MIN_DISOCCLUSION_ACCUM       u_fsr3Params[9].x
#define FSR3_RCAS_SHARPNESS               u_fsr3Params[9].y
#define FSR3_SPD_MIPS                     u_fsr3Params[9].z
#define FSR3_SPD_NUM_WORK_GROUPS          u_fsr3Params[9].w
#define FSR3_SPD_WORK_GROUP_OFFSET        u_fsr3Params[10].xy
#define FSR3_SPD_RENDER_SIZE              u_fsr3Params[10].zw

FfxInt32x2 RenderSize()                         { return FfxInt32x2(FSR3_RENDER_SIZE);           }
FfxInt32x2 PreviousFrameRenderSize()            { return FfxInt32x2(FSR3_PREVIOUS_RENDER_SIZE);  }
FfxInt32x2 MaxRenderSize()                      { return FfxInt32x2(FSR3_MAX_RENDER_SIZE);       }
FfxInt32x2 UpscaleSize()                        { return FfxInt32x2(FSR3_UPSCALE_SIZE);          }
FfxInt32x2 PreviousFrameUpscaleSize()           { return FfxInt32x2(FSR3_PREVIOUS_UPSCALE_SIZE); }
FfxInt32x2 MaxUpscaleSize()                     { return FfxInt32x2(FSR3_MAX_UPSCALE_SIZE);      }
FfxFloat32x2 Jitter()                           { return FSR3_JITTER;                            }
FfxFloat32x2 PreviousFrameJitter()              { return FSR3_PREVIOUS_JITTER;                   }
FfxFloat32x4 DeviceToViewSpaceTransformFactors(){ return FSR3_DEVICE_TO_VIEW_DEPTH;              }
FfxFloat32x2 MotionVectorScale()                { return FSR3_MOTION_VECTOR_SCALE;               }
FfxFloat32x2 DownscaleFactor()                  { return FSR3_DOWNSCALE_FACTOR;                  }
FfxFloat32x2 MotionVectorJitterCancellation()   { return FSR3_MV_JITTER_CANCELLATION;            }
FfxFloat32 TanHalfFoV()                         { return FSR3_TAN_HALF_FOV;                      }
FfxFloat32 JitterSequenceLength()               { return FSR3_JITTER_SEQUENCE_LENGTH;            }
FfxFloat32 DeltaTime()                          { return FSR3_DELTA_TIME;                        }
FfxFloat32 DeltaPreExposure()                   { return FSR3_DELTA_PRE_EXPOSURE;                }
FfxFloat32 ViewSpaceToMetersFactor()            { return FSR3_VIEW_SPACE_TO_METERS;              }
FfxFloat32 FrameIndex()                         { return FSR3_FRAME_INDEX;                       }
FfxFloat32 VelocityFactor()                     { return FSR3_VELOCITY_FACTOR;                   }
FfxFloat32 AccumulationAddedPerFrame()          { return FSR3_ACCUMULATION_ADDED_PER_FRAME;      }
FfxFloat32 MinDisocclusionAccumulation()        { return FSR3_MIN_DISOCCLUSION_ACCUM;            }

FfxUInt32   MipCount()       { return FfxUInt32(FSR3_SPD_MIPS);              }
FfxUInt32   NumWorkGroups()  { return FfxUInt32(FSR3_SPD_NUM_WORK_GROUPS);   }
FfxUInt32x2 WorkGroupOffset(){ return FfxUInt32x2(FSR3_SPD_WORK_GROUP_OFFSET); }
FfxUInt32x2 SPD_RenderSize() { return FfxUInt32x2(FSR3_SPD_RENDER_SIZE);     }

FfxUInt32x4 RCASConfig()
{
	// Equivalent of FsrRcasCon, only .x is used by the 32-bit RCAS path.
	return FfxUInt32x4(floatBitsToUint(exp2(-FSR3_RCAS_SHARPNESS) ), 0u, 0u, 0u);
}

// Image access helpers.
#if BGFX_SHADER_LANGUAGE_GLSL
#	define FSR3_IMAGE_COHERENT(_name, _format, _reg)  layout(_format, binding=_reg) coherent uniform highp image2D _name
#	define FSR3_UIMAGE_COHERENT(_name, _format, _reg) layout(_format, binding=_reg) coherent uniform highp uimage2D _name
#	define FSR3_LOAD(_image, _pos)                    imageLoad(_image, _pos)
#	define FSR3_STORE1(_image, _pos, _value)          imageStore(_image, _pos, vec4(_value, 0.0, 0.0, 0.0) )
#	define FSR3_STORE2(_image, _pos, _value)          imageStore(_image, _pos, vec4(_value, 0.0, 0.0) )
#	define FSR3_STORE4(_image, _pos, _value)          imageStore(_image, _pos, _value)
#	define FSR3_USTORE1(_image, _pos, _value)         imageStore(_image, _pos, uvec4(_value, 0u, 0u, 0u) )
#	define FSR3_ATOMIC_ADD(_image, _pos, _value, _original) _original = imageAtomicAdd(_image, _pos, _value)
#	define FSR3_ATOMIC_MIN(_image, _pos, _value)      imageAtomicMin(_image, _pos, _value)
#	define FSR3_ATOMIC_MAX(_image, _pos, _value)      imageAtomicMax(_image, _pos, _value)
#	define FSR3_PACK_HALF2(_value)                    packHalf2x16(_value)
#	define FSR3_UNPACK_HALF2(_value)                  unpackHalf2x16(_value)
#else
#	define FSR3_IMAGE_COHERENT(_name, _format, _reg)  FORMAT(_format) globallycoherent RWTexture2D<__CONCAT(COMP_, _format)> _name : REGISTER(u, _reg)
#	define FSR3_UIMAGE_COHERENT(_name, _format, _reg) FSR3_IMAGE_COHERENT(_name, _format, _reg)
#	define FSR3_LOAD(_image, _pos)                    _image[_pos]
#	define FSR3_STORE1(_image, _pos, _value)          _image[_pos] = _value
#	define FSR3_STORE2(_image, _pos, _value)          _image[_pos] = _value
#	define FSR3_STORE4(_image, _pos, _value)          _image[_pos] = _value
#	define FSR3_USTORE1(_image, _pos, _value)         _image[_pos] = _value
#	define FSR3_ATOMIC_ADD(_image, _pos, _value, _original) InterlockedAdd(_image[_pos], _value, _original)
#	define FSR3_ATOMIC_MIN(_image, _pos, _value)      InterlockedMin(_image[_pos], _value)
#	define FSR3_ATOMIC_MAX(_image, _pos, _value)      InterlockedMax(_image[_pos], _value)
#	define FSR3_PACK_HALF2(_value)                    (f32tof16( (_value).x) | (f32tof16( (_value).y) << 16) )
#	define FSR3_UNPACK_HALF2(_value)                  vec2(f16tof32( (_value) & 0xffffu), f16tof32( (_value) >> 16) )
#endif // BGFX_SHADER_LANGUAGE_GLSL

#define FSR3_SAMPLE(_sampler, _uv) texture2DLod(_sampler, _uv, 0.0)

#if defined(FSR3UPSCALER_BIND_SRV_SPD_MIPS)
SAMPLER2D(s_fsr3SpdMips, FSR3UPSCALER_BIND_SRV_SPD_MIPS);

FfxInt32x2 GetSPDMipDimensions(FfxUInt32 uMipLevel)
{
	return FfxInt32x2(textureSize(s_fsr3SpdMips, int(uMipLevel) ) );
}

FfxFloat32x2 SampleSPDMipLevel(FfxFloat32x2 fUV, FfxUInt32 mipLevel)
{
	return texture2DLod(s_fsr3SpdMips, fUV, float(mipLevel) ).xy;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_SPD_MIPS)

#if defined(FSR3UPSCALER_BIND_SRV_INPUT_DEPTH)
SAMPLER2D(s_fsr3InputDepth, FSR3UPSCALER_BIND_SRV_INPUT_DEPTH);

FfxFloat32 LoadInputDepth(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3InputDepth, iPxPos, 0).x;
}

FfxFloat32 SampleInputDepth(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3InputDepth, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_INPUT_DEPTH)

#if defined(FSR3UPSCALER_BIND_SRV_REACTIVE_MASK)
SAMPLER2D(s_fsr3ReactiveMask, FSR3UPSCALER_BIND_SRV_REACTIVE_MASK);

FfxFloat32 LoadReactiveMask(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3ReactiveMask, iPxPos, 0).x * FSR3_REACTIVENESS_SCALE;
}

FfxInt32x2 GetReactiveMaskResourceDimensions()
{
	return FfxInt32x2(textureSize(s_fsr3ReactiveMask, 0) );
}

FfxFloat32 SampleReactiveMask(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3ReactiveMask, fUV).x * FSR3_REACTIVENESS_SCALE;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_REACTIVE_MASK)

#if defined(FSR3UPSCALER_BIND_SRV_TRANSPARENCY_AND_COMPOSITION_MASK)
SAMPLER2D(s_fsr3TransparencyAndCompositionMask, FSR3UPSCALER_BIND_SRV_TRANSPARENCY_AND_COMPOSITION_MASK);

FfxFloat32 LoadTransparencyAndCompositionMask(FfxUInt32x2 iPxPos)
{
	return texelFetch(s_fsr3TransparencyAndCompositionMask, FfxInt32x2(iPxPos), 0).x;
}

FfxInt32x2 GetTransparencyAndCompositionMaskResourceDimensions()
{
	return FfxInt32x2(textureSize(s_fsr3TransparencyAndCompositionMask, 0) );
}

FfxFloat32 SampleTransparencyAndCompositionMask(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3TransparencyAndCompositionMask, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_TRANSPARENCY_AND_COMPOSITION_MASK)

#if defined(FSR3UPSCALER_BIND_SRV_INPUT_COLOR)
SAMPLER2D(s_fsr3InputColor, FSR3UPSCALER_BIND_SRV_INPUT_COLOR);

FfxFloat32x3 LoadInputColor(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3InputColor, iPxPos, 0).xyz;
}

FfxFloat32x3 SampleInputColor(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3InputColor, fUV).xyz;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_INPUT_COLOR)

#if defined(FSR3UPSCALER_BIND_SRV_INPUT_MOTION_VECTORS)
SAMPLER2D(s_fsr3InputMotionVectors, FSR3UPSCALER_BIND_SRV_INPUT_MOTION_VECTORS);

FfxFloat32x2 LoadInputMotionVector(FfxInt32x2 iPxDilatedMotionVectorPos)
{
	FfxFloat32x2 fSrcMotionVector = texelFetch(s_fsr3InputMotionVectors, iPxDilatedMotionVectorPos, 0).xy;

	FfxFloat32x2 fUvMotionVector = fSrcMotionVector * MotionVectorScale();

#if FFX_FSR3UPSCALER_OPTION_JITTERED_MOTION_VECTORS
	fUvMotionVector -= MotionVectorJitterCancellation();
#endif // FFX_FSR3UPSCALER_OPTION_JITTERED_MOTION_VECTORS

	return fUvMotionVector;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_INPUT_MOTION_VECTORS)

#if defined(FSR3UPSCALER_BIND_SRV_INTERNAL_UPSCALED)
SAMPLER2D(s_fsr3InternalUpscaled, FSR3UPSCALER_BIND_SRV_INTERNAL_UPSCALED);

FfxFloat32x4 LoadHistory(FfxInt32x2 iPxHistory)
{
	return texelFetch(s_fsr3InternalUpscaled, iPxHistory, 0);
}

FfxFloat32x4 SampleHistory(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3InternalUpscaled, fUV);
}
#endif // defined(FSR3UPSCALER_BIND_SRV_INTERNAL_UPSCALED)

#if defined(FSR3UPSCALER_BIND_UAV_LUMA_HISTORY)
IMAGE2D_WO(i_fsr3LumaHistory, rgba16f, FSR3UPSCALER_BIND_UAV_LUMA_HISTORY);

void StoreLumaHistory(FfxInt32x2 iPxPos, FfxFloat32x4 fLumaHistory)
{
	FSR3_STORE4(i_fsr3LumaHistory, iPxPos, fLumaHistory);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_LUMA_HISTORY)

#if defined(FSR3UPSCALER_BIND_SRV_LUMA_HISTORY)
SAMPLER2D(s_fsr3LumaHistory, FSR3UPSCALER_BIND_SRV_LUMA_HISTORY);

FfxFloat32x4 LoadLumaHistory(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3LumaHistory, iPxPos, 0);
}

FfxFloat32x4 SampleLumaHistory(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3LumaHistory, fUV);
}
#endif // defined(FSR3UPSCALER_BIND_SRV_LUMA_HISTORY)

#if defined(FSR3UPSCALER_BIND_SRV_RCAS_INPUT)
SAMPLER2D(s_fsr3RcasInput, FSR3UPSCALER_BIND_SRV_RCAS_INPUT);

FfxFloat32x4 LoadRCAS_Input(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3RcasInput, iPxPos, 0);
}

FfxFloat32x3 SampleRCAS_Input(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3RcasInput, fUV).xyz;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_RCAS_INPUT)

#if defined(FSR3UPSCALER_BIND_UAV_INTERNAL_UPSCALED)
IMAGE2D_WO(i_fsr3InternalUpscaled, rgba16f, FSR3UPSCALER_BIND_UAV_INTERNAL_UPSCALED);

void StoreReprojectedHistory(FfxInt32x2 iPxHistory, FfxFloat32x4 fHistory)
{
	FSR3_STORE4(i_fsr3InternalUpscaled, iPxHistory, fHistory);
}

void StoreInternalColorAndWeight(FfxInt32x2 iPxPos, FfxFloat32x4 fColorAndWeight)
{
	FSR3_STORE4(i_fsr3InternalUpscaled, iPxPos, fColorAndWeight);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_INTERNAL_UPSCALED)

#if defined(FSR3UPSCALER_BIND_UAV_UPSCALED_OUTPUT)
IMAGE2D_WO(i_fsr3UpscaledOutput, rgba16f, FSR3UPSCALER_BIND_UAV_UPSCALED_OUTPUT);

void StoreUpscaledOutput(FfxInt32x2 iPxPos, FfxFloat32x3 fColor)
{
	FSR3_STORE4(i_fsr3UpscaledOutput, iPxPos, FfxFloat32x4(fColor, 1.0) );
}
#endif // defined(FSR3UPSCALER_BIND_UAV_UPSCALED_OUTPUT)

#if defined(FSR3UPSCALER_BIND_SRV_ACCUMULATION)
SAMPLER2D(s_fsr3Accumulation, FSR3UPSCALER_BIND_SRV_ACCUMULATION);

FfxFloat32 SampleAccumulation(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3Accumulation, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_ACCUMULATION)

#if defined(FSR3UPSCALER_BIND_UAV_ACCUMULATION)
IMAGE2D_WO(i_fsr3Accumulation, FSR3_FORMAT_R8, FSR3UPSCALER_BIND_UAV_ACCUMULATION);

void StoreAccumulation(FfxInt32x2 iPxPos, FfxFloat32 fAccumulation)
{
	FSR3_STORE1(i_fsr3Accumulation, iPxPos, fAccumulation);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_ACCUMULATION)

#if defined(FSR3UPSCALER_BIND_SRV_SHADING_CHANGE)
SAMPLER2D(s_fsr3ShadingChange, FSR3UPSCALER_BIND_SRV_SHADING_CHANGE);

FfxFloat32 LoadShadingChange(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3ShadingChange, iPxPos, 0).x * FSR3_SHADING_CHANGE_SCALE;
}

FfxFloat32 SampleShadingChange(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3ShadingChange, fUV).x * FSR3_SHADING_CHANGE_SCALE;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_SHADING_CHANGE)

#if defined(FSR3UPSCALER_BIND_UAV_SHADING_CHANGE)
IMAGE2D_WO(i_fsr3ShadingChange, FSR3_FORMAT_R8, FSR3UPSCALER_BIND_UAV_SHADING_CHANGE);

void StoreShadingChange(FfxInt32x2 iPxPos, FfxFloat32 fShadingChange)
{
	FSR3_STORE1(i_fsr3ShadingChange, iPxPos, fShadingChange);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_SHADING_CHANGE)

#if defined(FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH)
SAMPLER2D(s_fsr3FarthestDepth, FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH);

FfxInt32x2 GetFarthestDepthResourceDimensions()
{
	return FfxInt32x2(textureSize(s_fsr3FarthestDepth, 0) );
}

FfxFloat32 LoadFarthestDepth(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3FarthestDepth, iPxPos, 0).x;
}

FfxFloat32 SampleFarthestDepth(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3FarthestDepth, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH)

#if defined(FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH)
IMAGE2D_WO(i_fsr3FarthestDepth, FSR3_FORMAT_R16F, FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH);

void StoreFarthestDepth(FfxInt32x2 iPxPos, FfxFloat32 fDepth)
{
	FSR3_STORE1(i_fsr3FarthestDepth, iPxPos, fDepth);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH)

#if defined(FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH_MIP1)
SAMPLER2D(s_fsr3FarthestDepthMip1, FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH_MIP1);

FfxInt32x2 GetFarthestDepthMip1ResourceDimensions()
{
	return FfxInt32x2(textureSize(s_fsr3FarthestDepthMip1, 0) );
}

FfxFloat32 LoadFarthestDepthMip1(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3FarthestDepthMip1, iPxPos, 0).x;
}

FfxFloat32 SampleFarthestDepthMip1(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3FarthestDepthMip1, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH_MIP1)

#if defined(FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH_MIP1)
IMAGE2D_WO(i_fsr3FarthestDepthMip1, FSR3_FORMAT_R16F, FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH_MIP1);

void StoreFarthestDepthMip1(FfxInt32x2 iPxPos, FfxFloat32 fDepth)
{
	FSR3_STORE1(i_fsr3FarthestDepthMip1, iPxPos, fDepth);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH_MIP1)

#if defined(FSR3UPSCALER_BIND_SRV_CURRENT_LUMA)
SAMPLER2D(s_fsr3CurrentLuma, FSR3UPSCALER_BIND_SRV_CURRENT_LUMA);

FfxFloat32 LoadCurrentLuma(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3CurrentLuma, iPxPos, 0).x;
}

FfxFloat32 SampleCurrentLuma(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3CurrentLuma, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_CURRENT_LUMA)

#if defined(FSR3UPSCALER_BIND_UAV_CURRENT_LUMA)
IMAGE2D_WO(i_fsr3CurrentLuma, FSR3_FORMAT_R16F, FSR3UPSCALER_BIND_UAV_CURRENT_LUMA);

void StoreCurrentLuma(FfxInt32x2 iPxPos, FfxFloat32 fLuma)
{
	FSR3_STORE1(i_fsr3CurrentLuma, iPxPos, fLuma);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_CURRENT_LUMA)

#if defined(FSR3UPSCALER_BIND_SRV_LUMA_INSTABILITY)
SAMPLER2D(s_fsr3LumaInstability, FSR3UPSCALER_BIND_SRV_LUMA_INSTABILITY);

FfxFloat32 SampleLumaInstability(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3LumaInstability, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_LUMA_INSTABILITY)

#if defined(FSR3UPSCALER_BIND_UAV_LUMA_INSTABILITY)
IMAGE2D_WO(i_fsr3LumaInstability, FSR3_FORMAT_R16F, FSR3UPSCALER_BIND_UAV_LUMA_INSTABILITY);

void StoreLumaInstability(FfxInt32x2 iPxPos, FfxFloat32 fLumaInstability)
{
	FSR3_STORE1(i_fsr3LumaInstability, iPxPos, fLumaInstability);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_LUMA_INSTABILITY)

#if defined(FSR3UPSCALER_BIND_SRV_PREVIOUS_LUMA)
SAMPLER2D(s_fsr3PreviousLuma, FSR3UPSCALER_BIND_SRV_PREVIOUS_LUMA);

FfxFloat32 LoadPreviousLuma(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3PreviousLuma, iPxPos, 0).x;
}

FfxFloat32 SamplePreviousLuma(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3PreviousLuma, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_PREVIOUS_LUMA)

#if defined(FSR3UPSCALER_BIND_SRV_NEW_LOCKS)
SAMPLER2D(s_fsr3NewLocks, FSR3UPSCALER_BIND_SRV_NEW_LOCKS);

FfxFloat32 LoadNewLocks(FfxInt32x2 iPxPos)
{
	return texelFetch(s_fsr3NewLocks, iPxPos, 0).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_NEW_LOCKS)

#if defined(FSR3UPSCALER_BIND_UAV_NEW_LOCKS)
IMAGE2D_RW(i_fsr3NewLocks, r32f, FSR3UPSCALER_BIND_UAV_NEW_LOCKS);

FfxFloat32 LoadRwNewLocks(FfxInt32x2 iPxPos)
{
	return FSR3_LOAD(i_fsr3NewLocks, iPxPos).x;
}

void StoreNewLocks(FfxInt32x2 iPxPos, FfxFloat32 newLock)
{
	FSR3_STORE1(i_fsr3NewLocks, iPxPos, newLock);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_NEW_LOCKS)

#if defined(FSR3UPSCALER_BIND_SRV_RECONSTRUCTED_PREV_NEAREST_DEPTH)
USAMPLER2D(s_fsr3ReconstructedPrevNearestDepth, FSR3UPSCALER_BIND_SRV_RECONSTRUCTED_PREV_NEAREST_DEPTH);

FfxFloat32 LoadReconstructedPrevDepth(FfxInt32x2 iPxPos)
{
	return uintBitsToFloat(texelFetch(s_fsr3ReconstructedPrevNearestDepth, iPxPos, 0).x);
}
#endif // defined(FSR3UPSCALER_BIND_SRV_RECONSTRUCTED_PREV_NEAREST_DEPTH)

#if defined(FSR3UPSCALER_BIND_UAV_RECONSTRUCTED_PREV_NEAREST_DEPTH)
UIMAGE2D_RW(i_fsr3ReconstructedPrevNearestDepth, r32ui, FSR3UPSCALER_BIND_UAV_RECONSTRUCTED_PREV_NEAREST_DEPTH);

void StoreReconstructedDepth(FfxInt32x2 iPxSample, FfxFloat32 fDepth)
{
	FfxUInt32 uDepth = floatBitsToUint(fDepth);

#if FFX_FSR3UPSCALER_OPTION_INVERTED_DEPTH
	FSR3_ATOMIC_MAX(i_fsr3ReconstructedPrevNearestDepth, iPxSample, uDepth);
#else
	FSR3_ATOMIC_MIN(i_fsr3ReconstructedPrevNearestDepth, iPxSample, uDepth);
#endif // FFX_FSR3UPSCALER_OPTION_INVERTED_DEPTH
}

void SetReconstructedDepth(FfxInt32x2 iPxSample, FfxUInt32 uValue)
{
	FSR3_USTORE1(i_fsr3ReconstructedPrevNearestDepth, iPxSample, uValue);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_RECONSTRUCTED_PREV_NEAREST_DEPTH)

#if defined(FSR3UPSCALER_BIND_UAV_DILATED_DEPTH)
IMAGE2D_WO(i_fsr3DilatedDepth, r32f, FSR3UPSCALER_BIND_UAV_DILATED_DEPTH);

void StoreDilatedDepth(FfxInt32x2 iPxPos, FfxFloat32 fDepth)
{
	FSR3_STORE1(i_fsr3DilatedDepth, iPxPos, fDepth);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_DILATED_DEPTH)

#if defined(FSR3UPSCALER_BIND_UAV_DILATED_MOTION_VECTORS)
IMAGE2D_WO(i_fsr3DilatedMotionVectors, FSR3_FORMAT_RG16F, FSR3UPSCALER_BIND_UAV_DILATED_MOTION_VECTORS);

void StoreDilatedMotionVector(FfxInt32x2 iPxPos, FfxFloat32x2 fMotionVector)
{
	FSR3_STORE2(i_fsr3DilatedMotionVectors, iPxPos, fMotionVector);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_DILATED_MOTION_VECTORS)

#if defined(FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS)
SAMPLER2D(s_fsr3DilatedMotionVectors, FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS);

FfxFloat32x2 LoadDilatedMotionVector(FfxInt32x2 iPxInput)
{
	return texelFetch(s_fsr3DilatedMotionVectors, iPxInput, 0).xy;
}

FfxFloat32x2 SampleDilatedMotionVector(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3DilatedMotionVectors, fUV).xy;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS)

#if defined(FSR3UPSCALER_BIND_SRV_DILATED_DEPTH)
SAMPLER2D(s_fsr3DilatedDepth, FSR3UPSCALER_BIND_SRV_DILATED_DEPTH);

FfxFloat32 LoadDilatedDepth(FfxInt32x2 iPxInput)
{
	return texelFetch(s_fsr3DilatedDepth, iPxInput, 0).x;
}

FfxFloat32 SampleDilatedDepth(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3DilatedDepth, fUV).x;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_DILATED_DEPTH)

#if defined(FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE)
SAMPLER2D(s_fsr3InputExposure, FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE);

FfxFloat32 Exposure()
{
	FfxFloat32 exposure = texelFetch(s_fsr3InputExposure, FfxInt32x2(0, 0), 0).x;

	if (exposure == 0.0)
	{
		exposure = 1.0;
	}

	return exposure;
}
#endif // defined(FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE)

#if defined(FSR3UPSCALER_BIND_SRV_LANCZOS_LUT)
SAMPLER2D(s_fsr3LanczosLut, FSR3UPSCALER_BIND_SRV_LANCZOS_LUT);
#endif // defined(FSR3UPSCALER_BIND_SRV_LANCZOS_LUT)

FfxFloat32 SampleLanczos2Weight(FfxFloat32 x)
{
#if defined(FSR3UPSCALER_BIND_SRV_LANCZOS_LUT)
	return FSR3_SAMPLE(s_fsr3LanczosLut, FfxFloat32x2(x / 2.0, 0.5) ).x;
#else
	return 0.0;
#endif // defined(FSR3UPSCALER_BIND_SRV_LANCZOS_LUT)
}

#if defined(FSR3UPSCALER_BIND_SRV_DILATED_REACTIVE_MASKS)
SAMPLER2D(s_fsr3DilatedReactiveMasks, FSR3UPSCALER_BIND_SRV_DILATED_REACTIVE_MASKS);

FfxFloat32x4 SampleDilatedReactiveMasks(FfxFloat32x2 fUV)
{
	return FSR3_SAMPLE(s_fsr3DilatedReactiveMasks, fUV);
}
#endif // defined(FSR3UPSCALER_BIND_SRV_DILATED_REACTIVE_MASKS)

#if defined(FSR3UPSCALER_BIND_UAV_DILATED_REACTIVE_MASKS)
IMAGE2D_WO(i_fsr3DilatedReactiveMasks, rgba8, FSR3UPSCALER_BIND_UAV_DILATED_REACTIVE_MASKS);

void StoreDilatedReactiveMasks(FfxInt32x2 iPxPos, FfxFloat32x4 fDilatedReactiveMasks)
{
	FSR3_STORE4(i_fsr3DilatedReactiveMasks, iPxPos, fDilatedReactiveMasks);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_DILATED_REACTIVE_MASKS)

// Frame info is stored as 4x1 r32f texture, texel x holds component x.
#if defined(FSR3UPSCALER_BIND_UAV_FRAME_INFO)
IMAGE2D_RW(i_fsr3FrameInfo, r32f, FSR3UPSCALER_BIND_UAV_FRAME_INFO);

FfxFloat32x4 LoadFrameInfo()
{
	return FfxFloat32x4(
		  FSR3_LOAD(i_fsr3FrameInfo, ivec2(0, 0) ).x
		, FSR3_LOAD(i_fsr3FrameInfo, ivec2(1, 0) ).x
		, FSR3_LOAD(i_fsr3FrameInfo, ivec2(2, 0) ).x
		, FSR3_LOAD(i_fsr3FrameInfo, ivec2(3, 0) ).x
		);
}

void StoreFrameInfo(FfxFloat32x4 fInfo)
{
	FSR3_STORE1(i_fsr3FrameInfo, ivec2(0, 0), fInfo.x);
	FSR3_STORE1(i_fsr3FrameInfo, ivec2(1, 0), fInfo.y);
	FSR3_STORE1(i_fsr3FrameInfo, ivec2(2, 0), fInfo.z);
	FSR3_STORE1(i_fsr3FrameInfo, ivec2(3, 0), fInfo.w);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_FRAME_INFO)

#if defined(FSR3UPSCALER_BIND_SRV_FRAME_INFO)
SAMPLER2D(s_fsr3FrameInfo, FSR3UPSCALER_BIND_SRV_FRAME_INFO);

FfxFloat32x4 FrameInfo()
{
	return FfxFloat32x4(
		  texelFetch(s_fsr3FrameInfo, ivec2(0, 0), 0).x
		, texelFetch(s_fsr3FrameInfo, ivec2(1, 0), 0).x
		, texelFetch(s_fsr3FrameInfo, ivec2(2, 0), 0).x
		, texelFetch(s_fsr3FrameInfo, ivec2(3, 0), 0).x
		);
}
#endif // defined(FSR3UPSCALER_BIND_SRV_FRAME_INFO)

// SPD mips 0-4 are write-only, mip 5 is read back by the last thread group and is kept in separate
// coherent r32ui image with packed half2 values.
#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_0)
IMAGE2D_WO(i_fsr3SpdMip0, FSR3_FORMAT_RG16F, FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_0);
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_0)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_1)
IMAGE2D_WO(i_fsr3SpdMip1, FSR3_FORMAT_RG16F, FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_1);
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_1)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_2)
IMAGE2D_WO(i_fsr3SpdMip2, FSR3_FORMAT_RG16F, FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_2);
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_2)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_3)
IMAGE2D_WO(i_fsr3SpdMip3, FSR3_FORMAT_RG16F, FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_3);
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_3)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_4)
IMAGE2D_WO(i_fsr3SpdMip4, FSR3_FORMAT_RG16F, FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_4);
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_4)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_5)
FSR3_UIMAGE_COHERENT(i_fsr3SpdMip5, r32ui, FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_5);

FfxFloat32x2 RWLoadPyramid(FfxInt32x2 iPxPos, FfxUInt32 index)
{
	if (5u == index)
	{
		return FSR3_UNPACK_HALF2(FSR3_LOAD(i_fsr3SpdMip5, iPxPos).x);
	}

	return FfxFloat32x2(0.0, 0.0);
}

void StorePyramid(FfxInt32x2 iPxPos, FfxFloat32x2 outValue, FfxUInt32 index)
{
#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_0)
	if (0u == index) { FSR3_STORE2(i_fsr3SpdMip0, iPxPos, outValue); }
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_0)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_1)
	if (1u == index) { FSR3_STORE2(i_fsr3SpdMip1, iPxPos, outValue); }
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_1)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_2)
	if (2u == index) { FSR3_STORE2(i_fsr3SpdMip2, iPxPos, outValue); }
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_2)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_3)
	if (3u == index) { FSR3_STORE2(i_fsr3SpdMip3, iPxPos, outValue); }
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_3)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_4)
	if (4u == index) { FSR3_STORE2(i_fsr3SpdMip4, iPxPos, outValue); }
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_4)

	if (5u == index)
	{
		FSR3_USTORE1(i_fsr3SpdMip5, iPxPos, FSR3_PACK_HALF2(outValue) );
	}
}
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_5)

#if defined(FSR3UPSCALER_BIND_UAV_SPD_GLOBAL_ATOMIC)
FSR3_UIMAGE_COHERENT(i_fsr3SpdGlobalAtomic, r32ui, FSR3UPSCALER_BIND_UAV_SPD_GLOBAL_ATOMIC);

void SPD_IncreaseAtomicCounter(inout FfxUInt32 spdCounter)
{
	FSR3_ATOMIC_ADD(i_fsr3SpdGlobalAtomic, ivec2(0, 0), 1u, spdCounter);
}

void SPD_ResetAtomicCounter()
{
	FSR3_USTORE1(i_fsr3SpdGlobalAtomic, ivec2(0, 0), 0u);
}
#endif // defined(FSR3UPSCALER_BIND_UAV_SPD_GLOBAL_ATOMIC)

#include "fsr3upscaler/ffx_fsr3upscaler_common.h"

#endif // CS_FSR3_SH_HEADER_GUARD
