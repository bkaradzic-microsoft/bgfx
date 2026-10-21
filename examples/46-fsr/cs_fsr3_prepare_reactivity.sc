/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3UPSCALER_BIND_UAV_DILATED_REACTIVE_MASKS                0
#define FSR3UPSCALER_BIND_UAV_NEW_LOCKS                             1
#define FSR3UPSCALER_BIND_UAV_ACCUMULATION                          2
#define FSR3UPSCALER_BIND_SRV_RECONSTRUCTED_PREV_NEAREST_DEPTH      3
#define FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS                4
#define FSR3UPSCALER_BIND_SRV_DILATED_DEPTH                         5
#define FSR3UPSCALER_BIND_SRV_REACTIVE_MASK                         6
#define FSR3UPSCALER_BIND_SRV_TRANSPARENCY_AND_COMPOSITION_MASK     7
#define FSR3UPSCALER_BIND_SRV_ACCUMULATION                          8
#define FSR3UPSCALER_BIND_SRV_SHADING_CHANGE                        9
#define FSR3UPSCALER_BIND_SRV_CURRENT_LUMA                          10
#define FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE                        11

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_prepare_reactivity.h"

NUM_THREADS(8, 8, 1)
void main()
{
	PrepareReactivity(ivec2(gl_GlobalInvocationID.xy) );
}