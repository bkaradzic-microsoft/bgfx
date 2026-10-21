/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */

#ifndef CS_FSR3_FORMATS_SH_HEADER_GUARD
#define CS_FSR3_FORMATS_SH_HEADER_GUARD

// OpenGL ES 3.1 doesn't require r8, r16f, and rg16f image formats to be supported, fall back to
// formats that are always available there. Texture formats on C++ side must match (see fsr3.cpp).
#if BGFX_SHADER_LANGUAGE_ESSL
#	define FSR3_FORMAT_R8    rgba8
#	define FSR3_FORMAT_R16F  r32f
#	define FSR3_FORMAT_RG16F rgba16f
#else
#	define FSR3_FORMAT_R8    r8
#	define FSR3_FORMAT_R16F  r16f
#	define FSR3_FORMAT_RG16F rg16f
#endif // BGFX_SHADER_LANGUAGE_ESSL

#endif // CS_FSR3_FORMATS_SH_HEADER_GUARD