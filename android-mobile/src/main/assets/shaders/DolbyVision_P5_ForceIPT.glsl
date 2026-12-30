// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
//
// Unconditional Dolby Vision Profile 5 (IPT-PQ-C2 -> HDR10 BT.2020 PQ) GPU Shader for libmpv.
//
// Pure GLSL ES compatible with BOTH legacy vo=gpu (which lacks libplacebo's linearize() macro)
// and vo=gpu-next. Engaged when a confirmed Profile 5 stream has downstream PQ/HDR transfer
// without native libplacebo per-frame RPU reshaping (e.g. Android 16+ Mali/Kirin vo=gpu guard,
// VO fallback, or missing-RPU remuxed streams). Inverts BT.2020-ncl YCbCr->RGB, converts
// IPT-PQ-C2 -> LMS_PQ -> linear LMS -> linear BT.2020, and re-encodes with SMPTE ST 2084 PQ
// OETF so downstream mpv performs native single-pass PQ -> BT.2390 -> BT.709 sRGB tone-mapping.

//!DESC MarcoMovie-DolbyVision-P5-ForceIPT-PQ
//!HOOK MAIN
//!BIND HOOKED

vec4 hook() {
    vec4 texel = HOOKED_mul * vec4(texture(HOOKED_raw, HOOKED_pos));
    vec3 rgb = texel.rgb;

    // 1. Exact inverse of full-range ITU-R BT.2020-ncl (Kr=0.2627, Kg=0.6780, Kb=0.0593).
    float I =  0.2627000 * rgb.r + 0.6780000 * rgb.g + 0.0593000 * rgb.b;
    float P = -0.1396301 * rgb.r - 0.3603699 * rgb.g + 0.5000000 * rgb.b;
    float T =  0.5000000 * rgb.r - 0.4597857 * rgb.g - 0.0402143 * rgb.b;

    // 2. Dolby Vision Profile 5 IPT-PQ-C2 -> LMS_PQ.
    vec3 lms_pq = clamp(vec3(
        I + 0.0975689 * P + 0.2052264 * T,
        I - 0.1138765 * P + 0.1332172 * T,
        I + 0.0326151 * P - 0.6768872 * T
    ), 0.0, 1.0);

    // 3. SMPTE ST 2084 PQ EOTF -> linear LMS (normalized so 1.0 = 10,000 nits).
    float m1 = 0.1593017578125;      // 2610 / 16384
    float m2 = 78.84375;             // (2523 / 4096) * 128
    float m1_inv = 6.27739463601533; // 16384 / 2610
    float m2_inv = 0.01268331351566; // 4096 / (2523 * 128)
    float c1 = 0.8359375;            // 3424 / 4096
    float c2 = 18.8515625;           // (2413 / 4096) * 32
    float c3 = 18.6875;              // (2392 / 4096) * 32
    vec3 xp = pow(max(lms_pq, vec3(0.0)), vec3(m2_inv));
    vec3 lms = pow(max(xp - vec3(c1), vec3(0.0)) / max(vec3(c2) - vec3(c3) * xp, vec3(1e-6)), vec3(m1_inv));

    // 4. Linear LMS -> linear BT.2020 (inverse of Dolby 4% crosstalk LMS matrix).
    vec3 rgb2020 = max(vec3(
         3.4366067 * lms.x - 2.5064521 * lms.y + 0.0698454 * lms.z,
        -0.7913296 * lms.x + 1.9836004 * lms.y - 0.1922709 * lms.z,
        -0.0196292 * lms.x - 0.0992136 * lms.y + 1.1188428 * lms.z
    ), vec3(0.0));

    // 5. Re-encode linear BT.2020 with SMPTE ST 2084 PQ OETF into HDR10 (BT.2020 + PQ).
    vec3 lm = pow(rgb2020, vec3(m1));
    vec3 pq2020 = pow((vec3(c1) + vec3(c2) * lm) / (vec3(1.0) + vec3(c3) * lm), vec3(m2));
    return vec4(clamp(pq2020, 0.0, 1.0), texel.a);
}
