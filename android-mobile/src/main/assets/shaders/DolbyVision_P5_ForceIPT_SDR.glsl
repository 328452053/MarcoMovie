// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
//
// Unconditional Dolby Vision Profile 5 (IPT-PQ-C2 -> BT.2390 SDR) GPU Shader for libmpv.
//
// Pure GLSL ES compatible with BOTH legacy vo=gpu (zero libplacebo linearize() dependency) and
// vo=gpu-next when a confirmed Profile 5 stream is decoded with SDR/BT.1886 transfer metadata
// (no downstream PQ EOTF). Inverts BT.709 YCbCr->RGB, converts IPT-PQ-C2 -> LMS_PQ -> linear LMS
// -> linear BT.2020 -> Rec.709 -> BT.2390 EETF (1000 -> 203 nits), and pre-encodes inverse BT.1886.

//!DESC MarcoMovie-DolbyVision-P5-ForceIPT-SDR
//!HOOK MAIN
//!BIND HOOKED

vec4 hook() {
    vec4 texel = HOOKED_mul * vec4(texture(HOOKED_raw, HOOKED_pos));
    vec3 rgb = texel.rgb;

    // 1. Exact inverse of full-range ITU-R BT.709 (Kr=0.2126, Kg=0.7152, Kb=0.0722).
    float I =  0.2126000 * rgb.r + 0.7152000 * rgb.g + 0.0722000 * rgb.b;
    float P = -0.1145721 * rgb.r - 0.3854279 * rgb.g + 0.5000000 * rgb.b;
    float T =  0.5000000 * rgb.r - 0.4541529 * rgb.g - 0.0458471 * rgb.b;

    // 2. Dolby Vision Profile 5 IPT-PQ-C2 -> LMS_PQ.
    vec3 lms_pq = clamp(vec3(
        I + 0.0975689 * P + 0.2052264 * T,
        I - 0.1138765 * P + 0.1332172 * T,
        I + 0.0326151 * P - 0.6768872 * T
    ), 0.0, 1.0);

    // 3. SMPTE ST 2084 PQ EOTF -> linear LMS (normalized so 1.0 = 10,000 nits).
    float m1 = 0.1593017578125;
    float m2 = 78.84375;
    float m1_inv = 6.27739463601533;
    float m2_inv = 0.01268331351566;
    float c1 = 0.8359375;
    float c2 = 18.8515625;
    float c3 = 18.6875;
    vec3 xp = pow(max(lms_pq, vec3(0.0)), vec3(m2_inv));
    vec3 lms = pow(max(xp - vec3(c1), vec3(0.0)) / max(vec3(c2) - vec3(c3) * xp, vec3(1e-6)), vec3(m1_inv));

    // 4. Linear LMS -> linear BT.2020 -> linear Rec.709.
    vec3 rgb2020 = max(vec3(
         3.4366067 * lms.x - 2.5064521 * lms.y + 0.0698454 * lms.z,
        -0.7913296 * lms.x + 1.9836004 * lms.y - 0.1922709 * lms.z,
        -0.0196292 * lms.x - 0.0992136 * lms.y + 1.1188428 * lms.z
    ), vec3(0.0));

    vec3 rgb709 = max(vec3(
         1.6604910 * rgb2020.r - 0.5876411 * rgb2020.g - 0.0728499 * rgb2020.b,
        -0.1245505 * rgb2020.r + 1.1328999 * rgb2020.g - 0.0083494 * rgb2020.b,
        -0.0181508 * rgb2020.r - 0.1005789 * rgb2020.g + 1.1187297 * rgb2020.b
    ), vec3(0.0));

    // 5. ITU-R BT.2390 EETF luminance-preserving HDR -> SDR tone-mapping (1000 -> 203 nits).
    float Y = 0.2126 * rgb709.r + 0.7152 * rgb709.g + 0.0722 * rgb709.b;
    float src_peak = 0.751827;
    float max_lum = 0.772370;
    float ks = 0.658555;
    float ym = pow(max(Y, 0.0), m1);
    float y_pq = pow((c1 + c2 * ym) / (1.0 + c3 * ym), m2);
    float E1 = clamp(y_pq / src_peak, 0.0, 1.0);
    float E2 = E1;
    if (E1 >= ks) {
        float t = (E1 - ks) / (1.0 - ks);
        float t2 = t * t;
        float t3 = t2 * t;
        E2 = (2.0 * t3 - 3.0 * t2 + 1.0) * ks
           + (t3 - 2.0 * t2 + t) * (1.0 - ks)
           + (-2.0 * t3 + 3.0 * t2) * max_lum;
    }
    float e2_xp = pow(max(E2 * src_peak, 0.0), m2_inv);
    float Y_out = pow(max(e2_xp - c1, 0.0) / max(c2 - c3 * e2_xp, 1e-6), m1_inv) * 10000.0;
    float mult = Y > 1e-7 ? (Y_out / (Y * 203.0)) : 0.0;
    vec3 sdr_linear = clamp(rgb709 * mult, 0.0, 1.0);
    return vec4(pow(sdr_linear, vec3(0.4166667)), texel.a);
}
