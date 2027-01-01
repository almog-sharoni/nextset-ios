/// The Metal source of the 3D bodies, compiled when a body is shown for the first time (D-733): kernels of the compute step,
/// equipment, floor, shadow and light in ``common``, the plain surface in ``neutral``.
///
/// The text uses only what `scripts/body-shader-check.sh` can also run on Linux: `.xyz` and the like are only read, never
/// written, and buffers hold `float4`.
public enum BodyShaders {
    public static func source(for look: any BodyLook) -> String { common + look.shader }

    /// Places of the buffers in the compute step. A body file is bound once per section.
    public enum Slot {
        public static let sections: [(BodySection, Int)] = [
            (.restPosition, 0), (.openIndex, 1), (.openPosition, 2), (.correctionIndex, 3), (.correctionShape, 4), (.swellIndex, 5),
            (.swellDirection, 6), (.bone, 7), (.weight, 8), (.neighbourStart, 9), (.neighbour, 10), (.tautIndex, 11), (.tautStrength, 12),
            (.triangle, 13), (.faceStart, 14), (.face, 15),
        ]
        public static let shape = 16, bent = 17, position = 18, normal = 19, pulled = 20, faceNormal = 21
        public static let matrices = 22, shapes = 23, swelling = 24, settings = 25, pass = 26, growIndex = 27, growDirection = 28
    }

