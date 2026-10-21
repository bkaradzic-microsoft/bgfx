/*
 * Copyright 2026 Branimir Karadzic. All rights reserved.
 * License: https://github.com/bkaradzic/bgfx/blob/master/LICENSE
 */
// Upscaled output and internal upscaled share stage 1, only one is bound depending on sharpening.
#define FSR3UPSCALER_BIND_UAV_INTERNAL_UPSCALED      0
#if !FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING
#	define FSR3UPSCALER_BIND_UAV_UPSCALED_OUTPUT     1
#endif // !FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING
#define FSR3UPSCALER_BIND_UAV_NEW_LOCKS              2
#define FSR3UPSCALER_BIND_SRV_INPUT_EXPOSURE         3
#define FSR3UPSCALER_BIND_SRV_DILATED_REACTIVE_MASKS 4
#define FSR3UPSCALER_BIND_SRV_DILATED_MOTION_VECTORS 5
#define FSR3UPSCALER_BIND_SRV_INTERNAL_UPSCALED      6
#define FSR3UPSCALER_BIND_SRV_FARTHEST_DEPTH_MIP1    7
#define FSR3UPSCALER_BIND_SRV_CURRENT_LUMA           8
#define FSR3UPSCALER_BIND_SRV_LUMA_INSTABILITY       9
#define FSR3UPSCALER_BIND_SRV_INPUT_COLOR            10

#include "cs_fsr3.sh"
#include "fsr3upscaler/ffx_fsr3upscaler_sample.h"
#include "fsr3upscaler/ffx_fsr3upscaler_upsample.h"
#include "fsr3upscaler/ffx_fsr3upscaler_reproject.h"
#include "fsr3upscaler/ffx_fsr3upscaler_accumulate.h"
