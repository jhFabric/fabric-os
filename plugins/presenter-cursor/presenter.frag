#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
uniform vec2 pointer_position;
uniform vec2 screen_size;
out vec4 fragColor;

void main() {
    vec2 delta = v_texcoord - pointer_position;
    float distancePx = length(delta * screen_size);
    vec4 desktop = texture(tex, v_texcoord);
    fragColor = desktop;
    if (any(lessThan(pointer_position, vec2(0.0))) ||
        any(greaterThanEqual(pointer_position, vec2(1.0)))) return;

    const float radius = RADIUS;
    const vec4 ink = vec4(INK, 1.0);
    if (radius > 0.0) {
        vec4 lens = texture(tex, pointer_position + delta * 0.5);
        vec4 rim = mix(lens, ink, smoothstep(radius - 3.0, radius - 2.0, distancePx));
        fragColor = mix(rim, desktop, smoothstep(radius - 1.0, radius, distancePx));
    } else {
        float glow = 0.55 * (1.0 - smoothstep(5.0, 24.0, distancePx));
        float dotAlpha = 1.0 - smoothstep(6.0, 8.0, distancePx);
        fragColor = mix(desktop, ink, max(glow, dotAlpha));
    }
}
