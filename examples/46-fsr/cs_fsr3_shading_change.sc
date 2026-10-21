/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_SHADING_CHANGE 0
#define FSR3UPSCALER_BIND_SRV_SPD_MIPS       1

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_shading_change.h"

NUM_THREADS(8, 8, 1)
void main()
{
	ShadingChange(ivec2(gl_GlobalInvocationID.xy) );
}