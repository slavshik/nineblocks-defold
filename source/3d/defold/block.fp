#version 140

// Nine Blocks — palette + matcap shading
// tex_mask   : R = ambient occlusion, G = top-face mask (1 top, 0 sides)
// tex_palette: 16x2, column = colour index, top row = top shade, bottom row = side shade
// tex_matcap : view-space normal lookup. R = diffuse (0.5 = neutral, x2), G = plastic specular (added as white)
in mediump vec2 var_uv;
in mediump vec3 var_normal_vs;

out vec4 out_fragColor;

uniform mediump sampler2D tex_mask;
uniform mediump sampler2D tex_palette;
uniform mediump sampler2D tex_matcap;

uniform fs_uniforms
{
    // x = palette index, y = alpha, z = white flash 0..1, w = blend toward debris colour 0..1
    mediump vec4 params;
};

const float PAL_W = 16.0;
const float DEBRIS = 8.0;

vec3 pal(float idx, float top)
{
    // Defold UV origin is bottom-left: image row 0 (top shade) sits at v = 0.75
    vec2 uv = vec2((idx + 0.5) / PAL_W, mix(0.25, 0.75, top));
    return texture(tex_palette, uv).rgb;
}

void main()
{
    vec4 m = texture(tex_mask, var_uv);
    float top = m.g;
    vec3 base = pal(params.x, top);
    base = mix(base, pal(DEBRIS, top), params.w);

    vec3 n = normalize(var_normal_vs);
    vec2 mc = texture(tex_matcap, n.xy * 0.5 + 0.5).rg;

    vec3 col = base * (mc.r * 2.0) * m.r + vec3(mc.g);
    col = mix(col, vec3(1.0), params.z);
    out_fragColor = vec4(col * params.y, params.y); // premultiplied
}