    public static let common = """
    #include <metal_stdlib>
    using namespace metal;

    // ---------- The skin: one kernel per pass of docs/BODY_LAYOUT.md. n[0] = threads; a group may be larger than that.

    float3 short3At(device const short* p, uint i) { return float3(float(p[i * 3u]), float(p[i * 3u + 1u]), float(p[i * 3u + 2u])); }

    struct BodySettings { float4 press; float4 flat; };       // flat: left, right, units per metre

    kernel void bodyOpen(device const short* rest [[buffer(0)]], device float4* shape [[buffer(16)]], constant BodySettings& s [[buffer(25)]],
                         constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i < n[0]) { shape[i] = float4(short3At(rest, i) / s.flat.z, 1.0f); }
    }
    kernel void bodyOpenPart(device const short* rest [[buffer(0)]], device const ushort* index [[buffer(1)]], device const short* open [[buffer(2)]],
                             device float4* shape [[buffer(16)]], constant BodySettings& s [[buffer(25)]], constant uint* n [[buffer(26)]],
                             uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        uint v = index[i];
        if ((rest[v * 3u] > 0 ? s.flat.x : s.flat.y) > 0.5f) { shape[v] = float4(short3At(open, i) / s.flat.z, 1.0f); }
    }
    kernel void bodyCopy(device const float4* shape [[buffer(16)]], device float4* bent [[buffer(17)]], constant uint* n [[buffer(26)]],
                         uint i [[thread_position_in_grid]]) {
        if (i < n[0]) { bent[i] = shape[i]; }
    }
    // a, b = first point and first shape of the table, c = shapes, d = first weight.
    kernel void bodyCorrect(device const ushort* index [[buffer(3)]], device const char* offset [[buffer(4)]], device float4* bent [[buffer(17)]],
                            constant float* weight [[buffer(23)]], constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        float3 sum = float3(0.0f);
        uint at = n[2] + i * n[3] * 3u;
        for (uint k = 0u; k < n[3]; k++) {
            sum += float3(float(offset[at]), float(offset[at + 1u]), float(offset[at + 2u])) * weight[n[4] + k];
            at += 3u;
        }
        bent[index[n[1] + i]] += float4(sum, 0.0f);
    }
    // a = first point of the muscle, b = its row in the swellings.
    kernel void bodySwell(device const short* rest [[buffer(0)]], device const ushort* index [[buffer(5)]], device const float* direction [[buffer(6)]],
                          device float4* bent [[buffer(17)]], constant float* amount [[buffer(24)]], constant uint* n [[buffer(26)]],
                          uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        uint q = n[1] + i, v = index[q];
        float share = amount[n[2] * 2u + (rest[v * 3u] > 0 ? 0u : 1u)];
        bent[v] += float4(direction[q * 3u], direction[q * 3u + 1u], direction[q * 3u + 2u], 0.0f) * share;
    }
    // The same for the lists of a look.
    kernel void bodyGrow(device const short* rest [[buffer(0)]], device const ushort* index [[buffer(27)]], device const float4* direction [[buffer(28)]],
                         device float4* bent [[buffer(17)]], constant float* amount [[buffer(24)]], constant uint* n [[buffer(26)]],
                         uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        uint q = n[1] + i, v = index[q];
        bent[v] += float4(direction[q].xyz * amount[n[2] * 2u + (rest[v * 3u] > 0 ? 0u : 1u)], 0.0f);
    }
    kernel void bodySkin(device const uchar* bone [[buffer(7)]], device const uchar* share [[buffer(8)]], device const float4* bent [[buffer(17)]],
                         device float4* position [[buffer(18)]], constant float4* matrix [[buffer(22)]], constant uint* n [[buffer(26)]],
                         uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        float4 p = float4(bent[i].xyz, 1.0f);
        float3 sum = float3(0.0f);
        for (uint k = i * 6u; k < i * 6u + 6u; k++) {
            float w = float(share[k]);
            if (w > 0.0f) {
                uint m = uint(bone[k]) * 3u;
                sum += float3(dot(matrix[m], p), dot(matrix[m + 1u], p), dot(matrix[m + 2u], p)) * w;
            }
        }
        position[i] = float4(sum / 255.0f, 1.0f);
    }
    // a = first point of the list.
    kernel void bodyPull(device const uint* start [[buffer(9)]], device const ushort* to [[buffer(10)]], device const ushort* index [[buffer(11)]],
                         device const float* strength [[buffer(12)]], device const float4* position [[buffer(18)]], device float4* pulled [[buffer(20)]],
                         constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        uint v = index[n[1] + i], from = start[v], end = start[v + 1u];
        float3 sum = float3(0.0f), p = position[v].xyz;
        for (uint e = from; e < end; e++) { sum += position[to[e]].xyz; }
        pulled[i] = float4(p + (sum / float(end - from) - p) * strength[n[1] + i], 1.0f);
    }
    kernel void bodyPut(device const ushort* index [[buffer(11)]], device float4* position [[buffer(18)]], device const float4* pulled [[buffer(20)]],
                        constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i < n[0]) { position[index[n[1] + i]] = pulled[i]; }
    }
    kernel void bodyPress(device const short* rest [[buffer(0)]], device float4* position [[buffer(18)]], constant BodySettings& s [[buffer(25)]],
                          constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        float3 r = short3At(rest, i) / s.flat.z, p = position[i].xyz;
        if (r.y < 0.36f || r.z > 0.0f || abs(p.x) > 0.28f) { return; }
        float dy = p.y - s.press.x, dz = p.z - s.press.y, d = sqrt(dy * dy + dz * dz), inner = s.press.z, wide = s.press.w;
        if (d >= wide || d < 1e-5f) { return; }
        float q = d / wide, k = max(inner + (wide - inner) * q * q * q, d) / d;
        position[i] = float4(p.x, s.press.x + dy * k, s.press.y + dz * k, 1.0f);
    }
    kernel void bodyFace(device const ushort* corner [[buffer(13)]], device const float4* position [[buffer(18)]], device float4* face [[buffer(21)]],
                         constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        float3 a = position[corner[i * 3u]].xyz, b = position[corner[i * 3u + 1u]].xyz, c = position[corner[i * 3u + 2u]].xyz;
        face[i] = float4(cross(b - a, c - a), 0.0f);
    }
    kernel void bodyNormal(device const uint* start [[buffer(14)]], device const ushort* of [[buffer(15)]], device float4* normal [[buffer(19)]],
                           device const float4* face [[buffer(21)]], constant uint* n [[buffer(26)]], uint i [[thread_position_in_grid]]) {
        if (i >= n[0]) { return; }
        float3 sum = float3(0.0f);
        for (uint e = start[i]; e < start[i + 1u]; e++) { sum += face[of[e]].xyz; }
        float l = length(sum);
        normal[i] = l > 0.0f ? float4(sum / l, 0.0f) : float4(0.0f);
    }

    // ---------- The studio: one light for body, equipment and floor. Colours are linear until `screen`.

    struct Studio {
        float4x4 view, sun;
        float4 eye, key, back, side;                          // directions point to the lamps
        float4 keyC, skyC, groundC, rimC;
        float4 answer;                                        // shine, darker edges, strength of the shadow, floor gone at the edge
        float4 floorC;                                        // colour, darkness
        float4 middle;                                        // middle of the scene, half width of the shadow map
        float4 body, shade, shorts, top, hair, sock, shoe, sole, main, helping;
        float4 gear[9];
        float4 rodA[16], rodB[16];                            // a and radius, b
    };
    constexpr sampler shadowSampler(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);

    // Linear light to sRGB, the exact curve: an unlit token comes out as the token.
    float3 screen(float3 c) {
        c = clamp(c, 0.0f, 1.0f);
        float3 low = c * 12.92f, high = 1.055f * pow(max(c, float3(1e-6f)), float3(1.0f / 2.4f)) - 0.055f;
        return float3(c.x <= 0.0031308f ? low.x : high.x, c.y <= 0.0031308f ? low.y : high.y, c.z <= 0.0031308f ? low.z : high.z);
    }
    // 0...1: how much sky a place sees past the limbs. skin = 1 for a place on the body: its own limb does not count.
    float openSky(constant Studio& s, float3 p, float3 n, float skin) {
        float o = 1.0f;
        for (int i = 0; i < 16; i++) {
            float3 a = s.rodA[i].xyz, e = s.rodB[i].xyz - a;
            float r = s.rodA[i].w;
            float3 d = a + e * clamp(dot(p - a, e) / max(dot(e, e), 1e-6f), 0.0f, 1.0f) - p;
            float l = max(length(d), 1e-4f), c = clamp(dot(n, d) / l * 0.85f + 0.15f, 0.0f, 1.0f), q = r / l;
            o *= 1.0f - 0.80f * c * min(q * q, 1.0f) * mix(1.0f, smoothstep(r * 0.86f, r * 1.35f, l), skin);
        }
        return o;
    }
    // 1 = in the light of the lamp. soft: metres.
    float lampAt(constant Studio& s, depth2d<float> map, float3 p, float3 n, float soft) {
        float4 q = s.sun * float4(p + n * 0.016f, 1.0f);
        float2 at = float2(q.x * 0.5f + 0.5f, 0.5f - q.y * 0.5f);
        if (at.x < 0.0f || at.y < 0.0f || at.x > 1.0f || at.y > 1.0f || q.z > 1.0f) { return 1.0f; }
        float sum = 0.0f, r = soft / (2.0f * s.middle.w);
        for (int i = 0; i < 12; i++) {
            float k = float(i), a = k * 2.39996f, d = sqrt((k + 0.5f) / 12.0f) * r;
            sum += map.sample_compare(shadowSampler, at + float2(cos(a), sin(a)) * d, q.z - 0.0012f);
        }
        return sum / 12.0f;
    }
    // A matt surface. deep: its colour in the shade, so that shade stays coloured and never turns grey.
    float3 matt(constant Studio& s, float3 colour, float3 deep, float3 n, float3 v, float open, float sun, float shine) {
        float nl = dot(n, s.key.xyz), nv = clamp(dot(n, v), 0.0f, 1.0f), wrap = clamp((nl + 0.3f) / 1.3f, 0.0f, 1.0f);
        sun = mix(1.0f, sun, s.answer.z);
        float k = wrap * mix(sun, 1.0f, clamp(0.15f - nl * 2.0f, 0.0f, 0.5f));
        float3 sky = mix(s.groundC.xyz, s.skyC.xyz, 0.5f + 0.5f * n.y) * (0.72f + 0.28f * clamp(dot(n, s.side.xyz) * 0.5f + 0.5f, 0.0f, 1.0f)) * open;
        float3 l = sky + s.keyC.xyz * k * mix(0.55f, 1.0f, open);
        float3 c = mix(deep, colour, smoothstep(0.10f, 0.80f, dot(l, float3(0.30f, 0.59f, 0.11f)))) * min(l, float3(1.0f));
        float3 h = normalize(s.key.xyz + v);
        c += s.keyC.xyz * pow(clamp(dot(n, h), 0.0f, 1.0f), 24.0f) * 0.10f * shine * s.answer.x * sun * open;
        float edge = pow(1.0f - nv, 3.0f);
        c += s.rimC.xyz * mix(float3(1.0f), colour * 1.6f, 0.5f) * edge * clamp(dot(n, s.back.xyz) * 0.7f + 0.45f, 0.0f, 1.0f) * open;
        return c * (1.0f - s.answer.y * smoothstep(0.35f, 1.0f, pow(1.0f - nv, 2.2f)));
    }

    // ---------- The body: buffers 1 to 4 are the moved points and normals, ZONE and the working muscles; 5 to 9 belong to the look.

    struct BodyPoint {
        float4 at [[position]];
        float3 p, n;
        float4 zoneA;                                         // shorts, top, hair, sock: -1...1, 0 on the edge
        float4 zoneB;                                         // sole, shoe, main muscle, helping muscle
        float open;
    };
    vertex BodyPoint bodyVertex(uint i [[vertex_id]], constant Studio& s [[buffer(0)]], device const float4* position [[buffer(1)]],
                                device const float4* normal [[buffer(2)]], device const uchar* zone [[buffer(3)]], device const uchar* work [[buffer(4)]]) {
        BodyPoint o;
        o.p = position[i].xyz;
        o.n = normal[i].xyz;
        o.at = s.view * float4(o.p, 1.0f);
        uint z = i * 6u;
        o.zoneA = (float4(float(zone[z]), float(zone[z + 1u]), float(zone[z + 2u]), float(zone[z + 3u])) - 128.0f) / 127.0f;
        o.zoneB = (float4(float(zone[z + 4u]), float(zone[z + 5u]), float(work[i * 2u]), float(work[i * 2u + 1u])) - 128.0f) / 127.0f;
        o.open = openSky(s, o.p, o.n, 1.0f);
        return o;
    }
    struct ShadowPoint { float4 at [[position]]; };
    vertex ShadowPoint bodyShadow(uint i [[vertex_id]], constant Studio& s [[buffer(0)]], device const float4* position [[buffer(1)]]) {
        ShadowPoint o;
        o.at = s.sun * float4(position[i].xyz, 1.0f);
        return o;
    }
    // Inside a zone. The edge is as sharp as the picture allows; `soft`: at least this wide (1 = 3 cm).
    float inside(float d, float soft) { float w = max(fwidth(d), soft); return smoothstep(-w, w, d); }

    // ---------- Equipment

    struct GearPoint { float4 at [[position]]; float3 p, n; float kind; };
    struct GearCorner { float4 place, normal; };
    struct GearPart { float4 r0, r1, r2, more; };
    float3 gearPlace(GearPart g, float4 q) {
        float4 a = float4(q.x, q.y + q.w * g.more.x, q.z, 1.0f);
        return float3(dot(g.r0, a), dot(g.r1, a), dot(g.r2, a));
    }
    vertex GearPoint gearVertex(uint i [[vertex_id]], constant Studio& s [[buffer(0)]], device const GearCorner* corner [[buffer(1)]],
                                device const GearPart* part [[buffer(2)]]) {
        GearPoint o;
        GearCorner c = corner[i];
        GearPart g = part[uint(c.normal.w + 0.5f)];
        float4 n = float4(c.normal.xyz, 0.0f);
        o.p = gearPlace(g, c.place);
        o.n = float3(dot(g.r0, n), dot(g.r1, n), dot(g.r2, n));
        o.kind = g.more.y;
        o.at = s.view * float4(o.p, 1.0f);
        return o;
    }
    vertex ShadowPoint gearShadow(uint i [[vertex_id]], constant Studio& s [[buffer(0)]], device const GearCorner* corner [[buffer(1)]],
                                  device const GearPart* part [[buffer(2)]]) {
        ShadowPoint o;
        o.at = s.sun * float4(gearPlace(part[uint(corner[i].normal.w + 0.5f)], corner[i].place), 1.0f);
        return o;
    }
    fragment float4 gearFragment(GearPoint q [[stage_in]], constant Studio& s [[buffer(0)]], depth2d<float> map [[texture(0)]]) {
        float3 n = normalize(q.n), v = normalize(s.eye.xyz - q.p), c = s.gear[int(q.kind + 0.5f)].xyz;
        float open = mix(1.0f, openSky(s, q.p, n, 0.0f), 0.85f) * mix(0.70f, 1.0f, smoothstep(0.0f, 0.40f, q.p.y));
        float shine = q.kind < 0.5f ? 3.0f : 1.0f;
        return float4(screen(matt(s, c, c * 0.84f, n, v, open, lampAt(s, map, q.p, n, 0.012f), shine)), 1.0f);
    }

    // ---------- Floor: only shade, gone towards the edge. The page shines through, whatever its colour.

    struct FloorPoint { float4 at [[position]]; float3 p; float4 view; };
    vertex FloorPoint floorVertex(uint i [[vertex_id]], constant Studio& s [[buffer(0)]]) {
        FloorPoint o;
        o.p = float3(s.middle.x + (i & 1u ? 2.2f : -2.2f), 0.0f, s.middle.z + (i & 2u ? 2.2f : -2.2f));
        o.at = s.view * float4(o.p, 1.0f);
        o.view = o.at;
        return o;
    }
    // 1 inside, 0 at the edge of the picture: a clear picture on a page must not show its frame.
    float insideFrame(constant Studio& s, FloorPoint q) {
        float2 at = abs(q.view.xy) / q.view.w;
        return mix(1.0f, (1.0f - smoothstep(0.70f, 1.0f, at.x)) * (1.0f - smoothstep(0.84f, 1.0f, at.y)), s.answer.w);
    }
    fragment float4 floorFragment(FloorPoint q [[stage_in]], constant Studio& s [[buffer(0)]], depth2d<float> map [[texture(0)]]) {
        float3 up = float3(0.0f, 1.0f, 0.0f);
        float away = length(float2(q.p.x - s.middle.x, q.p.z - s.middle.z)) / max(s.middle.w, 1.3f);
        if (away >= 1.0f) { return float4(0.0f); }
        float soft = 1.0f - openSky(s, q.p, up, 0.0f), cast = 1.0f - lampAt(s, map, q.p, up, 0.030f);
        float a = (1.0f - (1.0f - 0.95f * soft) * (1.0f - 0.42f * cast)) * s.floorC.w * (1.0f - smoothstep(0.55f, 1.0f, away));
        a *= insideFrame(s, q);
        return float4(screen(s.floorC.xyz) * a, a);
    }

    """

