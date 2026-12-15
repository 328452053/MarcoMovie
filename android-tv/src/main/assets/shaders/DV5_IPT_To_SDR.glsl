//!DESC Dolby Vision Profile 5 IPT-PQ-C2 to BT.709 SDR (Fast GPU Reshaping)
//!HOOK SCALED
//!BIND HOOKED
vec4 hook() {
    vec4 src = HOOKED_tex(HOOKED_pos);
    // Invert full-range BT.709 YCbCr -> RGB applied to raw (I, P, T) planes
    float I =  0.21260000 * src.r + 0.71520000 * src.g + 0.07220000 * src.b;
    float P = -0.11457211 * src.r - 0.38542789 * src.g + 0.50000000 * src.b;
    float T =  0.50000000 * src.r - 0.45415291 * src.g - 0.04584709 * src.b;

    // Ebner-Fairchild / Dolby Vision Profile 5 IPT-PQ-C2 -> PQ-encoded LMS
    vec3 x = clamp(vec3(
        I + 0.097569 * P + 0.205226 * T,
        I - 0.113876 * P + 0.133217 * T,
        I + 0.032615 * P - 0.676887 * T
    ), 0.0, 1.0);

    // Zero-pow rational ST.2084 PQ EOTF -> linear LMS scaled to 250-nit SDR white
    vec3 x2 = x * x;
    vec3 u = (x + 1.8731005 * x2) / max(0.2420636 + 6.6741218 * x - 3.0755229 * x2, vec3(1e-4));
    vec3 u2 = u * u;
    vec3 lms = 219.2805979 * u2 * u2 * u2;

    // Linear LMS -> linear BT.709 RGB
    vec3 rgb = max(vec3(
         6.173363 * lms.x - 5.320381 * lms.y + 0.147018 * lms.z,
        -1.324311 * lms.x + 2.560226 * lms.y - 0.235915 * lms.z,
        -0.011817 * lms.x - 0.264672 * lms.y + 1.276489 * lms.z
    ), vec3(0.0));

    // Hue-preserving smooth highlight roll-off to [0, 1] SDR
    float peak = max(max(rgb.r, rgb.g), rgb.b);
    vec3 sdr = clamp(rgb / (1.0 + peak * 0.65), 0.0, 1.0);

    // Fast BT.1886 gamma encoding (~2.25, max error 0.22/255, zero pow())
    vec3 s2 = sqrt(sdr);
    vec3 s4 = sqrt(s2);
    vec3 s8 = sqrt(s4);
    vec3 outRgb = clamp(
        0.9076615 * s2 + 0.2264903 * s4 - 0.0544641 * s8 - 0.0797662 * s2 * s4,
        0.0,
        1.0
    );
    return vec4(outRgb, src.a);
}
