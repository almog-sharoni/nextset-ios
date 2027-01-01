// A little of the Metal language on top of GLM, so that the shader of the 3D bodies runs on a processor. Only what
// BodyShaders uses. Swizzles (.xyz) become function calls: see scripts/body-shader-build.sh.
#pragma once
#define GLM_FORCE_SWIZZLE
#define GLM_ENABLE_EXPERIMENTAL
#include <glm/glm.hpp>
#include <glm/gtc/type_precision.hpp>
#include <algorithm>
#include <cmath>
#include <vector>
typedef unsigned int uint;
typedef unsigned short ushort;
typedef unsigned char uchar;
#define kernel
#define vertex
#define fragment
#define device
#define constant const
#define thread
namespace metal {
using float2 = glm::vec2; using float3 = glm::vec3; using float4 = glm::vec4; using float4x4 = glm::mat4;
using glm::dot; using glm::cross; using glm::length; using glm::normalize; using glm::mix; using glm::smoothstep; using glm::clamp; using glm::reflect;
using glm::max; using glm::min; using glm::pow; using std::sqrt; using std::cos; using std::sin; using std::abs;

// The change of a value from one pixel to the next: the fragment runs for the pixel on the right and the one below first
// (`way` 1 and 2), and the values are kept in the order in which they are asked for.
struct Slopes { int way = 0; size_t at = 0; std::vector<float> right, below; };
inline thread_local Slopes slopes;
inline float fwidth(float x) {
    if (slopes.way == 1) { slopes.right.push_back(x); return 1.0f; }
    if (slopes.way == 2) { slopes.below.push_back(x); return 1.0f; }
    size_t i = slopes.at++;
    return std::abs(slopes.right[i] - x) + std::abs(slopes.below[i] - x);
}
using glm::floor; using glm::fract; using glm::exp; using glm::step; using int2 = glm::ivec2; using uint2 = glm::uvec2;
using uchar2 = glm::u8vec2; using uchar4 = glm::u8vec4; using ushort2 = glm::u16vec2; using ushort4 = glm::u16vec4;
inline float rsqrt(float x) { return 1.0f / std::sqrt(x); }
inline float2 fwidth(float2 x) { return float2(fwidth(x.x), fwidth(x.y)); }
inline float3 fwidth(float3 x) { return float3(fwidth(x.x), fwidth(x.y), fwidth(x.z)); }
// y: Metal's runs down the screen, and "below" is the next row down.
inline float slope(float x, bool down) { if (slopes.way) { fwidth(x); return 0.0f; } size_t i = slopes.at++; return (down ? slopes.below[i] : slopes.right[i]) - x; }
template <class V> V dfdx(V v) { for (int i = 0; i < v.length(); i++) v[i] = slope(v[i], false); return v; }
template <class V> V dfdy(V v) { for (int i = 0; i < v.length(); i++) v[i] = slope(v[i], true); return v; }
struct sampler { template <class... T> constexpr sampler(T...) {} };
namespace mip_filter { enum M { none, linear }; }
struct max_anisotropy { constexpr max_anisotropy(int) {} };
struct level { float l; explicit level(float q) : l(q) {} };
template <class T> struct texture2d {
    struct L { int w, h; std::vector<unsigned char> d; }; std::vector<L>* list = nullptr; int n = 1;
    void set(int w, int h, int channels, const unsigned char* p, bool smaller) {
        n = channels; list = new std::vector<L>; auto& all = *list; all.push_back({w, h, std::vector<unsigned char>(p, p + size_t(w) * h * n)});
        while (smaller && (w > 1 || h > 1)) { const L& a = all.back(); int W = std::max(w / 2, 1), H = std::max(h / 2, 1); L b{W, H, std::vector<unsigned char>(size_t(W) * H * n)};
            for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) for (int c = 0; c < n; c++) { int s = 0; for (int k = 0; k < 4; k++) s += a.d[(size_t(std::min(y * 2 + k / 2, h - 1)) * w + std::min(x * 2 + k % 2, w - 1)) * n + c]; b.d[(size_t(y) * W + x) * n + c] = (s + 2) / 4; }
            all.push_back(b); w = W; h = H; } }
    float4 read(uint2 p) const { const L& a = (*list)[0]; float4 o(0, 0, 0, 1); for (int c = 0; c < n; c++) o[c] = a.d[(size_t(p.y) * a.w + p.x) * n + c] / 255.0f; return o; }
    float4 one(float2 at, int k) const { const L& a = (*list)[k]; float x = at.x * a.w - 0.5f, y = at.y * a.h - 0.5f; int i = (int)std::floor(x), j = (int)std::floor(y); float u = x - i, v = y - j; float4 o(0, 0, 0, 1);
        auto q = [&](int X, int Y, int c) { X = std::clamp(X, 0, a.w - 1); Y = std::clamp(Y, 0, a.h - 1); return a.d[(size_t(Y) * a.w + X) * n + c] / 255.0f; };
        for (int c = 0; c < n; c++) o[c] = glm::mix(glm::mix(q(i, j, c), q(i + 1, j, c), u), glm::mix(q(i, j + 1, c), q(i + 1, j + 1, c), u), v); return o; }
    float4 sample(sampler, float2 at, level l) const { return one(at, (int)l.l); }
    float4 sample(sampler, float2 at) const {      // smooth between two sizes, up to 8 reads along the longer side
        const auto& all = *list; float2 px(0), py(0); for (int c = 0; c < 2; c++) { if (slopes.way) { fwidth(at[c]); } else { size_t i = slopes.at++; px[c] = slopes.right[i] - at[c]; py[c] = slopes.below[i] - at[c]; } }
        if (slopes.way) return float4(0.5f, 0.5f, 0.5f, 1);
        float2 s(all[0].w, all[0].h); float a = glm::length(px * s), b = glm::length(py * s), big = std::max(std::max(a, b), 1e-6f), small = std::max(std::min(a, b), big / 8); int taps = std::clamp((int)std::ceil(big / small), 1, 8);
        float l = std::clamp(std::log2(std::max(small, 1e-6f)), 0.0f, float(all.size() - 1)); int k = (int)l, m = std::min(k + 1, (int)all.size() - 1); float2 along = a > b ? px : py; float4 o(0);
        for (int i = 0; i < taps; i++) { float2 p = at + along * ((i + 0.5f) / taps - 0.5f); o += glm::mix(one(p, k), one(p, m), l - k); } return o / float(taps); }
};

namespace coord { enum C { normalized }; }
namespace address { enum A { clamp_to_edge, repeat }; }
namespace filter { enum F { nearest, linear }; }
namespace compare_func { enum F { less, less_equal }; }
template <class T> struct depth2d {
    int size = 0; const float* d = nullptr;
    float one(int x, int y, float z) const { x = std::clamp(x, 0, size - 1); y = std::clamp(y, 0, size - 1); return z <= d[y * size + x] ? 1.0f : 0.0f; }
    float sample_compare(sampler, float2 at, float z) const {
        float x = at.x * size - 0.5f, y = at.y * size - 0.5f; int i = (int)std::floor(x), j = (int)std::floor(y); float u = x - i, v = y - j;
        return glm::mix(glm::mix(one(i, j, z), one(i + 1, j, z), u), glm::mix(one(i, j + 1, z), one(i + 1, j + 1, z), u), v);
    }
};
}