    public static let neutral = """
    // ---------- The plain look: matt, and the working muscles in the colours of the workout.

    fragment float4 neutralBody(BodyPoint q [[stage_in]], constant Studio& s [[buffer(0)]], depth2d<float> map [[texture(0)]]) {
        float3 n = normalize(q.n), v = normalize(s.eye.xyz - q.p);
        float shorts = inside(q.zoneA.x, 0.01f), top = inside(q.zoneA.y, 0.01f), hair = inside(q.zoneA.z, 0.03f), sock = inside(q.zoneA.w, 0.01f);
        float shoe = inside(q.zoneB.y, 0.01f), cloth = max(shorts, top);
        float3 c = mix(s.body.xyz, s.sock.xyz, sock), deep = s.shade.xyz;
        c = mix(c, s.shorts.xyz, shorts);
        c = mix(c, s.top.xyz, top);
        c = mix(c, s.hair.xyz, hair);
        c = mix(c, mix(s.shoe.xyz, s.sole.xyz, inside(q.zoneB.x, 0.01f)), shoe);
        deep = mix(deep, c * 0.7f, max(max(cloth, hair), max(shoe, sock)));
        // The stored distance gives an edge that is the same at every size: 2 mm soft, or one pixel. The main muscle lies above.
        float main = inside(q.zoneB.z, 0.07f), help = inside(q.zoneB.w, 0.07f) * (1.0f - main), all = main + help;
        float3 w = (s.main.xyz * main + s.helping.xyz * help) / max(all, 1e-4f);
        all *= mix(1.0f, 0.92f, cloth);
        c = mix(c, w, all);
        deep = mix(deep, w * 0.72f, all);
        return float4(screen(matt(s, c, deep, n, v, q.open, lampAt(s, map, q.p, n, 0.010f), 1.0f)), 1.0f);
    }

    """
}
