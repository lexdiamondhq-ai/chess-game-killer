/// What the phone's graphics chip runs to draw a living painting (`PuppetPainter`): every corner
/// comes with its place in the painting, its place in its picture and how solid it is
/// (`PuppetDrawList`), and each picture is laid over what is behind it.
///
/// The pictures hold a film's numbers as they are and already multiplied by how solid each pixel
/// is, and nothing is converted on the way to the screen, so the painting looks as the workshop
/// drew it.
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

    struct PuppetSeen {
        float4 position [[position]];
        float2 at;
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
    """
}
