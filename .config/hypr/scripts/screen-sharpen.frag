#version 300 es
precision highp float;

in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    vec2 pixel = 1.0 / vec2(textureSize(tex, 0));
    vec4 center = texture(tex, v_texcoord);
    vec3 neighbors = (
        texture(tex, v_texcoord + vec2(pixel.x, 0.0)).rgb +
        texture(tex, v_texcoord - vec2(pixel.x, 0.0)).rgb +
        texture(tex, v_texcoord + vec2(0.0, pixel.y)).rgb +
        texture(tex, v_texcoord - vec2(0.0, pixel.y)).rgb
    ) * 0.25;
    // Limit edge gain to avoid bright halos around text and window borders.
    vec3 detail = clamp(center.rgb - neighbors, -0.14, 0.14);
    fragColor = vec4(clamp(center.rgb + 0.26 * detail, 0.0, 1.0), center.a);
}
