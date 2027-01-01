extension BodyShaders {
    /// The Metal source of ``AnatomyLook``: the GLSL of the page (`anatomy.js`, `head.js`, `studio.js`, and what `stage.js` sets)
    /// line by line. Names of the page stand in the comments, so a change there can be found here. What is in every buffer and
    /// texture: docs/ANATOMY_LAYOUT.md.
    ///
    /// It uses of ``common``: the `Studio` block, `openSky` (= `shade()` of studio.js), `lampAt` (in place of three.js's
    /// `getShadowMask`), `screen` (= `colorspace_fragment`), `ShadowPoint`, and the points of equipment and floor.
    public static let anatomy = """
    // Bindings
    //   buffer 0  Studio                      buffer 5  AnatomyCorner[]       (AnatomyDrawing.corners)
    //   buffer 1  moved points, float4        buffer 6  AnatomyHeadCorner[]   (AnatomyHead.corners(knotUp:))
    //   buffer 2  moved normals, float4       buffer 9  float4[131]           (AnatomyUniforms.numbers)
    //   texture 0 shadow map                  textures 1,2,3 relief   4 fibres   5 head picture
    //   indices   uint32, AnatomyDrawing.triangles, as vertex_id

    // ---------- The block of buffer 9 (`uRelief, uFine, uTense, uNight, uSize, uSides, uLines, cGlow, uMuscle, uEnds`)
    //   [0] relief, fine, tense, night     [1] fibre map size, left works, right works, number of body corners
    //   [2] lines, glow colour (linear; red below 0: the main colour)
    //   [3 + n] muscle n of the fibre map: main, helping, number of fibres, how short it is now
    //   [67 + n] its tendon at the start and at the end, from where to where across it the colour runs out under cloth

    struct AnatomyCorner {                 // 16 bytes
        uchar4 zoneA;                      // shorts, top, hair, sock
        uchar4 zoneB;                      // sole, shoe, face or hair, calm towards the seam of the head
        ushort2 uv;                        // 0...65535
        ushort point;                      // of the body
        ushort right;                      // 1 on the lifter's right
    };
    struct AnatomyHeadCorner {             // 80 bytes
        float4 share, offset, normal, tangent;
        ushort4 at;                        // three points of the body
        ushort2 uv;
        uchar2 hairOwn;
        ushort empty;
    };
    struct AnatomyPoint {
        float4 at [[position]];
        float3 p, n;                       // vP, vN
        float4 zoneA, zoneB;               // vZoneA, vZoneB: -1...1
        float2 uv;                         // vUv
        float open;                        // vOpen
        float right;                       // vRight: 1 on the right, -1 on the left
        float3 side;                       // vT (head only)
        float hair, own;                   // vHair, vOwn (head only)
        float head [[flat]];               // 1: a point of the head
    };

    // ---------- Vertex (anatomy.js AnatomyView, head.js HeadView.update and both vertex shaders)

    vertex AnatomyPoint anatomyVertex(uint i [[vertex_id]], constant Studio& s [[buffer(0)]], device const float4* position [[buffer(1)]],
                                      device const float4* normal [[buffer(2)]], device const AnatomyCorner* corner [[buffer(5)]],
                                      device const AnatomyHeadCorner* head [[buffer(6)]], constant float4* number [[buffer(9)]]) {
        AnatomyPoint o;
        uint bodyCorners = uint(number[1].w);
        o.side = float3(0.0f, 0.0f, 0.0f);
        o.hair = 0.0f;
        o.own = 0.0f;
        o.zoneA = float4(0.0f, 0.0f, 0.0f, 0.0f);
        o.zoneB = float4(0.0f, 0.0f, 0.0f, 0.0f);
        o.right = -1.0f;
        if (i < bodyCorners) {
            AnatomyCorner c = corner[i];
            o.p = position[c.point].xyz;
            o.n = normalize(normal[c.point].xyz);
            o.zoneA = float4(float(c.zoneA.x), float(c.zoneA.y), float(c.zoneA.z), float(c.zoneA.w)) / 255.0f * 2.0f - 1.0f;
            o.zoneB = float4(float(c.zoneB.x), float(c.zoneB.y), float(c.zoneB.z), float(c.zoneB.w)) / 255.0f * 2.0f - 1.0f;
            o.uv = float2(float(c.uv.x), float(c.uv.y)) / 65535.0f;
            o.right = c.right != 0 ? 1.0f : -1.0f;
            o.head = 0.0f;
        } else {
            // head.js update(): the point hangs on a triangle of the body.
            AnatomyHeadCorner h = head[i - bodyCorners];
            uint a = h.at.x, b = h.at.y, d = h.at.z;
            float u = h.share.x, v = h.share.y, w = h.share.z;
            float3 n = normalize(normal[a].xyz * u + normal[b].xyz * v + normal[d].xyz * w);
            float3 t = position[b].xyz - position[a].xyz;
            t = normalize(t - n * dot(t, n));
            float3 side = cross(n, t);
            o.p = position[a].xyz * u + position[b].xyz * v + position[d].xyz * w + t * h.offset.x + side * h.offset.y + n * h.offset.z;
            o.n = normalize(t * h.normal.x + side * h.normal.y + n * h.normal.z);
            o.side = t * h.tangent.x + side * h.tangent.y + n * h.tangent.z;
            o.uv = float2(float(h.uv.x), float(h.uv.y)) / 65535.0f;
            o.hair = float(h.hairOwn.x) / 255.0f * 2.0f - 1.0f;
            o.own = float(h.hairOwn.y) / 255.0f;
            o.head = 1.0f;
        }
        o.at = s.view * float4(o.p, 1.0f);
        o.open = openSky(s, o.p, o.n, 1.0f);                                   // vOpen = shade(vP, vN, 1.0)
        return o;
    }

    vertex ShadowPoint anatomyShadow(uint i [[vertex_id]], constant Studio& s [[buffer(0)]], device const float4* position [[buffer(1)]],
                                     device const float4* normal [[buffer(2)]], device const AnatomyCorner* corner [[buffer(5)]],
                                     device const AnatomyHeadCorner* head [[buffer(6)]], constant float4* number [[buffer(9)]]) {
        uint bodyCorners = uint(number[1].w);
        float3 p;
        if (i < bodyCorners) {
            p = position[corner[i].point].xyz;
        } else {
            AnatomyHeadCorner h = head[i - bodyCorners];
            uint a = h.at.x, b = h.at.y, d = h.at.z;
            float3 n = normalize(normal[a].xyz * h.share.x + normal[b].xyz * h.share.y + normal[d].xyz * h.share.z);
            float3 t = position[b].xyz - position[a].xyz;
            t = normalize(t - n * dot(t, n));
            p = position[a].xyz * h.share.x + position[b].xyz * h.share.y + position[d].xyz * h.share.z
                + t * h.offset.x + cross(n, t) * h.offset.y + n * h.offset.z;
        }
        ShadowPoint o;
        o.at = s.sun * float4(p, 1.0f);
        return o;
    }

    // ---------- The light (studio.js LIGHT_GLSL)

    // smoothstep that may also fall (edge0 > edge1), which Metal leaves undefined for its own.
    float anatomyStep(float edge0, float edge1, float x) {
        float t = clamp((x - edge0) / (edge1 - edge0), 0.0f, 1.0f);
        return t * t * (3.0f - 2.0f * t);
    }
    float anatomyGgx(float nh, float a) {                                       // ggx
        float d = (nh * a - nh) * nh + 1.0f;
        return a / (d * d + 1e-5f);
    }
    float anatomyLamp(float3 R, float3 L, float size, float soft) {             // lamp: a big soft lamp seen in the surface
        return smoothstep(size - soft, size + soft, dot(R, L));
    }
    float3 anatomyStudio(constant Studio& s, float3 colour, float3 deep, float3 N, float3 G, float3 V, float open, float sun,
                         float gloss, float3 F, float silk) {                   // studio
        float3 uKey = s.key.xyz, uBack = s.back.xyz, uSide = s.side.xyz, uKeyC = s.keyC.xyz;
        float nl = dot(N, uKey), nv = clamp(dot(N, V), 0.0f, 1.0f), wrap = clamp((nl + 0.30f) / 1.30f, 0.0f, 1.0f);
        sun = mix(1.0f, sun, s.answer.z);                                       // uShade
        float k = wrap * mix(sun, 1.0f, clamp(-nl * 2.0f + 0.15f, 0.0f, 0.5f));
        float sky = 0.5f + 0.5f * N.y;
        float3 amb = mix(s.groundC.xyz, s.skyC.xyz, sky) * (0.72f + 0.28f * clamp(dot(N, uSide) * 0.5f + 0.5f, 0.0f, 1.0f)) * open;
        float3 l = amb + uKeyC * k * mix(0.55f, 1.0f, open);
        float lum = dot(l, float3(0.30f, 0.59f, 0.11f));
        float3 c = mix(deep, colour, smoothstep(0.10f, 0.85f, lum)) * l;        // the shade keeps the colour full, never grey
        float3 R = reflect(-V, N);
        float fr = 0.04f + 0.96f * pow(1.0f - nv, 5.0f);
        float spot = anatomyLamp(R, uKey, 0.86f, 0.13f) * 0.9f * sun
            + anatomyLamp(R, normalize(uBack + float3(0.0f, 0.3f, 0.0f)), 0.80f, 0.18f) * 0.5f;     // s
        float3 H = normalize(uKey + V);
        spot += anatomyGgx(max(dot(N, H), 0.0f), 0.10f) * 0.10f * sun;
        float plain = spot * (0.055f + fr * 0.55f) * gloss;
        float th = dot(F, H), al = pow(max(0.0f, 1.0f - th * th), 4.0f) * clamp(nl * 1.6f + 0.2f, 0.0f, 1.0f) * sun;   // light along the fibres, like on silk
        c += uKeyC * (plain + silk * al * 0.06f) * s.answer.x * open;          // uSpec
        float rim = pow(1.0f - clamp(dot(G, V), 0.0f, 1.0f), 3.0f), b = clamp(dot(N, uBack) * 0.7f + 0.45f, 0.0f, 1.0f);
        c += s.rimC.xyz * mix(float3(1.0f, 1.0f, 1.0f), colour * 1.6f, 0.5f) * rim * b * open;
        return c * (1.0f - s.answer.y * smoothstep(0.35f, 1.0f, pow(1.0f - clamp(dot(G, V), 0.0f, 1.0f), 2.2f)));      // uEdge
    }
    // The shadow of the page: PCF with radius 5 texels of a 2048 map over 2.5 m, about 6 mm (stage.js: bias -0.0008,
    // normal bias 0.022).
    constant float anatomyShadowSoft = 0.006f;

    // ---------- Muscles (anatomy.js FRAGMENT)

    constexpr sampler anatomyPicture(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear, max_anisotropy(8));

    float anatomyInside(float d) {                                              // inside
        float w = max(fwidth(d), 0.0025f);
        return smoothstep(-w, w, d);
    }
    float anatomyHash(float n) { return fract(sin(n * 12.9898f) * 43758.5453f); }
    float anatomyNoise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3.0f - 2.0f * f);
        float n = i.x + i.y * 57.0f;
        return mix(mix(anatomyHash(n), anatomyHash(n + 1.0f), f.x), mix(anatomyHash(n + 57.0f), anatomyHash(n + 58.0f), f.x), f.y);
    }
    // Four bilinear reads that together round over 4 x 4 texels (SOFT).
    float anatomySoft(texture2d<float> t, float2 g0, float2 g1, float2 h0, float2 h1) {
        return g0.y * (g0.x * t.sample(anatomyPicture, h0, level(0.0f)).r + g1.x * t.sample(anatomyPicture, float2(h1.x, h0.y), level(0.0f)).r)
            + g1.y * (g0.x * t.sample(anatomyPicture, float2(h0.x, h1.y), level(0.0f)).r + g1.x * t.sample(anatomyPicture, h1, level(0.0f)).r);
    }
    // The relief. Seen from very near it is rounded over 4 x 4 texels, so that lines stay lines and show no steps.
    float3 anatomyCarved(texture2d<float> r0, texture2d<float> r1, texture2d<float> r2, float2 uv, float uSize) {       // carved
        float3 r = float3(r0.sample(anatomyPicture, uv).r, r1.sample(anatomyPicture, uv).r, r2.sample(anatomyPicture, uv).r);
        float size = uSize * 2.0f;
        float2 st = uv * size, e = fwidth(st);
        float k = 1.0f - smoothstep(0.45f, 1.1f, max(e.x, e.y));
        if (k <= 0.0f) { return r; }
        st = st - 0.5f;
        float2 f = fract(st), b = floor(st), g = 1.0f - f;
        float2 w0 = g * g * g / 6.0f, w1 = (4.0f - 6.0f * f * f + 3.0f * f * f * f) / 6.0f;                          // cubic
        float2 w2 = (4.0f - 6.0f * g * g + 3.0f * g * g * g) / 6.0f, w3 = f * f * f / 6.0f;
        float2 g0 = w0 + w1, g1 = w2 + w3, h0 = (b - 0.5f + w1 / g0) / size, h1 = (b + 1.5f + w3 / g1) / size;
        float3 q = float3(anatomySoft(r0, g0, g1, h0, h1), anatomySoft(r1, g0, g1, h0, h1), anatomySoft(r2, g0, g1, h0, h1));
        return mix(r, q, k);
    }
    // Fibre map at this place. The four texels around it know their muscle and their way to the edge; with a sign for each
    // side the edge lies between texels as a clean line. Gives the muscle, how far along (t) and across (a), how the latter
    // changes (da), whether working muscles cover the place (cover), the way to their border (reach, mm, with a sign) and the
    // way to the next groove (e, mm). `wide`: length(fwidth(vP)), taken by the caller, outside every branch.
    int anatomyFibre(texture2d<float> fibres, texture2d<float> groove, constant float4* number, float2 uv, float side, float wide,
                     thread float& t, thread float& a, thread float2& da, thread float& cover, thread float& reach,
                     thread float& e) {                                          // fibre
        float uSize = number[1].x;
        float2 st = uv * uSize - 0.5f, f = fract(st);
        int2 p = int2(floor(st)), o[4];
        o[0] = int2(0, 0); o[1] = int2(1, 0); o[2] = int2(0, 1); o[3] = int2(1, 1);
        float4 q[4];
        float w[4], A[4], D[4];
        int n[4];
        bool work[4];
        w[0] = (1.0f - f.x) * (1.0f - f.y); w[1] = f.x * (1.0f - f.y); w[2] = (1.0f - f.x) * f.y; w[3] = f.x * f.y;
        cover = 0.0f;
        float part = 0.0f;
        int last = int(uSize) - 1;
        for (int i = 0; i < 4; i++) {
            int2 at = p + o[i];
            // texelFetch: read, never sampled. Outside the picture is clamped here; GL gives zero, and nothing is drawn there.
            q[i] = fibres.read(uint2(uint(clamp(at.x, 0, last)), uint(clamp(at.y, 0, last)))) * 255.0f;
            n[i] = int(q[i].x + 0.5f);
            A[i] = (q[i].z * 256.0f + q[i].w) / 65535.0f * 1.5f - 0.25f;
            float2 k = number[3 + n[i]].xy;
            work[i] = (k.x + k.y) * side > 0.5f;
            float2 mid = (float2(float(at.x), float(at.y)) + 0.5f) / uSize;
            D[i] = groove.sample(anatomyPicture, mid, level(0.0f)).r * 12.0f + 0.12f;
            cover += w[i] * (work[i] ? D[i] : -D[i]);
            part += work[i] ? w[i] : 0.0f;
        }
        reach = cover;
        bool on = cover > 0.0f;
        float best = -1.0f;
        int id = 0;
        for (int i = 0; i < 4; i++) {
            if (work[i] == on && w[i] > best) { best = w[i]; id = n[i]; }
        }
        float sum = 0.0f, next = -1.0f;                                         // s
        int other = id;
        for (int i = 0; i < 4; i++) {
            sum += n[i] == id ? w[i] * D[i] : -w[i] * D[i];
            if (n[i] != id && work[i] == on && w[i] > next) { next = w[i]; other = n[i]; }
        }
        if (sum < 0.0f && other != id) { id = other; }
        float2 spread = fwidth(uv);                                             // computed before the branch
        float mm = length(spread) * uSize;
        if (n[0] != n[1] || n[0] != n[2] || n[0] != n[3]) { e = mix(abs(sum), e, smoothstep(0.35f, 0.9f, mm)); }
        cover = part > 0.9999f ? 1.0f : part < 0.0001f ? 0.0f
            : mix(smoothstep(-0.6f, 0.6f, cover / max(wide * 1000.0f, 0.15f)), smoothstep(0.2f, 0.8f, part), smoothstep(0.5f, 1.2f, mm));
        sum = 0.0f; t = 0.0f; a = 0.0f;
        for (int i = 0; i < 4; i++) {
            if (n[i] == id) { float v = w[i] + 1e-3f; sum += v; t += v * q[i].y; a += v * A[i]; }
        }
        t = t / sum / 255.0f * 1.4f - 0.2f;
        a /= sum;
        float2 d = float2(0.0f, 0.0f);
        if (n[0] == id && n[1] == id) { d.x += (A[1] - A[0]) * (1.0f - f.y + 0.01f); }
        if (n[2] == id && n[3] == id) { d.x += (A[3] - A[2]) * (f.y + 0.01f); }
        if (n[0] == id && n[2] == id) { d.y += (A[2] - A[0]) * (1.0f - f.x + 0.01f); }
        if (n[1] == id && n[3] == id) { d.y += (A[3] - A[1]) * (f.x + 0.01f); }
        da = d;
        return id;
    }

    // ---------- Fragment: body (anatomy.js) and head (head.js)

    fragment float4 anatomyBody(AnatomyPoint v [[stage_in]], constant Studio& s [[buffer(0)]], constant float4* number [[buffer(9)]],
                                depth2d<float> map [[texture(0)]], texture2d<float> relief0 [[texture(1)]],
                                texture2d<float> relief1 [[texture(2)]], texture2d<float> relief2 [[texture(3)]],
                                texture2d<float> fibres [[texture(4)]], texture2d<float> headMap [[texture(5)]]) {
        float uRelief = number[0].x, uFine = number[0].y, uTense = number[0].z, uNight = number[0].w, uSize = number[1].x, uLines = number[2].x;
        float2 uSides = number[1].yz;
        float3 cBody = s.body.xyz, cDeep = s.shade.xyz, cCloth = s.shorts.xyz, cHair = s.hair.xyz, cSock = s.sock.xyz;
        float3 cShoe = s.shoe.xyz, cSole = s.sole.xyz, cMain = s.main.xyz, cHelping = s.helping.xyz;
        float3 cGlow = number[2].y < 0.0f ? cMain : number[2].yzw;
        float3 G = normalize(v.n), V = normalize(s.eye.xyz - v.p), N = G;

        // Everything that takes differences between neighbouring pixels stands here, before any branch. Metal's y on the
        // screen runs the other way than GL's; T and B below come out the same either way.
        float3 q0 = dfdx(v.p), q1 = dfdy(v.p);
        float2 s0 = dfdx(v.uv), s1 = dfdy(v.uv);
        float wide = length(fwidth(v.p));
        float sun = mix(1.0f, lampAt(s, map, v.p, G, anatomyShadowSoft), 0.5f); // getShadowMask, half on body and head

        if (v.head > 0.5f) {                                                    // head.js, fragment shader
            float3 m = headMap.sample(anatomyPicture, v.uv).rgb;
            float3 T = normalize(v.side - G * dot(G, v.side)), B = cross(G, T);
            float iris = anatomyStep(0.30f, 0.14f, m.z);
            float mb = max(m.z, iris * 0.8f);                                   // m.b
            float hairH = smoothstep(-0.04f, 0.10f, v.hair + (mb - 0.8f) * 0.25f) * v.own;
            float2 d = (m.xy * 2.0f - 1.0f) * v.own * mix(0.9f, 1.9f, hairH);
            float3 nh = normalize(G + T * d.x + B * d.y);
            float cav = mix(1.0f, mb, v.own);
            float3 c = cBody * 0.985f, deep = cDeep;
            c = mix(c, cHair * (0.62f + 0.55f * smoothstep(0.45f, 1.0f, cav) + 0.5f * dot(d, float2(0.5f, 0.8f))), hairH);
            c = mix(c, cHair * 1.15f, iris * 0.86f);
            deep = mix(deep, c * 0.66f, max(hairH, iris));
            float grooveH = (1.0f - smoothstep(0.35f, 0.95f, cav)) * (1.0f - hairH);
            c = mix(c, deep, grooveH * 0.55f);
            float3 lit = anatomyStudio(s, c, deep, nh, G, V, v.open * mix(0.62f, 1.0f, cav), sun, mix(0.55f, 0.6f, hairH), float3(0.0f, 1.0f, 0.0f), 0.0f);
            return float4(screen(lit), 1.0f);
        }

        float open = v.open;
        // Directions of the picture on the skin.
        float3 c1 = cross(q1, G), c0 = cross(G, q0), T = c1 * s0.x + c0 * s1.x, B = c1 * s0.y + c0 * s1.y;
        float k = rsqrt(max(max(dot(T, T), dot(B, B)), 1e-20f)) * (dot(cross(q0, q1), G) < 0.0f ? -1.0f : 1.0f);
        T *= k;
        B *= k;
        float3 rel = anatomyCarved(relief0, relief1, relief2, v.uv, uSize);
        float calm = clamp(v.zoneB.w * 0.5f + 0.5f, 0.0f, 1.0f);
        rel = mix(rel, float3(0.5f, 0.5f, 1.0f), calm);
        float t = 0.0f, a = 0.0f, over = 0.0f, reach = 0.0f, side = v.right > 0.0f ? uSides.y : uSides.x;
        float2 da = float2(0.0f, 0.0f);
        float e = rel.z * 12.0f;
        int id = anatomyFibre(fibres, relief2, number, v.uv, side, wide, t, a, da, over, reach, e);
        float4 m = number[3 + id];
        m.x *= side;
        m.y *= side;
        float widthA = fwidth(a);                                               // before the branch below
        float cloth = max(anatomyInside(v.zoneA.x), anatomyInside(v.zoneA.y)), face = step(0.0f, v.zoneB.z);
        float strand = clamp(rel.z, 0.0f, 1.0f), hair = smoothstep(-0.03f, 0.05f, v.zoneA.z + (strand - 0.5f) * 0.16f * face);
        float shoe = step(0.0f, v.zoneB.y), sock = anatomyInside(v.zoneA.w), cover = over, work = max(m.x, m.y);
        float under = cloth * (1.0f - work);                                    // cloth hides muscles that rest
        float worn = cloth * work;                                              // a working muscle colours the cloth over it: softer border, no fibres, soft folds
        cover = mix(cover, smoothstep(-5.0f, 2.5f, reach), cloth);
        float2 slope = (rel.xy * 2.0f - 1.0f) * uRelief * mix(1.0f, 0.22f, under) * mix(1.0f, 0.55f, worn) * (1.0f + 0.25f * m.x * uTense);
        float groove = exp(-e * e / 3.2f) * mix(uLines * uLines, uLines, work);
        groove *= mix(1.0f, 0.15f, under) * mix(1.0f, 0.45f, worn);
        float ink = groove * face * (1.0f - hair) * step(v.zoneA.z, -0.12f);
        float seam = groove * shoe;
        groove *= 1.0f - max(face, shoe);
        // Fibres: long bundles that lie side by side; along the muscle they get shorter and longer with the movement.
        float ends = smoothstep(-0.02f, 0.15f, t) * anatomyStep(1.02f, 0.85f, t), tt = 0.5f + (t - 0.5f) / m.w, line = 0.0f, tone = 0.0f, streak = 0.0f;
        float3 along = float3(0.0f, 1.0f, 0.0f);
        float fine = 0.0f;
        if (id > 0 && m.z > 0.0f) {
            float x = a * m.z + 0.9f * (anatomyNoise(float2(a * m.z * 0.22f + float(id) * 7.0f, tt * 5.0f)) - 0.5f), fw = widthA * m.z;
            fine = (1.0f - smoothstep(0.16f, 0.50f, fw)) * uFine * mix(1.0f, 0.12f, under) * mix(1.0f, 0.25f, worn) * (0.30f + 0.70f * work);
            float c = floor(x), f = fract(x), g = 2.0f * f - 1.0f, r = anatomyHash(c + float(id) * 31.0f);
            line = -g * abs(g) * (0.65f + 0.5f * r);
            tone = pow(abs(g), 5.0f);
            float x2 = x * 3.0f + 0.8f * anatomyNoise(float2(c, tt * 9.0f)), g2 = 2.0f * fract(x2) - 1.0f, f2 = 1.0f - smoothstep(0.25f, 0.65f, fw * 3.0f);
            line += -g2 * 0.35f * f2;
            tone += 0.35f * pow(abs(g2), 3.0f) * f2;
            streak = (r - 0.5f) * 0.5f + (anatomyNoise(float2(c * 3.7f, tt * 7.0f + r * 9.0f)) - 0.5f);
            float3 dir = T * da.x + B * da.y;
            float l = length(dir);
            dir = l > 1e-6f ? dir / l : T;
            along = normalize(cross(dir, G));
            fine *= smoothstep(0.0f, 2.2f, e);
            N = normalize(G + T * slope.x + B * slope.y - dir * (-line) * fine * mix(0.13f, 0.34f, work) * (0.8f + 0.4f * uTense * m.x));
        } else {
            N = normalize(G + T * slope.x + B * slope.y);
        }
        // Colour.
        float flesh = id > 0 ? smoothstep(0.3f, 2.5f, e) * ends : 0.0f;
        float3 c = cBody * (1.0f + 0.035f * flesh - 0.03f), deep = mix(cDeep, cMain, 0.06f);
        c *= 1.0f + streak * fine * 0.10f;
        c = mix(c, cSock, sock);
        c = mix(c, cHair * (0.55f + 0.95f * strand), hair);
        c = mix(c, cCloth, cloth);
        c = mix(c, mix(cShoe, cSole, anatomyInside(v.zoneB.x)), shoe);
        deep = mix(deep, c * 0.66f, max(max(cloth, hair), max(shoe, sock)));
        float4 en = number[67 + id];
        float frayed = (anatomyHash(floor(a * m.z) + 3.0f) - 0.5f) * 0.012f;
        float tendon = smoothstep(-0.02f, max(en.x, 0.001f), t + frayed) * anatomyStep(1.02f, 1.0f - max(en.y, 0.001f), t + frayed);
        float veil = 1.0f - cloth * smoothstep(en.z, en.w, a), on = cover * mix(0.50f * (1.0f - cloth * step(0.2f, en.x)), 1.0f, tendon) * veil;
        groove *= veil;
        tone *= veil;
        float mainShare = m.x * on, help = m.y * on * (1.0f - m.x);             // main_, help
        float3 cm = mix(cMain, cGlow, 0.08f + 0.24f * smoothstep(-0.1f, 0.9f, dot(N, s.key.xyz))) * (0.86f + 0.20f * uTense);
        float3 ch = mix(cMain, cHelping, 0.88f + 0.12f * uLines);
        cm *= 1.0f + streak * fine * 0.22f;
        ch *= 1.0f + streak * fine * 0.12f;
        float w = clamp(mainShare + help, 0.0f, 1.0f) * mix(1.0f, 0.78f, cloth);
        float3 wc = (cm * mainShare + ch * help) / max(mainShare + help, 1e-4f);
        c = mix(c, wc * (1.0f + 0.30f * uNight), w);
        deep = mix(deep, (cMain * 0.44f * m.x + ch * 0.84f * (1.0f - m.x)) * (1.0f + 0.5f * uNight), w);
        float edge = min(abs(v.zoneA.x), abs(v.zoneA.y)) * 30.0f / 1.5f;
        float hem = exp(-(edge * edge)) * step(0.001f, work) * 0.60f;           // the edge of the cloth stays visible over a working muscle
        c = mix(c, cHair * 0.72f, ink * 0.88f);
        c = mix(c, cSole * 0.80f, seam * 0.9f * step(v.zoneB.x, 0.0f));
        float dark = groove * mix(0.22f, 0.58f, max(work, cover)) + tone * fine * mix(0.10f, 0.30f, work) + hem;
        c = mix(c, deep * mix(0.82f, 0.62f, work), clamp(dark, 0.0f, 0.85f));
        float gloss = mix(mix(0.9f, 0.35f, cloth), 1.25f, w);
        gloss = mix(gloss, 0.5f, hair) * (1.0f - 0.92f * groove) * (1.0f - 0.45f * face * (1.0f - hair));
        // Working muscles keep their colour in the shade: under the thigh, in a bent body.
        float3 col = anatomyStudio(s, c, mix(deep, c * 0.92f, 0.6f * w), N, G, V, open * (1.0f - 0.35f * groove), sun, gloss, along,
                                   w * fine * smoothstep(0.1f, 0.4f, flesh) * (1.0f - groove));
        return float4(screen(col), 1.0f);
    }

    // ---------- Equipment and floor (studio.js gearMaterial, floorMaterial; the colours and gloss are stage.js's)

    float3 anatomyGear(constant Studio& s, float3 p, float3 n, float3 colour, float gloss, float sun) {
        float3 V = normalize(s.eye.xyz - p);
        float open = mix(1.0f, openSky(s, p, n, 1.0f), 0.85f) * mix(0.70f, 1.0f, smoothstep(-0.95f, -0.55f, p.y - 0.95f));
        float3 c = anatomyStudio(s, colour, colour * 0.84f, n, n, V, open, sun, gloss, float3(0.0f, 1.0f, 0.0f), 0.0f);
        return mix(c, colour * (s.keyC.xyz + s.skyC.xyz) * (0.70f + 0.30f * open), 0.45f);     // then screen()
    }
    // Premultiplied: colour times alpha, alpha. `middle`: the middle of the scene (uMid). `sun`: the lamp's shadow map here.
    float4 anatomyFloor(constant Studio& s, float3 p, float3 middle, float sun) {
        float a = 1.0f - openSky(s, p, float3(0.0f, 1.0f, 0.0f), 0.0f), cast = 1.0f - sun;
        float d = length(float2(p.x - middle.x, p.z - middle.z));
        float k = 1.0f - (1.0f - 0.95f * a) * (1.0f - 0.42f * cast);
        float alpha = k * s.floorC.w * (1.0f - smoothstep(0.45f, 1.45f, d));    // uDark
        return float4(screen(s.floorC.xyz) * alpha, alpha);                     // uTone
    }
    constant float anatomyGloss[9] = { \(gloss) };                                // by kind, AnatomyTheme.gearGloss

    fragment float4 anatomyGearFragment(GearPoint q [[stage_in]], constant Studio& s [[buffer(0)]], depth2d<float> map [[texture(0)]]) {
        float3 n = normalize(q.n);
        int kind = int(q.kind + 0.5f);
        float sun = lampAt(s, map, q.p, n, anatomyShadowSoft);
        return float4(screen(anatomyGear(s, q.p, n, s.gear[kind].xyz, anatomyGloss[kind], sun)), 1.0f);
    }
    fragment float4 anatomyFloorFragment(FloorPoint q [[stage_in]], constant Studio& s [[buffer(0)]], depth2d<float> map [[texture(0)]]) {
        return anatomyFloor(s, q.p, s.middle.xyz, lampAt(s, map, q.p, float3(0.0f, 1.0f, 0.0f), anatomyShadowSoft)) * insideFrame(s, q);
    }

    """

    private static var gloss: String { AnatomyTheme.gearGloss.map { "\($0)f" }.joined(separator: ", ") }
}
