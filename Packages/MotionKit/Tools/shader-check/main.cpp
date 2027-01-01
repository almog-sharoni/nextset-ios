// Runs the shader of the 3D bodies on a processor: first the compute step, whose points are compared with BodyKit's, then
// shadow, body, equipment and floor into a picture. main <scene> <out.ppm> <width> <height> <page colour rrggbb>
#include <thread>
#include "shader.h"
#undef thread
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <map>
#include <string>

using Bytes = std::vector<char>;
static std::vector<std::pair<std::string, Bytes>> blocks;
static const Bytes& get(const char* tag) { for (auto& b : blocks) if (b.first == tag) return b.second; std::fprintf(stderr, "no %s\n", tag); std::exit(1); }
template <class T> static const T* as(const char* tag) { return reinterpret_cast<const T*>(get(tag).data()); }

struct Target { int w, h; std::vector<float> depth; std::vector<float4> colour; };

// Triangles between near and far; S = an array of the numbers of a point, shaded = called for every pixel in front.
template <class P, class Shade> static void draw(Target& t, const std::vector<P>& p, const std::vector<uint>& index, bool cull, bool write, int y0, int y1, Shade shade) {
    for (size_t k = 0; k + 2 < index.size(); k += 3) {
        const P *c[3] = {&p[index[k]], &p[index[k + 1]], &p[index[k + 2]]}; float2 s[3]; float w[3], z[3]; bool out = false;
        for (int i = 0; i < 3; i++) { float4 q = c[i]->at; if (q.w <= 1e-4f) { out = true; break; } w[i] = 1 / q.w; z[i] = q.z * w[i]; s[i] = float2((q.x * w[i] * 0.5f + 0.5f) * t.w, (0.5f - q.y * w[i] * 0.5f) * t.h); }
        if (out) continue;
        float area = (s[1].x - s[0].x) * (s[2].y - s[0].y) - (s[2].x - s[0].x) * (s[1].y - s[0].y);
        if (std::abs(area) < 1e-9f || (cull && area > 0)) continue;      // y runs down: so a triangle seen from the front has a negative area
        int x0 = std::max(0, (int)std::floor(std::min({s[0].x, s[1].x, s[2].x}))), x1 = std::min(t.w - 1, (int)std::ceil(std::max({s[0].x, s[1].x, s[2].x})));
        int b0 = std::max(y0, (int)std::floor(std::min({s[0].y, s[1].y, s[2].y}))), b1 = std::min(y1 - 1, (int)std::ceil(std::max({s[0].y, s[1].y, s[2].y})));
        for (int y = b0; y <= b1; y++) for (int x = x0; x <= x1; x++) {
            auto share = [&](float X, float Y, float* b) { b[0] = ((s[1].x - X) * (s[2].y - Y) - (s[2].x - X) * (s[1].y - Y)) / area; b[1] = ((s[2].x - X) * (s[0].y - Y) - (s[0].x - X) * (s[2].y - Y)) / area; b[2] = 1 - b[0] - b[1]; };
            float b[3]; share(x + 0.5f, y + 0.5f, b); if (b[0] < 0 || b[1] < 0 || b[2] < 0) continue;
            float d = b[0] * z[0] + b[1] * z[1] + b[2] * z[2]; if (d < 0 || d > 1 || d >= t.depth[y * t.w + x]) continue;
            if (write) t.depth[y * t.w + x] = d;
            shade(x, y, c, w, share);
        }
    }
}
template <class P> static P between(const P* const* c, const float* w, const float* b) {
    const int n = sizeof(P) / 4; float q = b[0] * w[0] + b[1] * w[1] + b[2] * w[2]; P out; auto o = reinterpret_cast<float*>(&out);
    for (int i = 0; i < n; i++) o[i] = (b[0] * w[0] * reinterpret_cast<const float*>(c[0])[i] + b[1] * w[1] * reinterpret_cast<const float*>(c[1])[i] + b[2] * w[2] * reinterpret_cast<const float*>(c[2])[i]) / q;
    return out;
}
template <class P, class F> static void colour(Target& t, const std::vector<P>& p, const std::vector<uint>& index, bool cull, bool write, F f) {
    std::vector<std::thread> all; const int n = 8;
    for (int k = 0; k < n; k++) all.emplace_back([&, k] {
        draw(t, p, index, cull, write, t.h * k / n, t.h * (k + 1) / n, [&](int x, int y, const P* const* c, const float* w, auto share) {
            float b[3]; slopes = Slopes(); slopes.way = 1; share(x + 1.5f, y + 0.5f, b); f(between(c, w, b)); slopes.way = 2; share(x + 0.5f, y + 1.5f, b); f(between(c, w, b));
            slopes.way = 0; share(x + 0.5f, y + 0.5f, b); float4 s = f(between(c, w, b)); float4& o = t.colour[y * t.w + x]; o = s + o * (1 - s.w);
        });
    });
    for (auto& q : all) q.join();
}

