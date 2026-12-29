/// What the phone's graphics chip runs to draw a living painting (`PuppetPainter`): every corner
/// comes with its place in the painting, its place in its picture and how solid it is
/// (`PuppetDrawList`), and each picture is laid over what is behind it.
///
/// The pictures hold the painting's numbers as they are and already multiplied by how solid each
/// pixel is, and nothing is converted on the way to the screen, so the painting looks as the
/// workshop drew it.
enum PuppetShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    // Five numbers, as PuppetDrawList writes them.
    struct PuppetCorner {
        packed_float2 place;
        packed_float2 at;
        float solid;
    };

    // at: read where the triangle really covers the pixel. At the rim of one that a fold has pressed thin,
    // the pixel's middle may lie far outside of it, and so in another part of the picture.
    struct PuppetSeen {
        float4 position [[position]];
        float2 at [[centroid_perspective]];
        float solid;
    };

    // lies: where the painting lies in the view (PuppetDrawList.placement): scale x, scale y, offset x, offset y.
    vertex PuppetSeen puppetCorner(uint id [[vertex_id]],
                                   const device PuppetCorner *corners [[buffer(0)]],
                                   constant float4 *lies [[buffer(1)]]) {
        PuppetCorner corner = corners[id];
        float2 place = float2(corner.place);
        float4 lie = lies[0];
        PuppetSeen seen;
        seen.position = float4(place.x * lie.x + lie.z, place.y * lie.y + lie.w, 0.0, 1.0);
        seen.at = float2(corner.at);
        seen.solid = corner.solid;
        return seen;
    }

    // The clean plate: the whole painting, nothing behind it.
    fragment float4 puppetPlate(PuppetSeen seen [[stage_in]], texture2d<float> picture [[texture(0)]]) {
        constexpr sampler whole(filter::linear, mip_filter::linear, address::clamp_to_edge);
        return float4(picture.sample(whole, seen.at, bias(-0.5)).rgb, 1.0);
    }

    // A player, an arm, a hand, a piece, a shadow: clear beyond its picture's edge. A picture drawn
    // small is read from its smaller versions, a little sharper than the chip would choose.
    fragment float4 puppetPaint(PuppetSeen seen [[stage_in]], texture2d<float> picture [[texture(0)]]) {
        constexpr sampler soft(filter::linear, mip_filter::linear, address::clamp_to_zero);
        return picture.sample(soft, seen.at, bias(-0.5)) * seen.solid;
    }

    // One picture of a little film of a player (PuppetFilm). His colors are in its upper half, and in its lower
    // half how solid each of them is, in gray. The phone's film reader gives its light and its color apart, the
    // color at half the size, in the numbers films are kept in (black is 16 of 255, white 235).
    constexpr sampler filmPixels(coord::pixel, filter::linear, address::clamp_to_edge);

    // How solid he is at a place of the upper half, in its pixels. Beyond its edge there is nothing. A gray that
    // is all but black, or all but white, is quite: a film is never kept to the last number.
    static float puppetSolid(texture2d<float> light, float2 at, float2 size) {
        float gray = (light.sample(filmPixels, clamp(at, float2(0.5), size - 0.5) + float2(0.0, size.y)).r * 255.0 - 16.0) * (255.0 / 219.0);
        float2 rim = saturate(min(at, size - at) + 0.5);
        return saturate((gray - 3.0) / 249.0) * rim.x * rim.y;
    }

    fragment float4 puppetFilm(PuppetSeen seen [[stage_in]], texture2d<float> light [[texture(0)]],
                               texture2d<float> color [[texture(1)]]) {
        float2 size = float2(light.get_width(), light.get_height() / 2);
        float2 at = seen.at * size;
        float solid = puppetSolid(light, at, size) * seen.solid;
        float y = (light.sample(filmPixels, clamp(at, float2(0.5), size - 0.5)).r * 255.0 - 16.0) / 219.0;
        float2 c = (color.sample(filmPixels, clamp(at * 0.5, float2(0.5), size * 0.5 - 0.5)).rg * 255.0 - 128.0) / 224.0;
        float3 paint = float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x);
        return float4(saturate(paint) * solid, solid);
    }

    // The players' shape, for the weather behind them (PuppetShape): how much of a place is hidden,
    // laid over what hides it already. Each picture is far smaller here than it was painted.

    // What never moves: the chairs, the legs under the table.
    fragment float4 puppetHidesStill(PuppetSeen seen [[stage_in]], texture2d<float> mask [[texture(0)]]) {
        constexpr sampler even(filter::linear, address::clamp_to_edge);
        return float4(mask.sample(even, seen.at).r);
    }

    // A body, an arm as painted, an animal: what the still's own mask has in front at the place its
    // picture was cut from, wherever that picture is now. cut: that place, x, y, width and height,
    // the whole painting being 1 by 1.
    fragment float4 puppetHidesPainted(PuppetSeen seen [[stage_in]], texture2d<float> picture [[texture(0)]],
                                       texture2d<float> mask [[texture(1)]], constant float4 &cut [[buffer(0)]]) {
        constexpr sampler soft(filter::linear, mip_filter::linear, address::clamp_to_zero);
        constexpr sampler even(filter::linear, address::clamp_to_edge);
        // The mask draws the edge. The picture only says what is his.
        float own = saturate(picture.sample(soft, seen.at).a * 2.0);
        return float4(mask.sample(even, cut.xy + seen.at * cut.zw).r * own * seen.solid);
    }

    // An arm that is out, its hand, a piece: all of the picture.
    fragment float4 puppetHidesWhole(PuppetSeen seen [[stage_in]], texture2d<float> picture [[texture(0)]]) {
        constexpr sampler soft(filter::linear, mip_filter::linear, address::clamp_to_zero);
        return float4(picture.sample(soft, seen.at).a * seen.solid);
    }

    // A player in a film: where he is solid in this picture of it. Looked at in four places, as it is twice as fine.
    fragment float4 puppetHidesFilm(PuppetSeen seen [[stage_in]], texture2d<float> light [[texture(0)]]) {
        float2 size = float2(light.get_width(), light.get_height() / 2);
        float2 at = seen.at * size;
        float solid = puppetSolid(light, at + float2(-0.75, -0.75), size) + puppetSolid(light, at + float2(0.75, -0.75), size)
                    + puppetSolid(light, at + float2(-0.75, 0.75), size) + puppetSolid(light, at + float2(0.75, 0.75), size);
        return float4(solid * 0.25 * seen.solid);
    }
    """
}
