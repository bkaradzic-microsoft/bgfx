/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING 1
#include "cs_fsr3_accumulate.h"

NUM_THREADS(8, 8, 1)
void main()
{
	Accumulate(ivec2(gl_GlobalInvocationID.xy) );
}