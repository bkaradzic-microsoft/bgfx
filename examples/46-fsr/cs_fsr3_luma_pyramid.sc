/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_SPD_GLOBAL_ATOMIC   0
#define FSR3UPSCALER_BIND_UAV_FRAME_INFO          1
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_5    2
#define FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH_MIP1 3
#define FSR3UPSCALER_BIND_SRV_CURRENT_LUMA        4
#define FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH      5

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_luma_pyramid.h"

NUM_THREADS(256, 1, 1)
void main()
{
	ComputeAutoExposure(uvec3(gl_WorkGroupID), uint(gl_LocalInvocationIndex) );
}