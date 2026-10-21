/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_UPSCALED_OUTPUT 0
#define FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE  1
#define FSR3UPSCALER_BIND_SRV_RCAS_INPUT      2

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_rcas.h"

NUM_THREADS(64, 1, 1)
void main()
{
	RCAS(uvec3(gl_LocalInvocationID), uvec3(gl_WorkGroupID), uvec3(gl_GlobalInvocationID) );
}