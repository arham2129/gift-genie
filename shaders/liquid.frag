#include <flutter/runtime_effect.glsl>
uniform vec2 sizePx;
uniform vec2 center;
uniform vec2 radii;
uniform float drift;
uniform float dark;
uniform sampler2D scene;
out vec4 result;

// Distance from the capsule spine in units of the footer height.
vec2 radial(vec2 p, vec2 halfSize) {
    float span = max(halfSize.x - halfSize.y, 0.0);
    return p - vec2(clamp(p.x, -span, span), 0.0);
}

vec3 sampleScene(vec2 uv) {
#ifdef IMPELLER_TARGET_OPENGLES
    uv.y = 1.0 - uv.y;
#endif
    return texture(scene, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
}

void main() {
    vec2 uv = FlutterFragCoord().xy / sizePx;
    vec2 aspect = sizePx / sizePx.y;
    vec2 shell = radial((uv - 0.5) * aspect, aspect * 0.5);
    vec2 lens = radial((uv - center) * aspect, radii * aspect);
    float edge = clamp(length(shell) * 2.0, 0.0, 1.0);
    float r = length(lens) / radii.y;
    float inside = 1.0 - smoothstep(0.96, 1.04, r);
    vec2 n = shell / max(length(shell), 0.001);
    vec2 m = lens / max(length(lens), 0.001);
    // Sample progressively farther inward at the curved bevels.
    vec2 bend = n * (0.15 * pow(edge, 5.0)) +
        m * (0.105 * pow(min(r, 1.0), 3.0) * inside);
    vec2 q = uv - bend / aspect;
    vec2 d = vec2(0.032) / aspect;
    vec3 rgb = sampleScene(q) * 0.4 +
        (sampleScene(q+d) + sampleScene(q-d) +
         sampleScene(q+d*vec2(1,-1)) + sampleScene(q-d*vec2(1,-1))) * 0.15;
    vec2 light = normalize(vec2(-0.68 + drift * 0.7 + center.x * 0.45, -1.0));
    float glint = pow(abs(dot(n,light)), 6.0) * pow(edge, 10.0);
    float arc = pow(abs(dot(m,light)), 5.0) * exp(-abs(r-0.95)*23.0);
    float shade = 0.22 * pow(edge, 4.0) + 0.14 * exp(-abs(r-1.06)*16.0);
    vec3 glass = rgb * (1.0-shade);
    glass += vec3(0.93,0.97,1.0) * (glint+arc) * mix(0.85,0.42,dark);
    result = vec4(clamp(glass,0.0,1.0),1.0);
}