int main(int argc, char** argv) {
    std::ifstream in(argv[1], std::ios::binary); char tag[5] = {}; uint length;
    while (in.read(tag, 4) && in.read(reinterpret_cast<char*>(&length), 4)) { Bytes b(length); in.read(b.data(), length); blocks.emplace_back(tag, b); }
    const char* file = get("FILE").data(); std::map<uint, const char*> at; for (auto& b : blocks) if (b.first == "SECT") { auto q = reinterpret_cast<const uint*>(b.second.data()); at[q[0]] = file + q[1]; }
    const uint* z = as<uint>("ZOFF"); const uint V = z[1], T = z[2];
    std::vector<float4> shape(V), bent(V), position(V), normal(V), pulled(V), face(T);
    auto sh = [&](int k) { return reinterpret_cast<const short*>(at[k]); }; auto us = [&](int k) { return reinterpret_cast<const ushort*>(at[k]); }; auto fl = [&](int k) { return reinterpret_cast<const float*>(at[k]); };
    auto ui = [&](int k) { return reinterpret_cast<const uint*>(at[k]); }; auto by = [&](int k) { return reinterpret_cast<const uchar*>(at[k]); };
    const auto& S = *as<BodySettings>("SETT"); std::string name;
    for (auto& b : blocks) {
        if (b.first == "PASS") name = b.second.data();
        if (b.first != "NUMB") continue;
        const uint* n = reinterpret_cast<const uint*>(b.second.data());
        // Groups of 64, backwards: more threads than points, and another order.
        for (int i = (int)((n[0] + 63) / 64 * 64) - 1; i >= 0; i--) {
            if (name == "bodyOpen") bodyOpen(sh(0), shape.data(), S, n, i); else if (name == "bodyOpenPart") bodyOpenPart(sh(0), us(1), sh(2), shape.data(), S, n, i);
            else if (name == "bodyCopy") bodyCopy(shape.data(), bent.data(), n, i); else if (name == "bodyCorrect") bodyCorrect(us(3), at[4], bent.data(), as<float>("SHAP"), n, i);
            else if (name == "bodySwell") bodySwell(sh(0), us(5), fl(6), bent.data(), as<float>("SWVA"), n, i);
            else if (name == "bodyGrow") bodyGrow(sh(0), as<ushort>("GROI"), as<float4>("GROD"), bent.data(), as<float>("SWVA"), n, i); else if (name == "bodySkin") bodySkin(by(7), by(8), bent.data(), position.data(), as<float4>("MATR"), n, i);
            else if (name == "bodyPull") bodyPull(ui(9), us(10), us(11), fl(12), position.data(), pulled.data(), n, i); else if (name == "bodyPut") bodyPut(us(11), position.data(), pulled.data(), n, i);
            else if (name == "bodyPress") bodyPress(sh(0), position.data(), S, n, i); else if (name == "bodyFace") bodyFace(us(13), position.data(), face.data(), n, i);
            else if (name == "bodyNormal") bodyNormal(ui(14), us(15), normal.data(), face.data(), n, i); else { std::printf("unknown kernel %s\n", name.c_str()); return 1; }
        }
    }
    const float4 *P = as<float4>("POSI"), *N = as<float4>("NORM"); double far = 0, turn = 0;
    for (uint v = 0; v < V; v++) { far = std::max(far, (double)glm::distance(float3(P[v]), float3(position[v]))); turn = std::max(turn, (double)glm::distance(float3(N[v]), float3(normal[v]))); }
    std::printf("compute step against BodyKit: largest distance %.6f mm, normals %.5f\n", far * 1000, turn);

    const int W = std::atoi(argv[3]), H = std::atoi(argv[4]), A = 2; const auto& s = *as<Studio>("STUD");
    const bool anatomy = std::string(get("LOOK").data()) == "anatomy"; const int side = (int)*as<uint>("SIDE"); const float4* number = as<float4>("NUMS");
    auto count = [&](const char* t, size_t n) { return uint(get(t).size() / n); };
    std::vector<uint> bodyIndex(as<uint>("TRIS"), as<uint>("TRIS") + count("TRIS", 4)); std::vector<const char*> table; for (auto& b : blocks) if (b.first == "TABL") table.push_back(b.second.data());
    texture2d<float> pictures[5]; int k = 0; const uint* size = nullptr; for (auto& b : blocks) { if (b.first == "SIZE") size = reinterpret_cast<const uint*>(b.second.data()); if (b.first == "PICT") { pictures[k].set(size[0], size[1], size[2], reinterpret_cast<const uchar*>(b.second.data()), size[3]); k++; } }
    static_assert(sizeof(AnatomyCorner) == 16 && sizeof(AnatomyHeadCorner) == 80, "sizes"); auto corner = anatomy ? reinterpret_cast<const AnatomyCorner*>(table[0]) : nullptr; auto hair = anatomy ? reinterpret_cast<const AnatomyHeadCorner*>(table[1]) : nullptr;
    const uint points = anatomy ? count("TABL", 16) + uint([&] { size_t n = 0; for (auto& b : blocks) if (b.first == "TABL") n = b.second.size(); return n / 80; }()) : V;
    if (count("STUD", 16) != sizeof(Studio) / 16 || (anatomy && (uint(number[1].w) != count("TABL", 16) || count("NUMS", 16) != 131))) { std::printf("sizes differ\n"); return 1; }
    auto gv = as<GearCorner>("GVER"); auto gp = as<GearPart>("GPAR"); uint G = count("GVER", sizeof(GearCorner)); std::vector<uint> gearIndex(as<uint>("GTRI"), as<uint>("GTRI") + count("GTRI", 4));
    const float4 *moved = position.data(), *turned = normal.data();
    Target map{side, side, std::vector<float>(size_t(side) * side, 1.0f), {}}; std::vector<ShadowPoint> sb(points), sg(G);
    for (uint i = 0; i < points; i++) sb[i] = anatomy ? anatomyShadow(i, s, moved, turned, corner, hair, number) : bodyShadow(i, s, moved); for (uint i = 0; i < G; i++) sg[i] = gearShadow(i, s, gv, gp);
    auto none = [](int, int, auto, auto, auto) {}; draw(map, sb, bodyIndex, false, true, 0, side, none); draw(map, sg, gearIndex, false, true, 0, side, none); depth2d<float> shadow{side, map.depth.data()};
    uint page = std::strtoul(argv[5], nullptr, 16); float4 back((page >> 16) / 255.0f, (page >> 8 & 255) / 255.0f, (page & 255) / 255.0f, 1);
    Target t{W * A, H * A, std::vector<float>(W * H * A * A, 1.0f), std::vector<float4>(W * H * A * A, back)};
    std::vector<GearPoint> gq(G); for (uint i = 0; i < G; i++) gq[i] = gearVertex(i, s, gv, gp);
    std::vector<FloorPoint> fp(4); for (uint i = 0; i < 4; i++) fp[i] = floorVertex(i, s);
    if (anatomy) {
        std::vector<AnatomyPoint> bp(points); for (uint i = 0; i < points; i++) bp[i] = anatomyVertex(i, s, moved, turned, corner, hair, number);
        colour(t, bp, bodyIndex, true, true, [&](AnatomyPoint q) { return anatomyBody(q, s, number, shadow, pictures[0], pictures[1], pictures[2], pictures[3], pictures[4]); });
    } else {
        std::vector<BodyPoint> bp(points); for (uint i = 0; i < points; i++) bp[i] = bodyVertex(i, s, moved, turned, reinterpret_cast<const uchar*>(file + z[0]), as<uchar>("WORK"));
        colour(t, bp, bodyIndex, true, true, [&](BodyPoint q) { return neutralBody(q, s, shadow); });
    }
    colour(t, gq, gearIndex, true, true, [&](GearPoint q) { return anatomy ? anatomyGearFragment(q, s, shadow) : gearFragment(q, s, shadow); });
    if (s.floorC.w > 0) colour(t, fp, {0, 1, 2, 2, 1, 3}, false, false, [&](FloorPoint q) { return anatomy ? anatomyFloorFragment(q, s, shadow) : floorFragment(q, s, shadow); });
    std::ofstream o(argv[2], std::ios::binary); o << "P6\n" << W << " " << H << "\n255\n"; int bad = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { float4 c(0); for (int j = 0; j < A; j++) for (int i = 0; i < A; i++) c += t.colour[(y * A + j) * W * A + x * A + i]; for (int k = 0; k < 3; k++) { if (!std::isfinite(c[k])) { bad++; c[k] = 0; } o.put((char)(int)(c[k] / (A * A) * 255 + 0.5f)); } }
    if (bad) { std::printf("%d numbers of the picture are no numbers\n", bad); return 1; }
    if (!(far < 0.00002)) { std::printf("the compute step is wrong\n"); return 1; }
}
