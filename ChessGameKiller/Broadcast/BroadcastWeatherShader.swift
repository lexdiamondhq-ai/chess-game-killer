import Foundation

/// How the weather in the sideways scenes is drawn: Metal, compiled when a scene opens.
///
/// The text between the `<common>` marks is also valid WebGL once a few words are swapped, so the very
/// same weather can be drawn over the living paintings, and looked at, on a computer without a Mac (the
/// page that does it is kept in the project's files, landscape-code-scenes/workshop). That is why there
/// are no arrays or pointers in it and every number has a point.
///
/// All places are in the scene's pixels (1920 by 1080). Colors are the painting's own code values, laid
/// over it with their alpha already multiplied in: a color with no alpha is added light, which gets one
/// before it leaves (`solid`).
enum BroadcastWeatherShader {
    static let source = head + common + metal

    /// Metal's side of the words the common text uses.
    private static let head = """
    #include <metal_stdlib>
    using namespace metal;
    #define TEX texture2d<float>
    #define WITH constant float4 *now,
    #define PASS now,
    #define OUT(T) thread T&
    constexpr sampler still(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
    constexpr sampler rolling(coord::normalized, filter::linear, mip_filter::linear, address::mirrored_repeat);
    #define LOOKSOFT(t, at, soft) t.sample(still, at, level(soft))
    #define ROLLSOFT(t, at, soft) t.sample(rolling, at, level(soft))

    """

