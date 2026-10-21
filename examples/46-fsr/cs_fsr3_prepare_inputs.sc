/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_DILATED_MOTION_VECTORS           0
#define FSR3UPSCALER_BIND_UAV_DILATED_DEPTH                    1
#define FSR3UPSCALER_BIND_UAV_RECONSTRUCTED_PREV_NEAREST_DEPTH 2
#define FSR3UPSCALER_BIND_UAV_FARTHEST_DEPTH                   3
#define FSR3UPSCALER_BIND_UAV_CURRENT_LUMA                     4
#define FSR3UPSCALER_BIND_SRV_INPUT_MOTION_VECTORS             5
#define FSR3UPSCALER_BIND_SRV_INPUT_DEPTH                      6
#define FSR3UPSCALER_BIND_SRV_INPUT_COLOR                      7

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_prepare_inputs.h"

NUM_THREADS(8, 8, 1)
void main()
{
	PrepareInputs(ivec2(gl_GlobalInvocationID.xy) );
}