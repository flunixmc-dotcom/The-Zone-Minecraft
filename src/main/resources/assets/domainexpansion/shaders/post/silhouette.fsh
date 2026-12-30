#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;

layout(std140) uniform DomainConfig {
    float Radius;
    vec3 EdgeColor;
    float Stars;
    float FadeStart;
};

layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;


float depthAt(ivec2 p) {
    return texelFetch(DepthSampler, clamp(p, ivec2(0), textureSize(DepthSampler, 0) - 1), 0).r;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// 1 if this pixel and everything close to it is black, so lines stay off textured things.
float blackAround(ivec2 p) {
    ivec2 hi = textureSize(InSampler, 0) - 1;
    float brightest = 0.0;
    for (int x = -2; x <= 2; x++) {
        for (int y = -2; y <= 2; y++) {
            vec3 s = texelFetch(InSampler, clamp(p + ivec2(x, y), ivec2(0), hi), 0).rgb;
            brightest = max(brightest, max(s.r, max(s.g, s.b)));
        }
    }
    return 1.0 - step(0.08, brightest);
}

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec3 color = texelFetch(InSampler, p, 0).rgb;
    float c = depthAt(p);

    // Sky: black with small stars.
    if (c <= 0.0 || c >= 1.0) {
        float seed = hash(vec2(p / 3));
        float star = Stars * step(0.996, seed) * step(length(vec2(p % 3) - 1.0), 0.5);
        fragColor = vec4(vec3(star * (0.4 + 0.6 * fract(seed * 917.0))), 1.0);
        return;
    }

    float bend = abs(depthAt(p - ivec2(1, 0)) + depthAt(p + ivec2(1, 0)) - 2.0 * c)
               + abs(depthAt(p - ivec2(0, 1)) + depthAt(p + ivec2(0, 1)) - 2.0 * c);
    float nearness = max(min(c, 1.0 - c), 0.000001);
    float distance = 0.05 / nearness; // rough distance in blocks

    // Only black surfaces get outlines. Textured things are left as they are.
    float dark = blackAround(p);
    float edge = step(0.0004, bend / nearness) * dark;

    // Fainter far away, so distant edges do not merge into solid blue.
    edge *= mix(1.0, 0.12, smoothstep(FadeStart, FadeStart * 5.0, distance));

    // Opening wave: outlines appear behind a glowing front.
    edge *= step(distance, Radius);
    float glow = (1.0 - smoothstep(0.0, 1.0 + Radius * 0.08, abs(distance - Radius))) * 0.6;

    fragColor = vec4(mix(color, EdgeColor, edge) + EdgeColor * glow, 1.0);
}
