// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
//
// Unconditional Dolby Vision Profile 5 (IPT-PQ-C2) GPU Color Conversion Shader for libmpv.
//
// Engaged strictly when a confirmed Dolby Vision Profile 5 (IPT-PQ-C2) video stream is active
// WITHOUT libplacebo per-frame RPU reshaping:
//   1. Legacy vo=gpu (e.g. Android 16+ Mali/Immortalis/Kirin GPU-next guard or VO fallback),
//      where mpv core csputils.c lacks IPT-PQ-C2 reshaping and misapplies static YCbCr matrices.
//   2. vo=gpu-next streams where container dvcC declares Profile 5 (IPT-PQ-C2) and VUI declares
//      PQ transfer (linearize(1.0) ~= 49.26 > 2.0), while in-band UNSPEC62 RPU NALs are absent
//      (colormatrix != dolbyvision, e.g. netdisk/remuxed MP4/MKV or transient hardware decode).
//
// When downstream mpv is configured for PQ + BT.2020 (linearize(vec4(1.0)).r > 2.0), this shader
// inverts the misapplied BT.2020-ncl YCbCr->RGB pass, converts IPT-PQ-C2 -> LMS_PQ -> linear LMS
// -> linear BT.2020, and re-encodes with SMPTE ST 2084 PQ OETF so downstream mpv executes its
// native PQ -> BT.2390 (203 nits) -> Rec.709 sRGB tone-mapping pass with zero double-mapping.
// When downstream mpv is in BT.1886 SDR mode (linearize(vec4(1.0)).r <= 2.0), it inverts BT.709
// and completes BT.2390 HDR->SDR tone-mapping directly.

//!DESC MarcoMovie-DolbyVision-P5-Unconditional-IPT-PQ-C2
//!HOOK MAIN
//!BIND HOOKED

vec4 hook() {
    vec4 texel = HOOKED_mul * vec4(textureLod(HOOKED_raw, HOOKED_pos, 0.0));
    vec3 rgb = texel.rgb;
    bool downstream_pq = linearize(vec4(1.0)).r > 2.0;

    // 1. Invert mpv's pre-MAIN YCbCr -> RGB matrix to recover unclamped 10-bit IPT-PQ-C2 (I, P, T).
    float I;
    float P;
    float T;
    if (downstream_pq) {
        // Exact inverse of full-range ITU-R BT.2020-ncl (Kr=0.2627, Kg=0.6780, Kb=0.0593).
        I =  0.2627000 * rgb.r + 0.6780000 * rgb.g + 0.0593000 * rgb.b;
        P = -0.1396301 * rgb.r - 0.3603699 * rgb.g + 0.5000000 * rgb.b;
        T =  0.5000000 * rgb.r - 0.4597857 * rgb.g - 0.0402143 * rgb.b;
    } else {
        // Exact inverse of full-range ITU-R BT.709 (Kr=0.2126, Kg=0.7152, Kb=0.0722).
        I =  0.2126000 * rgb.r + 0.7152000 * rgb.g + 0.0722000 * rgb.b;
        P = -0.1145721 * rgb.r - 0.3854279 * rgb.g + 0.5000000 * rgb.b;
        T =  0.5000000 * rgb.r - 0.4541529 * rgb.g - 0.0458471 * rgb.b;
    }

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

    if (downstream_pq) {
        // 5a. Re-encode linear BT.2020 with SMPTE ST 2084 PQ OETF into HDR10 (BT.2020 + PQ) so
        //     mpv's downstream PQ -> BT.2390 -> BT.709 sRGB stage maps tone & gamut once cleanly.
        vec3 lm = pow(rgb2020, vec3(m1));
        vec3 pq2020 = pow((vec3(c1) + vec3(c2) * lm) / (vec3(1.0) + vec3(c3) * lm), vec3(m2));
        return vec4(clamp(pq2020, 0.0, 1.0), texel.a);
    }

    // 5b. Linear BT.2020 -> linear Rec.709 + BT.2390 EETF (1000 -> 203 nits) for BT.1886 stage.
    vec3 rgb709 = max(vec3(
         1.6604910 * rgb2020.r - 0.5876411 * rgb2020.g - 0.0728499 * rgb2020.b,
        -0.1245505 * rgb2020.r + 1.1328999 * rgb2020.g - 0.0083494 * rgb2020.b,
        -0.0181508 * rgb2020.r - 0.1005789 * rgb2020.g + 1.1187297 * rgb2020.b
    ), vec3(0.0));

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
