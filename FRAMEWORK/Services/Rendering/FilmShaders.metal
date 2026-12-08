#include <metal_stdlib>
using namespace metal;

static inline float hash21(float2 p) {
    p = fract(p * float2(127.1f, 311.7f));
    p += dot(p, p + 34.53f);
    return fract(p.x * p.y);
}

struct AnalogFilmParams {
    float strength;         // 0...1
    float fade;             // 0...1 matte toe lift
    float highlightRolloff; // 0...1 gentle film shoulder compression
    float grainAmount;      // 0...1 luminance-weighted silver grain
    float4 shadowTint;      // rgb
    float4 highlightTint;   // rgb
    float seed;
};

/// Metal compute kernel modeling analog film chemistry:
/// soft shoulder highlight roll-off, split-tone shadow/highlight cast, matte darkroom fade,
/// and organic luminance-weighted silver grain.
kernel void analogFilmKernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant AnalogFilmParams &p [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;

    uint2 inCoord = min(gid, uint2(max(inTex.get_width(), 1u) - 1u, max(inTex.get_height(), 1u) - 1u));
    float4 rgba = inTex.read(inCoord);
    float3 orig = clamp(rgba.rgb, 0.0f, 1.0f);
    float3 c = orig;

    float luma = dot(c, float3(0.2126f, 0.7152f, 0.0722f));

    // 1. Soft film shoulder highlight compression (prevents harsh digital clipping)
    if (p.highlightRolloff > 0.001f) {
        float shoulder = p.highlightRolloff * 0.42f;
        c = c / (1.0f + shoulder * max(c - 0.58f, 0.0f));
    }

    // 2. Analog shadow / highlight split-tone response
    float shadowMask = pow(1.0f - luma, 1.70f);
    float highMask = pow(luma, 1.55f);
    c = mix(c, c + (p.shadowTint.rgb - float3(0.06f)) * 0.48f, shadowMask * 0.85f);
    c = mix(c, c * mix(float3(1.0f), p.highlightTint.rgb, 0.55f), highMask * 0.90f);

    // 3. Restrained darkroom matte black lift (fade)
    if (p.fade > 0.001f) {
        float lift = p.fade * 0.13f;
        c = lift + c * (1.0f - lift * 0.60f);
    }

    // 4. Fine luminance-weighted analog film grain
    if (p.grainAmount > 0.001f) {
        float2 cell = floor(float2(gid) * 0.75f) + float2(p.seed * 19.0f, p.seed * 37.0f);
        float n1 = hash21(cell);
        float n2 = hash21(cell + float2(13.7f, 29.1f));
        float noise = (n1 + n2 - 1.0f);
        float midtoneWeight = 0.40f + 0.60f * (1.0f - fabs(luma - 0.5f) * 1.75f);
        c += float3(noise * p.grainAmount * 0.115f * midtoneWeight);
    }

    float3 blended = mix(orig, clamp(c, 0.0f, 1.0f), clamp(p.strength, 0.0f, 1.0f));
    outTex.write(float4(blended, rgba.a), gid);
}
