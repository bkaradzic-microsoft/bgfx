/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_SPD_GLOBAL_ATOMIC  0
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_0   1
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_1   2
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_2   3
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_3   4
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_4   5
#define FSR3UPSCALER_BIND_UAV_SPD_MIPS_LEVEL_5   6
#define FSR3UPSCALER_BIND_SRV_CURRENT_LUMA       7
#define FSR3UPSCALER_BIND_SRV_PREVIOUS_LUMA      8
#define FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS 9
#define FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE     10

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_shading_change_pyramid.h"

NUM_THREADS(256, 1, 1)
void main()
{
	ComputeShadingChangePyramid(uvec3(gl_WorkGroupID), uint(gl_LocalInvocationIndex) );
}