    // <common>
    static let common = """
    // now[0]  time, how hard it rains (1 as usual), the gust (0 to 1), the fires' flare (0 to 1)
    // now[1]  the part of the scene on the screen: x, y, width, height
    // now[2]  first strike: its light, its bolt, how far down it has come (0 to 1), its warmth
    // now[3]  where the bolt hangs: x, y of its sheet's corner, how wide a sheet pixel is (minus: mirrored), how tall
    // now[4]  its place on the sheet: x, y, width, height
    // now[5]  the light in the clouds round it: x, y, width, height
    // now[6] to now[9]  the second strike, the same way
    // now[10] far light in the clouds: x, y, how strong, turns of the wind
    // now[11] the wind's own time (it runs faster in a gust), how the rain leans (minus: to the left)
    // now[12] distances the rain or the snow has fallen, far, middle and near, and the wind's way
    // now[13] and now[14] what else moves in this hall: the King's two dragons (picture, x, y, size)
    // now[15] how far a breath has gone (0 to 1, less than 0: none): the knight's, the rival's, the horse's; and how fast the wind blows
    // now[16] how far each dragon leans over (radians, clockwise), and for how long each has breathed fire (less than 0: not now)

    float chance(float n) { n = fract(n * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
    float chance2(float2 p) {
        float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
        q += dot(q, float3(q.y, q.z, q.x) + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    float noise(float2 p) {
        float2 i = floor(p); float2 f = p - i; f = f * f * (3.0 - 2.0 * f);
        return mix(mix(chance2(i), chance2(i + float2(1.0, 0.0)), f.x),
                   mix(chance2(i + float2(0.0, 1.0)), chance2(i + float2(1.0, 1.0)), f.x), f.y);
    }
    float billow(float2 p) { return noise(p) * 0.55 + noise(p * 2.03 + 17.0) * 0.28 + noise(p * 4.1 + 5.0) * 0.17; }
    float blob(float2 p, float2 at, float2 size) { float2 d = (p - at) / size; return exp(-dot(d, d)); }
    float bright(float3 c) { return dot(c, float3(0.30, 0.59, 0.11)); }
    /// Light that is only added has less alpha than color. iOS promises nothing about such a picture
    /// once it matches its colors to the screen, so light gets an alpha as well: its brightest color.
    /// Over a dark scene it looks the same, and over a bright one it can't burn out.
    float4 solid(float4 c) { return float4(c.rgb, saturate(max(c.a, max(c.r, max(c.g, c.b))))); }
    /// A flame's restless light, 0 to 1.
    float flicker(float t, float seed) {
        return saturate(0.5 + 0.22 * sin(t * 7.3 + seed) + 0.16 * sin(t * 12.1 + seed * 2.0) + 0.12 * sin(t * 3.1 + seed * 3.0));
    }

    /// Clouds that roll for ever: two copies of the painted sky slide with the wind and take turns
    /// to show, every place in its own time, and their contrast is kept while they mix. Each time a copy
    /// comes round it is bent another way, so that no cloud comes back as it was.
    float3 clouds(TEX sky, float2 p, float2 size, float2 way, float turns, float t) {
        float n = noise(p * 0.0031 + 3.0) * 1.3;
        float a = turns + n; float b = a + 0.5; float one = floor(a); float two = floor(b); a -= one; b -= two;
        float w = 1.0 - abs(2.0 * a - 1.0); w = w * w * (3.0 - 2.0 * w);
        float2 boil = float2(noise(p * 0.011 + float2(t * 0.10, 9.0)), noise(p * 0.011 + float2(4.0, t * 0.12))) - 0.5;
        float2 q = p + boil * 20.0;
        float2 c = p * 0.0012 + float2(one * 7.3, 20.0); float2 d = p * 0.0012 + float2(two * 7.3 + 3.7, 60.0);
        float2 bentOne = (float2(noise(c), noise(c + 11.0)) - 0.5) * float2(420.0, 110.0);
        float2 bentTwo = (float2(noise(d), noise(d + 11.0)) - 0.5) * float2(420.0, 110.0);
        float3 x = ROLLSOFT(sky, (q - way * (a - 0.5) + bentOne) / size, 0.0).rgb;
        float3 y = ROLLSOFT(sky, (q - way * (b - 0.5) + bentTwo) / size, 0.0).rgb;
        float3 mean = ROLLSOFT(sky, p / size, 5.0).rgb;
        return mean + (mix(y, x, w) - mean) / sqrt(w * w + (1.0 - w) * (1.0 - w));
    }

    /// A strike as it falls on this place: x the bolt itself, y the light close round it.
    float2 bolt(TEX sheet, float2 p, float4 how, float4 at, float4 cell) {
        float2 q = (p - at.xy) / at.zw;
        if (at.z < 0.0) { q.x += cell.z; }
        if (q.x < 0.0 || q.y < 0.0 || q.x > cell.z || q.y > cell.w) { return float2(0.0); }
        float2 c = LOOKSOFT(sheet, (cell.xy + q) / 1024.0, 0.0).rg;
        // it runs down from the cloud, and fades before the sheet ends
        float come = 1.0 - smoothstep(how.z - 0.06, how.z + 0.02, q.y / cell.w);
        return c * come * smoothstep(1.0, 0.86, q.y / cell.w);
    }

    /// The painted clouds lit from within by a strike.
    float3 lit(float3 c, float detail, float light, float warmth) {
        float3 tint = mix(float3(0.42, 0.52, 0.64), float3(0.62, 0.52, 0.42), warmth);
        c = c * (1.0 + light * 0.70) + tint * light * (0.12 + 0.58 * detail);
        // never burnt out: the brightest cloud keeps its shape
        float3 over = max(c - 0.55, float3(0.0));
        return min(c, float3(0.55)) + 0.36 * (1.0 - exp(-over / 0.36));
    }

    /// A storm's sky at this place: the clouds roll, dark masses drift through them, and light far
    /// off and both strikes light them from within.
    float3 stormSky(WITH TEX sky, TEX sheet, float2 p, float2 way) {
        float2 size = float2(1920.0, 600.0); float t = now[0].x;
        float3 c = clouds(sky, p, size, way, now[10].w, t);
        float soft = bright(ROLLSOFT(sky, p / size, 5.0).rgb);
        float detail = saturate(bright(c) / max(soft, 0.03) - 0.35);
        // dark masses and thin places move through it all, slowly
        float mass = billow(float2(p.x - now[12].w * 0.5, p.y * 1.7) * 0.0034 + float2(0.0, t * 0.01));
        c *= 0.80 + 0.46 * smoothstep(0.30, 0.72, mass);
        // light far off inside the clouds
        c = lit(c, detail, blob(p, now[10].xy, float2(300.0, 130.0)) * now[10].z, 0.0);
        c = lit(c, detail, now[2].x * (blob(p, now[5].xy, now[5].zw) + 0.10), now[2].w);
        c = lit(c, detail, now[6].x * (blob(p, now[9].xy, now[9].zw) + 0.10), now[6].w);
        float2 b = float2(0.0);
        if (now[2].y > 0.004) { b += bolt(sheet, p, now[2], now[3], now[4]) * now[2].y; }
        if (now[6].y > 0.004) { b += bolt(sheet, p, now[6], now[7], now[8]) * now[6].y; }
        return c + float3(0.58, 0.72, 0.94) * b.y * 0.55 + float3(1.0) * b.x;
    }

    /// The air itself glows close to a strike, over whatever stands there.
    float3 stormAir(WITH float2 p) {
        return float3(0.055, 0.075, 0.105) * (now[2].x * blob(p, now[5].xy, now[5].zw * 2.4) + now[6].x * blob(p, now[9].xy, now[9].zw * 2.4));
    }

    /// How far the people cover this place, 0 to 1. Their picture is small, and half gray at their
    /// edge, so the edge stays sharp however large it is drawn.
    float people(TEX who, float2 p) { return smoothstep(0.30, 0.62, LOOKSOFT(who, p / float2(1920.0, 1080.0), 0.0).r); }

    /// How much of the painting is the weather's to draw here: its sky, and what else lies far behind the people.
    float ours(TEX shape, float2 p) { return LOOKSOFT(shape, p / float2(1920.0, 1080.0), 0.0).r; }

    /// A breath in the cold: a small cloud that leaves the mouth, spreads, rises and is gone.
    /// u: how far it has gone; way: how far it goes; size: how wide it gets.
    float breath(float2 p, float2 mouth, float2 way, float size, float u, float seed) {
        if (u <= 0.0 || u >= 1.0) { return 0.0; }
        float far = 1.0 - (1.0 - u) * (1.0 - u);
        float2 at = mouth + way * far * 0.72 + float2(0.0, -26.0 * u * u);
        float2 q = p - at; float2 along = normalize(way); float2 side = float2(-along.y, along.x);
        float2 d = float2(dot(q, along) / (size * (0.30 + 0.85 * far)), dot(q, side) / (size * (0.16 + 0.50 * far)));
        float curl = billow((q + float2(0.0, 30.0 * u)) * 0.030 * (70.0 / size) + seed * 7.0);
        return exp(-dot(d, d) * 1.4) * smoothstep(0.24, 0.66, curl + 0.16) * smoothstep(0.0, 0.10, u) * pow(1.0 - u, 1.2);
    }
    float4 over(float4 o, float3 c, float a) { return float4(c, 1.0) * a + o * (1.0 - a); }
    /// What is laid over the painting, lit as the light's own layer lights the painting (its color dodge):
    /// bright colors take less of it, and nothing gets brighter than full. Or a line would show where the
    /// one ends and the other begins.
    float4 lit(float4 o, float light) {
        return float4(min(o.rgb + light * min(o.rgb, o.a - o.rgb), float3(o.a)), o.a);
    }

    /// A painted fire that burns: its own picture climbs through its own shape, over and over, and
    /// the heat bends it. at: its corner in the scene and on the fires' sheet; size: how large;
    /// flare: how much higher it stands.
    float4 burning(TEX fires, float2 p, float4 at, float2 size, float t, float seed, float flare) {
        float2 q = p - at.xy; q.y = size.y - (size.y - q.y) / (1.0 + 0.35 * flare);
        if (q.x < 0.0 || q.y < 0.0 || q.x > size.x || q.y > size.y) { return float4(0.0); }
        float cover = LOOKSOFT(fires, (at.zw + q) / 512.0, 0.0).a;
        if (cover < 0.004) { return float4(0.0); }
        float up = 1.0 - q.y / size.y;
        float n = noise(float2(p.x * 0.030 + seed, p.y * 0.020));
        float a = fract(t * 1.35 + n * 0.8); float b = fract(a + 0.5); float w = 1.0 - abs(2.0 * a - 1.0);
        float2 bend = float2(noise(float2(p.x * 0.036 + seed, p.y * 0.030 + t * 3.3)) - 0.5, noise(float2(p.x * 0.05 + seed + 9.0, p.y * 0.036 + t * 3.9)) - 0.5);
        bend *= float2(30.0, 22.0) * (0.25 + up);
        float2 low = at.zw + 1.0; float2 high = at.zw + size - 1.0;
        float3 x = LOOKSOFT(fires, clamp(at.zw + q + bend + float2(0.0, (a - 0.5) * 30.0), low, high) / 512.0, 0.0).rgb;
        float3 y = LOOKSOFT(fires, clamp(at.zw + q + bend + float2(0.0, (b - 0.5) * 30.0), low, high) / 512.0, 0.0).rgb;
        float3 c = mix(y, x, w);
        // only what glows flickers
        float hot = smoothstep(0.30, 0.75, c.r - c.b * 0.6);
        float more = hot * (0.42 * flicker(t * 1.7, seed) - 0.20 + 0.25 * flare);
        // a flame that sinks turns orange, not grey
        c *= 1.0 + more * (more < 0.0 ? float3(0.55, 1.0, 1.7) : float3(1.0));
        return float4(c, 1.0) * cover;
    }

    /// How much of a fire is behind something that stands still, a basket's iron. at: that mask's
    /// corner in the scene and on the fires' sheet; size: how large.
    float iron(TEX fires, float2 p, float4 at, float2 size) {
        float2 q = p - at.xy;
        if (q.x < 0.0 || q.y < 0.0 || q.x > size.x || q.y > size.y) { return 0.0; }
        return LOOKSOFT(fires, (at.zw + clamp(q, float2(0.5), size - 0.5)) / 512.0, 0.0).a;
    }

    // How much brighter this place is than painted: the light of strikes and fires on people and
    // things. Drawn as half gray for the layer that lightens (color dodge): twice the gray's alpha.
    float stormLight(WITH float2 p) {
        float a = (0.50 - 0.26 * saturate(length(p - now[5].xy) / 1500.0)) * now[2].x;
        float b = (0.50 - 0.26 * saturate(length(p - now[9].xy) / 1500.0)) * now[6].x;
        return min(0.70, max(a, b) + 0.45 * min(a, b));
    }
    float glow(float t, float2 p, float2 at, float2 size, float seed) {
        return (flicker(t, seed) * 0.7 + flicker(t * 1.31, seed + 3.0) * 0.3) * blob(p, at, size);
    }
    float battlefieldLight(WITH float2 p) {
        return stormLight(PASS p) + 0.20 * glow(now[0].x, p, float2(905.0, 610.0), float2(190.0, 130.0), 1.0);
    }
    float throneLight(WITH float2 p) {
        float flare = 1.0 + 0.6 * now[0].w;
        return stormLight(PASS p) + flare * (0.24 * glow(now[0].x, p, float2(640.0, 700.0), float2(190.0, 190.0), 1.0)
                                           + 0.26 * glow(now[0].x, p, float2(1850.0, 880.0), float2(330.0, 300.0), 5.0));
    }
    float campLight(WITH float2 p) {
        float flare = now[0].w; float t = now[0].x;
        return (0.34 + 0.20 * flare) * glow(t, p, float2(985.0, 690.0), float2(560.0, 270.0), 1.0) + 0.55 * flare * blob(p, float2(985.0, 640.0), float2(880.0, 520.0));
    }
    /// Sunbeams between the trees, wandering slowly.
    float beams(float t, float2 p, float2 sun) {
        float2 s = p - sun; float a = s.x / s.y;
        float n = noise(float2(a * 6.0 + t * 0.05, 3.0)) * 0.6 + noise(float2(a * 15.0 - t * 0.08, 8.0)) * 0.4;
        return smoothstep(0.42, 0.80, n) * smoothstep(1900.0, 500.0, length(s));
    }
    float woodLight(WITH float2 p) {
        return (0.17 + 0.16 * now[0].w) * beams(now[0].x, p, float2(960.0, -260.0)) + 0.26 * glow(now[0].x, p, float2(1495.0, 235.0), float2(170.0, 180.0), 1.0);
    }
    /// The moon through the Apprentice's window, down to the left.
    float moonbeam(float2 p) {
        float2 s = p - float2(1400.0, 170.0); float along = dot(s, float2(-0.78, 0.62)); float off = dot(s, float2(0.62, 0.78)); float wide = 88.0 + 0.16 * along;
        return smoothstep(-40.0, 120.0, along) * smoothstep(640.0, 240.0, along) * exp(-off * off / (wide * wide));
    }
    /// What the light of the Apprentice's lantern and of his stove does to the far corners of the room:
    /// the arches, high up on the wall, the floor. It reaches them softly, more a breath than a flicker.
    /// And the moon in his window grows paler and brighter, as clouds go by.
    float farCorners(float t, float2 p) {
        float lamp = 0.45 * flicker(t, 1.0) + 0.55 * noise(float2(t * 0.9, 21.0));
        float stove = 0.45 * flicker(t, 5.0) + 0.55 * noise(float2(t * 1.1, 25.0));
        return lamp * (0.28 * blob(p, float2(40.0, 540.0), float2(140.0, 360.0)) + 0.26 * blob(p, float2(260.0, 100.0), float2(330.0, 190.0))
                     + 0.24 * blob(p, float2(650.0, 130.0), float2(260.0, 240.0)) + 0.24 * blob(p, float2(840.0, 1010.0), float2(620.0, 180.0)))
             + stove * 0.28 * blob(p, float2(1820.0, 270.0), float2(260.0, 400.0))
             + 0.30 * noise(float2(t * 0.22, 5.0)) * blob(p, float2(1390.0, 200.0), float2(190.0, 200.0));
    }
    float cellarLight(WITH float2 p) {
        float t = now[0].x; float flare = now[0].w;
        // flames behind the stove's grate
        float grate = smoothstep(1652.0, 1668.0, p.x) * smoothstep(1782.0, 1766.0, p.x) * smoothstep(718.0, 734.0, p.y) * smoothstep(838.0, 822.0, p.y);
        float lick = noise(float2(p.x * 0.055, p.y * 0.035 + t * 2.6)) * 0.65 + noise(float2(p.x * 0.11 + 4.0, p.y * 0.06 + t * 4.1)) * 0.35;
        return grate * (0.62 * smoothstep(0.30, 0.72, lick) + 0.30 * flare)
             + (0.24 + 0.16 * flare) * glow(t, p, float2(1023.0, 690.0), float2(430.0, 300.0), 1.0)
             + (0.30 + 0.45 * flare) * glow(t, p, float2(1712.0, 790.0), float2(270.0, 250.0), 5.0)
             + (0.10 + 0.14 * noise(float2(t * 0.22, 5.0)) + 0.20 * flare) * moonbeam(p)
             + farCorners(t, p);
    }
    float ruinLight(WITH float2 p) {
        float t = now[0].x; float flare = 1.0 + 0.8 * now[0].w;
        return 0.85 * stormLight(PASS p) + flare * (0.26 * glow(t, p, float2(150.0, 230.0), float2(250.0, 280.0), 1.0)
             + 0.26 * glow(t, p, float2(1860.0, 90.0), float2(280.0, 280.0), 5.0) + 0.20 * glow(t, p, float2(1503.0, 200.0), float2(150.0, 170.0), 9.0)
             + 0.18 * glow(t, p, float2(640.0, 460.0), float2(110.0, 140.0), 13.0) + 0.16 * glow(t, p, float2(738.0, 520.0), float2(90.0, 110.0), 17.0));
    }

    /// Small waves on still water, 0 (a trough) to 1 (a crest): two rows of them that come toward you, one a
    /// little faster than the other, so none lives long. They lie thin and close far out and broad near by.
    /// edge: how high in the scene the water ends at the back.
    float waves(float2 p, float edge, float t) {
        float deep = max(p.y - edge, 1.0) + 26.0;
        float2 w = float2((p.x - 905.0) / deep * 3.4, log(deep) * 17.0);
        return noise(w + float2(t * 0.26, -t * 2.1)) * 0.52 + noise(w * float2(1.7, 1.8) + float2(-t * 0.42, -t * 3.3) + 17.0) * 0.48;
    }
    /// Where the Berserker's lake is open water: not the dead by the sword, not the mound with the spears.
    float lake(float2 p) {
        float top = mix(716.0, 638.0, smoothstep(1050.0, 1175.0, p.x));
        float mound = smoothstep(890.0, 945.0, p.x) * smoothstep(top - 8.0, top + 2.0, p.y) * smoothstep(752.0, 740.0, p.y);
        float sword = smoothstep(12.0, 6.0, abs(dot(p - float2(688.0, 697.0), float2(0.836, 0.549)))) * smoothstep(704.0, 698.0, p.y);
        float bank = max(smoothstep(716.0, 690.0, p.x) * smoothstep(708.0, 698.0, p.y), saturate(1.5 * blob(p, float2(745.0, 713.0), float2(92.0, 15.0))));
        return smoothstep(646.0, 668.0, p.y) * smoothstep(797.0, 784.0, p.y) * smoothstep(632.0, 700.0, p.x) * smoothstep(1240.0, 1180.0, p.x)
             * (1.0 - mound) * (1.0 - sword) * (1.0 - bank);
    }

    // The Berserker's battlefield: rolling clouds, a banner in the wind, lightning, a far fire.
    float4 battlefield(WITH TEX sky, TEX shape, TEX sheet, TEX cloth, TEX fires, TEX who, float2 p) {
        float t = now[0].x; float gust = now[0].z;
        float men = people(who, p);
        float open = ours(shape, p) * (1.0 - men);
        float4 o = float4(0.0);
        if (open > 0.003) {
            float2 way = float2(mix(60.0, 236.0, saturate(1.0 - p.y / 540.0)), 0.0);
            // the smoke climbs away from the fire, up to the right
            float2 s = p - float2(870.0, 545.0); float along = dot(s, float2(0.76, -0.65)); float off = dot(s, float2(0.65, 0.76));
            float smoke = exp(-off * off / (90.0 * 90.0 + along * along * 0.05)) * smoothstep(-40.0, 60.0, along) * (1.0 - smoothstep(560.0, 760.0, along));
            float3 c = stormSky(PASS sky, sheet, p, mix(way, float2(150.0, -128.0), smoke));
            // the banner, on its spear at the left
            float2 f = p - float2(104.0, 120.0);
            if (f.x > -20.0 && f.x < 400.0 && f.y > -60.0 && f.y < 400.0) {
                float away = pow(saturate((p.x - 132.0 + 0.35 * (p.y - 215.0)) / 215.0), 1.2);
                float power = 0.8 + 0.7 * gust; float run = now[11].x * 5.6;
                float2 d = float2(sin(run * 0.83 - away * 5.2 + 0.6) * 8.0,
                                  sin(run - away * 6.5) * 13.0 + sin(run * 0.61 - away * 4.1 + 1.0) * 7.0) * away * power;
                float2 at = (f - d) / float2(320.0, 300.0);
                if (at.x > 0.0 && at.y > 0.0 && at.x < 1.0 && at.y < 1.0) {
                    float4 k = LOOKSOFT(cloth, at, 0.0);
                    // (never so bright that the sky seems to shine through its thin ends)
                    float shade = 1.0 + (0.20 * cos(run - away * 6.5) + 0.07 * cos(run * 0.61 - away * 4.1 + 1.0) - 0.12) * away;
                    c = mix(c, k.rgb * shade * (1.0 + 0.5 * (now[2].x + now[6].x)), k.a);
                }
            }
            o = float4(min(c, float3(1.0)), 1.0) * open;
        }
        // the far fire, never still
        float fa = flicker(t, 1.0) * 0.7 + flicker(t * 1.31, 4.0) * 0.3;
        float2 up = float2(p.x + 10.0 * (noise(float2(p.x * 0.05, p.y * 0.03 + t * 2.6)) - 0.5), p.y);
        float fire = blob(up, float2(925.0, 575.0), float2(120.0, 62.0)); float pool = blob(p, float2(895.0, 725.0), float2(165.0, 96.0));
        // its light lies calm on the lake, and it is the small waves that glint
        float wave = 0.5; float water = 0.0;
        if (p.y > 646.0 && p.y < 797.0) { water = lake(p) * (1.0 - men); wave = waves(p, 640.0, t); }
        o = over(o, float3(0.03, 0.04, 0.06), 0.24 * water * smoothstep(0.46, 0.22, wave));
        o.rgb += (fire * float3(0.46, 0.21, 0.05) * fa + pool * float3(0.24, 0.12, 0.03) * (0.42 + 0.20 * noise(float2(t * 0.8, 31.0)))) * (1.0 - men) * (1.0 - open);
        o.rgb += water * smoothstep(0.52, 0.84, wave) * mix(float3(0.10, 0.125, 0.155) * (1.0 + 1.6 * (now[2].x + now[6].x)), float3(0.30, 0.165, 0.075), saturate(pool * 1.1));
        o.rgb += stormAir(PASS p) * (1.0 - open);
        // the bull snorts
        return over(o, float3(0.60, 0.64, 0.70), 0.42 * breath(p, float2(1652.0, 530.0), float2(-170.0, 44.0), 92.0, now[15].y, 2.0));
    }

    /// How much light a dragon's picture n lets through at q, its own place in it.
    float dragonAt(TEX beasts, float n, float2 q) {
        float row = floor(n / 14.0);
        return LOOKSOFT(beasts, (float2(n - row * 14.0, row) * 222.0 + clamp(q * 0.75, 1.0, 221.0)) / float2(3108.0, 3330.0), 0.0).r;
    }

    /// One of the King's dragons over the clouds c. how: which picture of its flight (between two: how
    /// far the one has run into the next), how far it has drifted (x, y), its size. lean: how far it
    /// leans over. home: its corner in the scene; first: its first picture on the sheet. warm: the light of its fire here.
    float3 dragon(TEX beasts, float3 c, float3 haze, float2 p, float2 home, float4 how, float lean, float first, float3 warm) {
        float2 q = p - home - how.yz - 148.0;
        q = float2(q.x + lean * q.y, q.y - lean * q.x) / how.w + 148.0;
        if (q.x < 1.0 || q.y < 1.0 || q.x > 295.0 || q.y > 295.0) { return c; }
        float n = floor(how.x); float through = dragonAt(beasts, first + n, q);
        if (how.x > n) { through = mix(through, dragonAt(beasts, first + (n > 100.5 ? 0.0 : n + 1.0), q), how.x - n); }
        return mix(c, haze * through + warm * (1.0 - 0.7 * through), smoothstep(0.03, 0.20, 1.0 - through));
    }

    /// Where a dragon's mouth is in the scene: m is its place in every picture of its flight.
    float2 mouth(float2 home, float4 how, float lean, float2 m) {
        float2 q = (m - 148.0) * how.w;
        return home + how.yz + 148.0 + float2(q.x - lean * q.y, q.y + lean * q.x);
    }
    /// How brightly its fire shines, so long after it began.
    float blaze(float age) { return age < 0.0 ? 0.0 : smoothstep(0.0, 0.22, age) * smoothstep(2.3, 1.3, age) * (0.80 + 0.20 * flicker(age * 3.0, 2.0)); }

    /// A dragon's breath of fire: its light, and how far it covers what is behind it. It shoots out of
    /// the mouth at `from`, swells and rolls as it flies the way it goes, and its last tongues tear off and go out.
    float4 dragonFire(float2 p, float2 from, float2 way, float age, float size, float seed) {
        float2 d = (p - from) / size;
        float u = dot(d, way); float v = dot(d, float2(-way.y, way.x));
        if (age < 0.0 || age > 2.5 || u < -16.0 || u > 330.0 || abs(v) > 130.0) { return float4(0.0); }
        // it rises as it cools
        v += 0.00055 * u * u * (way.x < 0.0 ? -1.0 : 1.0);
        float far = saturate(u / 250.0); float s = u - age * 450.0;
        // the air it tears along bends it: great slow rolls, and small quick ones
        float big = noise(float2(s * 0.017, v * 0.020 + seed)) - 0.5;
        float2 bent = float2(s, v) + (float2(noise(float2(s * 0.034, v * 0.045 + seed * 1.7)), noise(float2(s * 0.034 + 9.0, v * 0.045 - seed))) - 0.5) * (5.0 + 46.0 * far);
        // tongues: long the way it flies, thin across
        float tongue = 0.58 * noise(float2(bent.x * 0.026, bent.y * 0.088 + seed * 2.3)) + 0.42 * noise(float2(bent.x * 0.062, bent.y * 0.190 - seed)) - 0.5;
        float wide = 3.6 + 6.5 * smoothstep(0.0, 26.0, u) + 0.20 * max(u, 0.0);
        float off = (v + big * 0.50 * u) / wide;
        float tip = 262.0 * (1.0 - exp(-age * 4.6)); float tail = 310.0 * smoothstep(1.15, 2.40, age) - 14.0;
        float edge = u + 76.0 * big + 90.0 * tongue * far;
        float lives = smoothstep(tip + 14.0, tip * 0.45, edge) * smoothstep(tail - 40.0, tail + 60.0, edge) * smoothstep(-10.0, 4.0, u);
        float heat = exp(-1.55 * off * off) * lives;
        heat = heat * (1.22 - 0.46 * far) + 1.35 * tongue * (0.30 + 0.85 * far) * smoothstep(0.02, 0.45, heat);
        float a = smoothstep(0.10, 0.62, heat);
        float3 c = mix(float3(0.80, 0.16, 0.02), float3(1.00, 0.46, 0.08), smoothstep(0.16, 0.52, heat));
        c = mix(c, float3(1.00, 0.77, 0.32), smoothstep(0.48, 0.86, heat)); c = mix(c, float3(1.00, 0.95, 0.78), smoothstep(0.86, 1.22, heat));
        // and the light that hangs round it
        return float4(c * a + float3(0.34, 0.13, 0.03) * exp(-0.42 * off * off) * lives * (1.0 - a), a);
    }

    // The Ashen King's hall: the same storm over his ruins, his two dragons in it, braziers that burn.
    float4 throne(WITH TEX sky, TEX shape, TEX sheet, TEX beasts, TEX fires, TEX who, float2 p) {
        float t = now[0].x; float men = people(who, p);
        float open = ours(shape, p) * (1.0 - men);
        float4 o = float4(0.0);
        // he has won: his dragons breathe fire. Its light falls on them, into the clouds and on his ruins
        float2 left = mouth(float2(136.0, 0.0), now[13], now[16].x, float2(177.0, 157.0));
        float2 right = mouth(float2(1180.0, 10.0), now[14], now[16].y, float2(94.0, 163.0));
        float2 fire = float2(blaze(now[16].z), blaze(now[16].w)); float3 ember = float3(1.00, 0.44, 0.12);
        float3 glow = ember * (fire.x * blob(p, left + float2(110.0, 40.0), float2(250.0, 170.0)) + fire.y * blob(p, right + float2(-90.0, 50.0), float2(230.0, 170.0)));
        if (open > 0.003) {
            float3 c = stormSky(PASS sky, sheet, p, float2(-mix(50.0, 220.0, saturate(1.0 - p.y / 500.0)), 0.0));
            c += glow * (0.07 + 0.50 * bright(c));
            float3 haze = ROLLSOFT(sky, p / float2(1920.0, 600.0), 6.0).rgb * (1.0 + 0.30 * min(1.0, now[2].x + now[6].x));
            c = dragon(beasts, c, haze, p, float2(136.0, 0.0), now[13], now[16].x, 0.0, ember * 0.50 * fire.x * blob(p, left, float2(66.0, 58.0)));
            c = dragon(beasts, c, haze, p, float2(1180.0, 10.0), now[14], now[16].y, 102.0, ember * 0.50 * fire.y * blob(p, right, float2(66.0, 58.0)));
            o = float4(min(c, float3(1.0)), 1.0) * open;
        }
        if (now[16].z >= 0.0 || now[16].w >= 0.0) {
            o.rgb += glow * 0.13 * (1.0 - open) * (1.0 - men);
            float4 f = dragonFire(p, left, float2(0.935, 0.354), now[16].z, now[13].w, 3.0) + dragonFire(p, right, float2(-0.885, 0.466), now[16].w, now[14].w, 11.0);
            f *= 1.0 - men; o = f + o * (1.0 - f.a);
        }
        if (p.y > 560.0) {
            float4 f = burning(fires, p, float4(572.0, 572.0, 0.0, 0.0), float2(124.0, 170.0), t, 1.0, now[0].w)
                     // the big basket's, down to its coals
                     + burning(fires, p, float4(1745.0, 766.0, 0.0, 198.0), float2(175.0, 314.0), t, 5.0, 0.6 * now[0].w);
            // the iron of the baskets stands still before them
            f *= 1.0 - iron(fires, p, float4(572.0, 692.0, 280.0, 0.0), float2(124.0, 50.0));
            f *= 1.0 - iron(fires, p, float4(1700.0, 880.0, 280.0, 60.0), float2(220.0, 200.0));
            // what is laid over the painting is lit as the painting is
            f = lit(f, throneLight(PASS p));
            f *= 1.0 - men; o = f + o * (1.0 - f.a);
        }
        o.rgb += stormAir(PASS p) * (1.0 - open);
        return o;
    }

    /// A banner on a wall: the bare wall behind it, and the cloth over it in the draught. at: its
    /// corner in the scene and on the sheet; size: how large, and its wall's corner on the sheet.
    /// held: 1 where something stands in front of its lower end. It is tied down there, swells in the
    /// middle instead, and leaves the end to the painting.
    float4 banner(TEX cloth, float2 p, float4 at, float4 size, float run, float gust, float held) {
        float2 q = p - at.xy;
        if (q.x < 0.0 || q.y < 0.0 || q.x > size.x || q.y > size.y) { return float4(0.0); }
        float4 wall = LOOKSOFT(cloth, (size.zw + clamp(q, float2(1.0), size.xy - 1.0)) / 1024.0, 0.0);
        float down = (q.y + 50.0) / (size.y + 50.0); float fold = run * 2.0 - down * 3.4 - q.x * 0.014;
        float2 d = float2(sin(fold) * 9.0 + sin(run * 1.2 - down * 2.2 + 1.0) * 6.0, sin(run * 1.6 - down * 2.7 - q.x * 0.02) * 3.0);
        float loose = mix(1.0, 1.7 * smoothstep(0.76, 0.46, down), held);
        q -= d * (0.55 + 1.0 * gust) * down * sqrt(down) * loose;
        float4 k = LOOKSOFT(cloth, (at.zw + clamp(q, float2(1.0), size.xy - 1.0)) / 1024.0, 0.0);
        k.rgb *= 1.0 + 0.24 * cos(fold + 0.6) * down * min(1.0, loose);
        return float4(mix(wall.rgb, k.rgb, k.a), 1.0) * max(wall.a, k.a) * (1.0 - held * smoothstep(0.74, 0.86, down));
    }

    // Lionheart's hall: torches that burn, his gold banners in the draught, and the storm's cold
    // light through the broken roof.
    float4 ruin(WITH TEX sky, TEX shape, TEX sheet, TEX cloth, TEX fires, TEX who, float2 p) {
        float t = now[0].x; float run = now[11].x; float gust = now[0].z; float flare = now[0].w;
        float4 o = float4(0.0);
        if (p.y < 460.0) {
            o = banner(cloth, p, float4(164.0, 0.0, 0.0, 0.0), float4(186.0, 452.0, 186.0, 0.0), run, gust, 0.0)
              // your knight's head and a torch come before the end of this one
              + banner(cloth, p, float4(440.0, 70.0, 372.0, 0.0), float4(120.0, 270.0, 492.0, 0.0), run + 2.0, gust, 1.0)
              // this one hangs behind a torch, whose iron stays in front
              + banner(cloth, p, float4(1396.0, 0.0, 612.0, 0.0), float4(116.0, 404.0, 728.0, 0.0), run + 4.0, gust, 0.0)
                * (1.0 - smoothstep(228.0, 234.0, p.y) * smoothstep(-1.5, 1.5, p.x - 1477.0 - clamp((p.y - 236.0) * 0.32, 0.0, 22.0)))
              + banner(cloth, p, float4(1646.0, 0.0, 0.0, 456.0), float4(176.0, 300.0, 176.0, 456.0), run + 7.0, gust, 0.0);
        }
        if (p.y < 580.0) {
            float4 f = burning(fires, p, float4(106.0, 90.0, 0.0, 0.0), float2(102.0, 180.0), t, 1.0, flare)
                     + burning(fires, p, float4(1804.0, -28.0, 102.0, 0.0), float2(110.0, 142.0), t, 5.0, flare)
                     + burning(fires, p, float4(1464.0, 118.0, 212.0, 0.0), float2(84.0, 136.0), t, 9.0, flare)
                     + burning(fires, p, float4(598.0, 386.0, 296.0, 0.0), float2(76.0, 110.0), t, 13.0, flare)
                     + burning(fires, p, float4(702.0, 456.0, 372.0, 0.0), float2(74.0, 104.0), t, 17.0, flare)
                     // (this one one sees when he sits back, or bows: at play he leans before it)
                     + burning(fires, p, float4(1252.0, 306.0, 446.0, 0.0), float2(64.0, 96.0), t, 21.0, flare);
            o = f + o * (1.0 - f.a);
        }
        // what is laid over the painting is lit as the painting is
        o = lit(o, ruinLight(PASS p));
        float men = people(who, p); o *= 1.0 - men;
        // a strike above the roof: its light falls through the hole and hangs in the wet air
        float flash = min(1.2, now[2].x + now[6].x); float2 s = p - float2(950.0, -160.0);
        float beam = exp(-pow(abs(s.x) / (230.0 + 0.34 * s.y), 2.0)) * exp(-s.y / 760.0);
        // (it hangs behind the little table, so that the board is no milkier than the hand above it)
        float near = max(men, smoothstep(788.0, 800.0, p.y));
        o.rgb += float3(0.36, 0.47, 0.62) * flash * beam * (1.0 - 0.75 * near);
        return o;
    }

    // The Hunter's camp: the forest is ours here, so that the painted snow no longer hangs in the
    // air. Branches move, the fire burns, breath rises, wolves blink.
    float4 camp(WITH TEX sky, TEX shape, TEX sheet, TEX extra, TEX fires, TEX who, float2 p) {
        float t = now[0].x; float run = now[11].x; float gust = now[0].z; float flare = now[0].w;
        float men = people(who, p);
        float open = ours(shape, p) * (1.0 - men);
        float4 o = float4(0.0);
        if (open > 0.003) {
            float2 sway = float2(sin(run * 1.1 + p.x * 0.006 + p.y * 0.010) + 0.6 * sin(run * 2.3 + p.x * 0.017), 0.35 * sin(run * 1.7 + p.x * 0.020));
            // his horse, his bow and his arrows are in this picture too, and they stand still
            float hold = max(smoothstep(1560.0, 1600.0, p.x), smoothstep(1350.0, 1420.0, p.x) * smoothstep(215.0, 262.0, p.y));
            float3 c = LOOKSOFT(sky, (p + sway * (1.4 + 4.6 * gust) * saturate(1.0 - p.y / 620.0) * (1.0 - hold)) / float2(1920.0, 1080.0), 0.0).rgb;
            // three wolves watch from the dark
            float2 a = float2(264.3, 352.7); float2 b = float2(277.9, 352.7); float seed = 0.0;
            if (p.x > 430.0) { a = float2(600.5, 572.0); b = float2(620.6, 572.0); seed = 0.37; }
            if (p.x > 680.0) { a = float2(738.5, 532.6); b = float2(760.4, 532.6); seed = 0.71; }
            float eyes = blob(p, a, float2(5.0, 4.0)) + blob(p, b, float2(5.0, 4.0));
            float shut = fract(run / 6.1 + seed) < 0.028 ? 1.0 : 0.0;
            c = mix(c, c * 0.16, eyes * shut) + float3(0.50, 0.42, 0.30) * eyes * (1.0 - shut) * (0.25 + 0.55 * flare);
            o = float4(min(c, float3(1.0)), 1.0) * open;
        }
        if (p.y > 500.0 && p.y < 760.0) {
            float4 f = burning(fires, p, float4(881.0, 566.0, 0.0, 0.0), float2(208.0, 170.0), t, 3.0, 1.6 * flare) * (1.0 - men);
            o = f + o * (1.0 - f.a);
        }
        o = lit(o, campLight(PASS p));
        o = over(o, float3(0.60, 0.57, 0.60), 0.46 * breath(p, float2(528.0, 434.0), float2(150.0, 14.0), 74.0, now[15].x, 1.0));
        o = over(o, float3(0.58, 0.48, 0.45), 0.42 * breath(p, float2(1262.0, 548.0), float2(-130.0, 22.0), 66.0, now[15].y, 2.0));
        o = over(o, float3(0.72, 0.47, 0.32), 0.52 * breath(p, float2(1608.0, 388.0), float2(-250.0, -80.0), 118.0, now[15].z, 3.0));
        return o;
    }

    // The Cub's wood: the lantern swings on its branch, mist drifts along the ground, and the sun
    // comes and goes between the birches.
    float4 wood(WITH TEX sky, TEX shape, TEX sheet, TEX lantern, TEX fires, TEX who, float2 p) {
        float t = now[0].x; float run = now[11].x; float gust = now[0].z; float men = people(who, p);
        float4 o = float4(0.0);
        float2 q = p - float2(1430.0, 56.0);
        if (q.x > -40.0 && q.x < 170.0 && q.y > 0.0 && q.y < 262.0) {
            float swing = 0.026 * sin(run * 1.25) + 0.060 * gust * sin(run * 2.1);
            float2 hook = float2(68.0, 14.0); float2 r = q - hook;
            r = float2(r.x * cos(swing) + r.y * sin(swing), r.y * cos(swing) - r.x * sin(swing)) + hook;
            float4 wall = float4(0.0); float4 k = float4(0.0);
            if (q.x > 1.0 && q.x < 129.0 && q.y < 255.0) { wall = LOOKSOFT(lantern, (q + float2(130.0, 0.0)) / float2(260.0, 256.0), 0.0); }
            if (r.x > 1.0 && r.x < 129.0 && r.y > 0.0 && r.y < 255.0) { k = LOOKSOFT(lantern, r / float2(260.0, 256.0), 0.0); }
            float hot = smoothstep(0.62, 0.95, k.g); k.rgb *= 1.0 + hot * (0.30 * flicker(t, 2.0) - 0.16);
            o = float4(mix(wall.rgb, k.rgb, k.a), 1.0) * max(wall.a, k.a) * (1.0 - men);
        }
        o = lit(o, woodLight(PASS p));
        // low enough to drift in front of everyone
        float mist = smoothstep(0.36, 0.80, billow(float2(p.x - now[12].w * 0.6, p.y * 1.7) * 0.0044 + float2(0.0, t * 0.02)));
        return over(o, float3(1.0, 0.93, 0.84), 0.26 * mist * smoothstep(600.0, 860.0, p.y));
    }

    /// Where the smoke is now that left the Apprentice's stove `age` seconds ago, seen from the place it rises
    /// from. The smoke is a thin sheet, and k (-1 to 1) says which strand of it. It leaves the stove together,
    /// swings from side to side as it climbs, so that it rolls into curls, opens like a ribbon that turns, and
    /// high up the room takes it apart. What sets its swing never comes back to where it was, so no two curls
    /// are the same. more: how hard the fire draws (0 to 1).
    float2 curl(float age, float k, float t, float more) {
        float s = t - age; float grown = smoothstep(0.2, 7.0, age); float open = grown * k; float apart = 16.0 * smoothstep(4.5, 14.0, age);
        float swing = 1.55 * s + 0.75 * sin(0.37 * s + 1.0) + 0.42 * sin(0.83 * s + 2.6) + 0.85 * open + 0.40 * grown * sin(0.9 * s + 2.1 * k);
        float wide = 0.76 + 0.24 * sin(0.53 * s + 4.0 + 0.6 * sin(0.21 * s));
        float x = 74.0 * (1.0 - exp(-age / 3.4)) * wide * (1.0 + 0.42 * open) * sin(swing) + k * (5.0 + 1.1 * age) * cos(0.8 * s + 0.5 * sin(0.31 * s))
            - 70.0 * smoothstep(0.6, 7.0, age) + 20.0 * smoothstep(8.0, 15.0, age);
        float y = 44.0 * age - 7.0 * (1.0 - exp(-age / 0.8)) - 0.62 * age * age
            + 25.0 * smoothstep(0.4, 5.0, age) * wide * (1.0 + 0.4 * open) * sin(2.0 * swing + 0.35) + 5.0 * open * sin(0.7 * s + 0.4);
        x += apart * (sin(0.021 * y - 0.55 * t + 1.9 * k) + 0.6 * sin(0.043 * y - 0.95 * t + 3.3 * k + 1.0)) + more * 30.0 * smoothstep(0.0, 9.0, age) * sin(0.7 * t - 0.007 * y);
        y += 0.6 * apart * sin(0.031 * x + 0.4 * t + 2.3 * k);
        return float2(x, -y);
    }

    // The Apprentice's cellar: the stove and the lantern flicker. The stove's smoke and the dust in the
    // moonlight fly (`bit`).
    float4 cellar(WITH TEX sky, TEX shape, TEX sheet, TEX wall, TEX fires, TEX who, float2 p) {
        if (p.x < 1500.0 || p.y > 680.0) { return float4(0.0); }
        float4 o = float4(0.0); float2 q = (p - float2(1560.0, 20.0)) / float2(240.0, 652.0);
        // his wall as it is behind the painted smoke, which hangs still
        if (q.x > 0.004 && q.x < 0.996 && q.y > 0.002 && q.y < 0.998) { float4 w = LOOKSOFT(wall, q, 0.0); o = float4(w.rgb, 1.0) * w.a; }
        o = lit(o, cellarLight(PASS p));
        return o * (1.0 - people(who, p));
    }

    /// A leaf at q (x across it, y along it, 1 at its tips): broad below, pointed at both ends.
    float leaf(float2 q, float soft) {
        float broad = 0.86 * pow(max(0.0, 1.0 - q.y * q.y), 0.75) * (0.80 - 0.30 * q.y);
        return smoothstep(soft, -soft, abs(q.x) - broad) * step(abs(q.y), 0.985);
    }
    /// How much darker its vein down the middle and its ribs make it.
    float veins(float2 q) {
        float ribs = 0.5 + 0.5 * cos((q.y + abs(q.x) * 0.9) * 22.0);
        return 1.0 - 0.26 * smoothstep(0.11, 0.02, abs(q.x)) - 0.07 * ribs + 0.10 * q.x;
    }
    /// An autumn leaf's color, by a number of its own (0 to 1).
    float3 autumn(float kind) {
        float3 color = mix(float3(0.80, 0.40, 0.13), float3(0.93, 0.64, 0.22), smoothstep(0.25, 0.75, kind));
        return kind > 0.86 ? float3(0.62, 0.27, 0.12) : color;
    }

    // Everything small that flies: rain, splashes, sparks, snow, leaves, dust. One small quad each,
    // placed by its number and the time, so that nothing has to be remembered from picture to picture.
    // how:  which kind, where its numbers start, how strong, how large (1 as drawn here)
    // from: the part of the scene it lives in or is born in: x, y, width, height
    // go:   sparks: how far they fly to the right (at least, and up to so much more), how far up (the same)
    //       leaves: 1 in front of the people, 0 behind them
    void bit(WITH int number, int corner, float4 how, float4 from, float4 go, OUT(float2) place, OUT(float4) look, OUT(float4) tint) {
        float i = float(number) + how.y; float t = now[0].x; float gust = now[0].z;
        float2 c = float2(float(corner & 1) * 2.0 - 1.0, float(corner / 2) * 2.0 - 1.0);
        look = float4(c, 0.0, how.x); tint = float4(0.0); place = float2(-900.0);
        float flash = min(1.0, now[2].x + now[6].x);
        if (how.x < 2.5) {
            // rain: 0 far, 1 in the middle, 2 near
            float fallen = how.x < 0.5 ? now[12].x : (how.x < 1.5 ? now[12].y : now[12].z);
            float len = (how.x < 0.5 ? 26.0 : (how.x < 1.5 ? 50.0 : 105.0)) * (0.7 + 0.6 * chance(i + 40.1));
            float span = from.w + len + 60.0;
            float way = chance(i + 20.7) * span + fallen * (0.85 + 0.30 * chance(i + 10.3));
            float round = floor(way / span); float y = way - round * span - 40.0;
            float lean = now[11].y * (1.0 + 0.37 * gust);
            float x = from.x + chance(i + round * 7.0 + 30.9) * (from.z + abs(lean) * span) - max(lean, 0.0) * span;
            float2 along = normalize(float2(lean, 1.0)); float2 side = float2(along.y, -along.x);
            float wide = (how.x < 0.5 ? 1.5 : (how.x < 1.5 ? 1.7 : 2.9)) * how.w;
            place = float2(x + y * lean, from.y + y) + along * (c.y * 0.5 - 0.5) * len + side * c.x * wide;
            float b = (how.x < 0.5 ? 0.22 : (how.x < 1.5 ? 0.34 : 0.26)) * (0.55 + 0.45 * chance(i + 50.3));
            tint = float4(float3(0.80, 0.88, 0.95) * b * how.z * (0.72 + 0.75 * flash), 0.0);
            look.z = 1.0 - how.x * 0.5;
        } else if (how.x < 3.5) {
            // a drop bursting on the ground
            float life = 0.55 + 0.25 * chance(i + 1.0); float u = t / life + chance(i + 2.0); float round = floor(u); u -= round;
            float2 at = from.xy + from.zw * float2(chance(i + round * 5.0 + 3.0), chance(i + round * 11.0 + 4.0));
            float near = clamp((at.y - 540.0) / 330.0, 0.28, 1.0); float r = 30.0 * near * how.w;
            place = at + c * float2(r, r * 0.9) + float2(0.0, -r * 0.45);
            float on = u < 0.55 ? 1.0 - u / 0.55 : 0.0;
            tint = float4(float3(0.80, 0.86, 0.92) * on * 0.34 * how.z * (1.0 + 0.8 * flash), 0.0);
            look.z = u / 0.55;
        } else if (how.x < 4.5) {
            // a spark from a fire
            float life = 2.2 + 1.8 * chance(i + 1.0); float u = now[11].x / life + chance(i + 2.0); float round = floor(u); u -= round;
            float2 at = from.xy + from.zw * float2(chance(i + round * 3.0 + 3.0), chance(i + round * 3.0 + 7.0));
            at += float2(u * (go.x + go.y * chance(i + 4.0)) + sin(u * 7.0 + i) * 11.0, -u * (go.z + go.w * chance(i + 5.0)));
            float r = (2.0 + 2.4 * chance(i + 6.0)) * how.w; place = at + c * r * 2.4;
            float on = sin(3.14159 * min(1.0, u * 1.15)) * (0.55 + 0.45 * flicker(t, i));
            tint = float4(float3(1.0, 0.52, 0.18) * on * how.z, 0.0);
            // 4: before everyone; a little more than that: from a fire behind them
            look.z = step(4.1, how.x);
        } else if (how.x < 8.5) {
            // snow: 5 far, 6 in the middle, 7 near, 8 so near that it is a blur. from.xy: the fire that lights it
            float k = how.x - 5.0; float own = 0.75 + 0.50 * chance(i + 10.3);
            float fallen = k < 0.5 ? now[12].x : (k < 1.5 ? now[12].y : now[12].z); fallen *= k > 2.5 ? 1.7 : 1.0;
            float depth = k < 0.5 ? 0.35 : (k < 1.5 ? 0.62 : (k < 2.5 ? 1.0 : 1.8));
            float2 span = float2(2000.0, 1160.0);
            float2 at = float2(chance(i + 30.9) * span.x + now[12].w * depth * own + sin(t * (0.5 + 0.7 * chance(i + 1.0)) + i) * (10.0 + 12.0 * k), chance(i + 20.7) * span.y + fallen * own);
            at = at - floor(at / span) * span - 40.0;
            float r = (k < 0.5 ? 2.0 : (k < 1.5 ? 3.3 : (k < 2.5 ? 5.4 : 18.0))) * (0.7 + 0.6 * chance(i + 40.1)) * how.w;
            // a gust draws it out into streaks
            float2 v = float2(now[15].w * depth, 60.0 + 90.0 * depth); float fast = length(v); float2 along = v / fast; float2 side = float2(-along.y, along.x);
            float len = r + min(46.0, fast * 0.016) * smoothstep(160.0, 420.0, fast);
            place = at + side * c.x * r * 1.6 + along * c.y * len * 1.6;
            float b = (k < 0.5 ? 0.60 : (k < 1.5 ? 0.86 : (k < 2.5 ? 0.95 : 0.085))) * (0.55 + 0.45 * chance(i + 50.3)) * how.z * mix(1.0, 0.62, saturate((len - r) / 30.0));
            float warm = blob(at, from.xy, float2(430.0, 300.0));
            tint = float4(mix(float3(0.72, 0.82, 1.0), float3(1.0, 0.66, 0.36), saturate(warm * 1.3)) * b * (1.0 + 0.5 * now[0].w * warm), 0.0);
            look.z = k < 1.5 ? 1.0 : 0.0;
        } else if (how.x < 11.5) {
            // leaves: 9 far, 10 in the middle, 11 near. They rock as they sink, and turn over
            float k = how.x - 9.0; float own = 0.75 + 0.50 * chance(i + 10.3);
            float fallen = k < 0.5 ? now[12].x : (k < 1.5 ? now[12].y : now[12].z);
            float depth = k < 0.5 ? 0.45 : (k < 1.5 ? 0.75 : 1.25);
            float2 span = float2(2060.0, 1200.0); float swing = t * (0.9 + 0.7 * chance(i + 1.0)) + i;
            float2 at = float2(chance(i + 30.9) * span.x + now[12].w * depth * own + sin(swing) * (24.0 + 26.0 * k), chance(i + 20.7) * span.y + fallen * own + cos(swing * 2.0) * (5.0 + 6.0 * k));
            at = at - floor(at / span) * span - 60.0;
            float r = (k < 0.5 ? 8.0 : (k < 1.5 ? 14.0 : 25.0)) * (0.75 + 0.50 * chance(i + 40.1)) * how.w;
            float turn = cos(swing) * 0.9 + chance(i + 3.0) * 6.283 + now[12].w * 0.006 * own;
            float flip = sin(now[11].x * (0.9 + 1.2 * chance(i + 4.0)) + i * 2.0);
            float2 ax = float2(cos(turn), sin(turn)); float2 ay = float2(-ax.y, ax.x);
            place = at + ax * c.x * r * 0.72 * (0.20 + 0.80 * abs(flip)) + ay * c.y * r;
            float3 color = autumn(chance(i + 5.0)) * (0.84 + 0.30 * (flip * 0.5 + 0.5));
            color = mix(color, float3(0.95, 0.80, 0.64), k < 0.5 ? 0.42 : 0.0);
            // the far ones, behind everyone, land far away: higher up in the picture
            tint = float4(color, 1.0) * (k < 0.5 ? 0.80 * (1.0 - smoothstep(500.0, 590.0, at.y)) : 0.94) * how.z;
            // only what a gust carries quickly past may cross a face
            look.z = 1.0 - go.x;
        } else if (how.x < 12.5) {
            // dust in the light. go.x: 0 in the moonbeam, 1 by the lantern and the stove
            float own = 0.5 + chance(i + 10.3); float a = now[11].x * (0.21 + 0.20 * chance(i + 1.0)) + i;
            float2 at = from.xy + from.zw * float2(chance(i + 30.9), chance(i + 20.7)) + float2(sin(a) * 42.0 + sin(a * 2.7 + i) * 12.0, cos(a * 0.8) * 30.0 - sin(a * 1.9) * 10.0) * own;
            at.x += now[0].z * 60.0 * sin(i * 3.0 + a * 3.0); at.y -= now[0].z * 40.0 * chance(i + 7.0);
            float r = (1.3 + 1.9 * chance(i + 6.0)) * how.w; place = at + c * r * 1.7;
            float shine = 0.35 + 0.65 * abs(sin(t * (0.5 + 0.8 * chance(i + 4.0)) + i));
            tint = float4(mix(float3(0.72, 0.84, 1.0) * moonbeam(at) * 1.3, float3(1.0, 0.66, 0.32), go.x) * shine * how.z, 0.0);
            look.z = 1.0;
        } else if (how.x < 13.5) {
            // the stove's smoke. go: how many strands, each of how many pieces, how old it gets (s). from.xy: where it rises
            float strand = floor(i / go.y); float kept = go.z / go.y;
            // more of the strands lie at the sheet's two edges, as where a ribbon folds
            float k = sin(1.5708 * (2.0 * strand / (go.x - 1.0) - 1.0));
            float age = (i - strand * go.y + (c.y * 0.5 + 0.5)) * kept;
            float2 at = curl(age, k, t, now[0].w); float2 along = curl(age + kept * 0.5, k, t, now[0].w) - curl(max(0.0, age - kept * 0.5), k, t, now[0].w);
            along = along / max(length(along), 0.001);
            float r = (3.6 + 0.62 * age) * how.w; place = from.xy + at + float2(-along.y, along.x) * c.x * r;
            // thicker and thinner along each strand; it thins out as it climbs, here sooner and there later
            float s = t - age; float own = 0.55 + 0.45 * sin(1.1 * s + 5.1 * strand + 1.5 * sin(0.6 * s + strand));
            float there = smoothstep(0.0, 0.35, age) * (1.0 - smoothstep(0.40 * go.z, go.z - 0.5, age + 1.8 * sin(0.45 * s + 2.2 * k)));
            float a = min(1.0, own * there * how.z / r);
            float3 color = mix(float3(0.76, 0.66, 0.60), float3(0.62, 0.60, 0.62), saturate(-at.y / 420.0));
            tint = float4(color * a, a);
        }
    }

    float4 bitColor(TEX who, float2 p, float4 look, float4 tint) {
        float a;
        if (look.w < 2.5) {
            float along = look.y * 0.5 + 0.5;
            a = exp(-look.x * look.x * 2.4) * smoothstep(0.0, 0.55, along) * smoothstep(1.0, 0.86, along);
            // far rain falls behind the people
            a *= 1.0 - people(who, p) * smoothstep(0.4, 1.0, look.z);
        } else if (look.w < 3.5) {
            float u = look.z; float2 q = float2(look.x, (look.y - 0.5) * 3.2);
            float ring = 0.16 + 0.78 * u; float d = abs(length(q) - ring);
            a = smoothstep(0.17, 0.02, d) * 0.8;
            float2 k = float2(abs(look.x) - 0.10 - 0.34 * u, look.y - 0.45 + 1.15 * u * (1.25 - u));
            a += smoothstep(0.16, 0.02, length(k)) * 0.9 + smoothstep(0.13, 0.02, length(k + float2(0.10, 0.22 * u))) * 0.6;
            // it bursts on the ground or the table: a player before it hides it, and a hand held out as well
            a *= 1.0 - people(who, p);
        } else if (look.w < 4.5) {
            float d = length(look.xy); a = (smoothstep(0.42, 0.10, d) + 0.35 * exp(-d * d * 5.0)) * (1.0 - people(who, p) * look.z);
        } else if (look.w < 8.5) {
            float d = dot(look.xy, look.xy); a = exp(-d * 4.2) - 0.015;
            a = max(a, 0.0) * (1.0 - people(who, p) * look.z);
        } else if (look.w > 12.5) {
            a = 1.0 - look.x * look.x; a *= a * (1.0 - people(who, p));
        } else if (look.w > 11.5) {
            float d = dot(look.xy, look.xy); a = max(exp(-d * 3.6) - 0.027, 0.0) * (1.0 - people(who, p) * look.z);
        } else {
            a = leaf(look.xy, look.w > 10.5 ? 0.16 : 0.10) * (1.0 - people(who, p) * look.z);
            tint.rgb *= veins(look.xy);
        }
        return tint * a;
    }

    // What lands on the glass in front of it all (`BroadcastGlass`): beads of water, snowflakes, a leaf, dust,
    // embers, mist. One small quad each. Its clock says where each is and how much of it is left.
    // a: x, y in the scene; its size there (a bead's radius); its kind: 0 a bead, 1 a snowflake that melts into
    //    one, 2 a leaf, 3 dust, 4 an ember, 5 mist, 6 the wet line behind a bead that runs down
    // b: how much of it is there (0 to 1); a bead: how its light comes and goes, a flake: how far it has melted,
    //    an ember: how hot it still is, a line: how far it has dried; a number of its own; a leaf: its turn,
    //    a line: its length
    // c: the light it catches; and how far from its middle it is drawn, for each pixel of its size
    void pane(int corner, float4 a, float4 b, float4 c, OUT(float2) place) {
        float2 k = float2(float(corner & 1) * 2.0 - 1.0, float(corner / 2) * 2.0 - 1.0);
        place = a.xy + k * a.z * c.w;
        // a line hangs from where its bead began, down to the bead
        if (a.w > 5.5) { place.y = a.y + (k.y > 0.0 ? b.w : -a.z * c.w); }
    }

    /// The scene as a bead of water shows it: upside down, small and soft. d: the place in the bead, 0 in its
    /// middle and 1 at its rim. The scene is the still, which is close enough for something so small.
    float3 lens(TEX plate, float2 at, float2 d, float size) {
        float2 from = at - d * size * (2.4 + 4.6 * dot(d, d));
        return LOOKSOFT(plate, clamp(from / float2(1920.0, 1080.0), 0.003, 0.997), 1.5).rgb;
    }

    /// A bead of water: a small lens, dark round its upper rim, bright low down where the light gathers, with a
    /// glint and a small shadow. Lightning shows in it.
    float4 bead(WITH TEX plate, float2 at, float2 d, float size, float own, float3 light, float glitter) {
        float r = length(d); float2 n = d / max(r, 0.001);
        // never quite round: each has its own squash, and hangs a little heavy
        float rim = 1.0 + 0.07 * ((n.x * n.x - n.y * n.y) * cos(own * 0.9) + 2.0 * n.x * n.y * sin(own * 0.9)) + 0.05 * n.y;
        float q = r / rim; float cover = smoothstep(1.0, 0.84, q); float edge = smoothstep(0.40, 1.0, q);
        float flash = min(1.0, now[2].x + now[6].x);
        float shine = 1.0 + glitter * (0.6 * sin(now[0].x * 2.3 + own * 3.0) + 0.4 * sin(now[0].x * 5.9 + own * 7.0));
        // darker than the scene, most of all high up: a bead holds the dark of what is above it
        float3 c = lens(plate, at, d / rim, size) * (0.58 + 0.32 * smoothstep(-0.7, 0.9, d.y)) * (1.0 + 0.5 * flash);
        c *= 1.0 - 0.50 * edge * saturate(0.60 - 0.60 * dot(n, float2(0.45, 0.89)));
        // light gathers low in it, and a little runs round its rim
        c += light * shine * (0.30 * edge * edge * saturate(dot(n, float2(0.42, 0.91))) + 0.07 * smoothstep(0.72, 0.98, q));
        float2 g = d + float2(0.34, 0.40); float2 low = d - float2(0.26, 0.44);
        c += light * shine * ((0.80 + 0.80 * flash) * exp(-dot(g, g) * 22.0) + 0.16 * exp(-dot(low, low) * 60.0));
        float shade = 0.20 * smoothstep(1.42, 0.80, length(d - float2(0.10, 0.17)) / rim) * (1.0 - cover);
        return float4(c * cover, cover + shade);
    }

    /// A snowflake that has landed: six small arms with their barbs, turned its own way, and a soft white
    /// heart. One arm is drawn; folding the place over twice makes the six.
    float4 tuft(float2 d, float own) {
        float turn = own * 1.7; float r = length(d);
        float2 f = abs(float2(d.x * cos(turn) - d.y * sin(turn), d.x * sin(turn) + d.y * cos(turn)));
        float2 fold = float2(-0.866, 0.5);
        f -= 2.0 * min(dot(fold, f), 0.0) * fold; f.x = abs(f.x);
        // the arm up the middle, and two barbs that leave it sideways
        float2 side = float2(0.866, 0.5); float2 upper = f - float2(0.0, 0.54); float2 lower = f - float2(0.0, 0.28);
        float line = min(max(f.x, f.y - 0.92), min(length(upper - side * clamp(dot(upper, side), 0.0, 0.26)), length(lower - side * clamp(dot(lower, side), 0.0, 0.15))));
        float star = smoothstep(0.13, 0.03, line);
        return float4(0.90, 0.94, 1.0, 1.0) * saturate(max(star, smoothstep(0.34, 0.0, r)) * 0.94 + 0.30 * smoothstep(1.0, 0.15, r));
    }

    /// A small leaf stuck to the glass, turned its own way.
    float4 stuck(float2 d, float turn, float own) {
        float2 across = float2(cos(turn), sin(turn));
        float2 q = float2(dot(d, across) / 0.62, dot(d, float2(-across.y, across.x)));
        return float4(autumn(chance(own + 5.0)) * veins(q), 1.0) * leaf(q, 0.12) * 0.94;
    }

    /// A speck of dust: it glints as the light catches it.
    float4 mote(WITH float2 d, float own, float3 light) {
        float r = dot(d, d);
        float shine = 0.30 + 0.70 * abs(sin(now[0].x * (0.5 + 0.8 * chance(own + 4.0)) + own * 6.0));
        // at its brightest it throws four thin rays
        float rays = exp(-(d.x * d.x * 46.0 + d.y * d.y * 1.1)) + exp(-(d.y * d.y * 46.0 + d.x * d.x * 1.1));
        return float4(light * shine * (exp(-r * 3.4) + 0.22 * exp(-r * 1.3) + 0.55 * shine * shine * rays), 0.0);
    }

    /// A bit of ash or a spark that has landed: it glows, cools, and is a gray speck.
    float4 ember(WITH float2 d, float heat, float own, float3 light) {
        float r = dot(d, d);
        float cold = smoothstep(1.0, 0.35, sqrt(r) / 0.8) * 0.60 * (1.0 - 0.7 * heat);
        float3 hot = light * heat * (0.75 + 0.25 * flicker(now[0].x * 2.0, own)) * (exp(-r * 3.0) + 0.40 * exp(-r * 1.3));
        return float4(float3(0.30, 0.29, 0.30) * cold + hot, cold);
    }

    /// A breath of mist on the glass, soft and uneven: behind it the scene goes soft and milky. p: the place
    /// in the scene.
    float4 fogged(WITH TEX plate, float2 p, float2 d, float own, float3 light) {
        float lump = 0.70 + 0.55 * billow(d * 1.6 + own * 1.3);
        float a = smoothstep(1.0, 0.35, length(d) / lump) * (0.60 + 0.40 * billow(d * 3.1 + float2(own * 0.7, now[0].x * 0.05)));
        float3 soft = LOOKSOFT(plate, clamp(p / float2(1920.0, 1080.0), 0.003, 0.997), 3.6).rgb;
        return float4(mix(soft, light, 0.36), 1.0) * a * 0.80;
    }

    /// The wet a bead leaves as it runs down: a thin film of water, uneven as water is, that dries from where
    /// the bead began, and the small beads it breaks into, which stay as long as their bead does.
    float4 wet(float2 p, float4 a, float4 b, float3 light) {
        float along = (p.y - a.y) / max(b.w, 1.0);
        float wide = a.z * (0.20 + 0.16 * along) * (0.55 + 0.90 * noise(float2(p.y * 0.17, b.z)));
        float x = (p.x - a.x) / wide;
        // it does not hold together: here it stands, there the glass is dry again
        float film = smoothstep(1.0, 0.25, abs(x)) * smoothstep(-0.03, 0.04, along) * step(along, 1.0)
            * smoothstep(b.y * 1.3 - 0.30, b.y * 1.3, along) * (1.0 - b.y)
            * smoothstep(0.30, 0.62, noise(float2(p.y * 0.08, b.z + 3.0)) + 0.35 * along);
        float4 o = float4(light * 0.25 * saturate(0.45 + 0.55 * x), 0.14) * film;
        for (int k = 0; k < 3; k++) {
            float n = b.z + float(k) * 7.1;
            // each a few of its bead's sizes below the last, once the bead has gone past
            float down = a.z * (1.3 + 2.7 * float(k) + 1.5 * chance(n));
            float size = a.z * (0.19 + 0.13 * chance(n + 3.0));
            float2 e = (p - float2(a.x + (chance(n + 5.0) - 0.5) * 0.22 * a.z, a.y + down)) / size;
            float there = smoothstep(1.0, 0.55, length(e)) * smoothstep(down + a.z * 1.2, down + a.z * 2.0, b.w);
            float2 g = e + float2(0.30, 0.36);
            float3 c = light * (0.07 + 0.24 * saturate(0.25 + 0.75 * e.y) + 0.80 * exp(-dot(g, g) * 7.0));
            o = o * (1.0 - 0.55 * there) + float4(c, 0.55) * there;
        }
        return o;
    }

    float4 glass(WITH TEX plate, float2 p, float4 a, float4 b, float4 c) {
        float2 d = (p - a.xy) / max(a.z, 0.01); float4 o;
        if (a.w < 0.5) {
            o = bead(PASS plate, a.xy, d, a.z, b.z, c.rgb, b.y);
        } else if (a.w < 1.5) {
            // the flake goes as its bead comes, smaller than it was
            float4 white = tuft(d, b.z) * (1.0 - smoothstep(0.0, 0.85, b.y));
            o = white + bead(PASS plate, a.xy, d / 0.58, a.z * 0.58, b.z, c.rgb, 0.0) * smoothstep(0.15, 1.0, b.y) * (1.0 - white.a);
        } else if (a.w < 2.5) {
            o = stuck(d, b.w, b.z);
        } else if (a.w < 3.5) {
            o = mote(PASS d, b.z, c.rgb);
        } else if (a.w < 4.5) {
            o = ember(PASS d, b.y, b.z, c.rgb);
        } else if (a.w < 5.5) {
            o = fogged(PASS plate, p, d, b.z, c.rgb);
        } else {
            o = wet(p, a, b, c.rgb);
        }
        return o * b.x;
    }
    """
    // </common>

