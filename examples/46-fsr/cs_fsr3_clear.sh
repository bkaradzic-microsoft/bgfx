/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
#include "bgfx_compute.sh"
#include "cs_fsr3_formats.sh"

// x - value, y - texel x index selects value component (used by 4x1 frame info texture), zw - size.
uniform vec4 u_fsr3Clear[2];

#if FSR3_CLEAR_UINT
UIMAGE2D_WO(i_fsr3Clear, FSR3_CLEAR_FORMAT, 0);
#else
IMAGE2D_WO(i_fsr3Clear, FSR3_CLEAR_FORMAT, 0);
#endif // FSR3_CLEAR_UINT

void clear(ivec2 _pos)
{
	if (any(greaterThanEqual(_pos, ivec2(u_fsr3Clear[1].zw) ) ) )
	{
		return;
	}

	vec4 value = u_fsr3Clear[0];

	if (0.0 != u_fsr3Clear[1].x)
	{
		value = vec4_splat(value[_pos.x & 3]);
	}

#if BGFX_SHADER_LANGUAGE_GLSL
#	if FSR3_CLEAR_UINT
	imageStore(i_fsr3Clear, _pos, floatBitsToUint(value) );
#	else
	imageStore(i_fsr3Clear, _pos, value);
#	endif // FSR3_CLEAR_UINT
#else
	// Direct store, bgfx imageStore has no unorm overloads with DXIL.
#	if FSR3_CLEAR_UINT
	i_fsr3Clear[_pos] = floatBitsToUint(value.FSR3_CLEAR_SWIZZLE);
#	else
	i_fsr3Clear[_pos] = value.FSR3_CLEAR_SWIZZLE;
#	endif // FSR3_CLEAR_UINT
#endif // BGFX_SHADER_LANGUAGE_GLSL
}