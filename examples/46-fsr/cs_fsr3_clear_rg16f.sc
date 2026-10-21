/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#define FSR3_CLEAR_FORMAT FSR3_FORMAT_RG16F
#define FSR3_CLEAR_UINT   0
#define FSR3_CLEAR_SWIZZLE xy
#include "cs_fsr3_clear.sh"

NUM_THREADS(8, 8, 1)
void main()
{
	clear(ivec2(gl_GlobalInvocationID.xy) );
}