    /// The entry points Metal calls: for each scene one that lays its weather over the painting, and one
    /// for the layer that lightens it; the small things that fly; and what lands on the glass.
    private static let metal = #"""

    struct Screen { float4 at [[position]]; float2 p; };
    vertex Screen weatherScreen(uint corner [[vertex_id]], constant float4 *now [[buffer(0)]]) {
        float2 v = float2(float((corner << 1) & 2), float(corner & 2));
        Screen o; o.at = float4(v * 2.0 - 1.0, 0.0, 1.0); o.p = now[1].xy + float2(v.x, 1.0 - v.y) * now[1].zw;
        return o;
    }

    #define SCENE(name) \
    fragment float4 name##Air(Screen in [[stage_in]], constant float4 *now [[buffer(0)]], constant float &shown [[buffer(1)]], \
                              TEX sky [[texture(0)]], TEX shape [[texture(1)]], TEX sheet [[texture(2)]], \
                              TEX extra [[texture(3)]], TEX fires [[texture(4)]], TEX who [[texture(5)]]) { \
        return solid(name(now, sky, shape, sheet, extra, fires, who, in.p)) * shown; \
    } \
    fragment float4 name##Glow(Screen in [[stage_in]], constant float4 *now [[buffer(0)]], constant float &shown [[buffer(1)]]) { \
        float a = saturate(name##Light(now, in.p) * shown); return float4(float3(0.5 * a), a); \
    }
    SCENE(battlefield)
    SCENE(throne)
    SCENE(ruin)
    SCENE(camp)
    SCENE(wood)
    SCENE(cellar)

    struct Flying { float4 at [[position]]; float2 p; float4 look; float4 tint; };
    vertex Flying weatherBit(uint number [[instance_id]], uint corner [[vertex_id]], constant float4 *now [[buffer(0)]], constant float4 *group [[buffer(1)]]) {
        Flying o;
        bit(now, int(number), int(corner), group[0], group[1], group[2], o.p, o.look, o.tint);
        float2 q = (o.p - now[1].xy) / now[1].zw;
        o.at = float4(q.x * 2.0 - 1.0, 1.0 - q.y * 2.0, 0.0, 1.0);
        return o;
    }
    fragment float4 weatherBitColor(Flying in [[stage_in]], constant float &shown [[buffer(1)]], TEX who [[texture(5)]]) {
        return solid(bitColor(who, in.p, in.look, in.tint)) * shown;
    }

    struct Landed { float4 at [[position]]; float2 p; float4 a [[flat]]; float4 b [[flat]]; float4 c [[flat]]; };
    vertex Landed weatherGlass(uint number [[instance_id]], uint corner [[vertex_id]], constant float4 *now [[buffer(0)]], constant float4 *things [[buffer(1)]]) {
        Landed o; o.a = things[number * 3]; o.b = things[number * 3 + 1]; o.c = things[number * 3 + 2];
        pane(int(corner), o.a, o.b, o.c, o.p);
        float2 q = (o.p - now[1].xy) / now[1].zw;
        o.at = float4(q.x * 2.0 - 1.0, 1.0 - q.y * 2.0, 0.0, 1.0);
        return o;
    }
    fragment float4 weatherGlassColor(Landed in [[stage_in]], constant float4 *now [[buffer(0)]], constant float &shown [[buffer(1)]], TEX plate [[texture(6)]]) {
        return solid(glass(now, plate, in.p, in.a, in.b, in.c)) * shown;
    }
    """#
}
