/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_LUMA_HISTORY           0
#define FSR3UPSCALER_BIND_UAV_LUMA_INSTABILITY       1
#define FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE         2
#define FSR3UPSCALER_BIND_SRV_DILATED_REACTIVE_MASKS 3
#define FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS 4
#define FSR3UPSCALER_BIND_SRV_FRAME_INFO             5
#define FSR3UPSCALER_BIND_SRV_LUMA_HISTORY           6
#define FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH_MIP1    7
#define FSR3UPSCALER_BIND_SRV_CURRENT_LUMA           8

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_luma_instability.h"

NUM_THREADS(8, 8, 1)
void main()
{
	LumaInstability(ivec2(gl_GlobalInvocationID.xy) );
}