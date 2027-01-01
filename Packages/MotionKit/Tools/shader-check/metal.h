// A little of the Metal language on top of GLM, so that the shader of the 3D bodies runs on a processor. Only what
// BodyShaders uses. Swizzles (.xyz) become function calls: see run.sh.
#pragma once
#define GLM_FORCE_SWIZZLE
#define GLM_ENABLE_EXPERIMENTAL
#include <glm/glm.hpp>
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

namespace coord { enum C { normalized }; }
namespace address { enum A { clamp_to_edge, repeat }; }
namespace filter { enum F { nearest, linear }; }
namespace compare_func { enum F { less, less_equal }; }
struct sampler { template <class... T> constexpr sampler(T...) {} };
template <class T> struct depth2d {
    int size = 0; const float* d = nullptr;
    float one(int x, int y, float z) const { x = std::clamp(x, 0, size - 1); y = std::clamp(y, 0, size - 1); return z <= d[y * size + x] ? 1.0f : 0.0f; }
    float sample_compare(sampler, float2 at, float z) const {
        float x = at.x * size - 0.5f, y = at.y * size - 0.5f; int i = (int)std::floor(x), j = (int)std::floor(y); float u = x - i, v = y - j;
        return glm::mix(glm::mix(one(i, j, z), one(i + 1, j, z), u), glm::mix(one(i, j + 1, z), one(i + 1, j + 1, z), u), v);
    }
};
}
