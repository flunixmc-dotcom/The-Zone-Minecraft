#!/usr/bin/env bash
# Run from the root of your repository, after stage3.sh:  bash stage4.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
A=src/main/resources/assets/domainexpansion
[ -f $J/DomainBlocks.java ] || { echo "Run stage3.sh first."; exit 1; }

# Ordinary blocks are now painted black, so everything else keeps its own texture.
python3 - <<'PY'
p = "src/client/java/com/domainexpansion/DomainBlocks.java"
s = open(p).read()
if "isVisible" not in s:
    s = s.replace("""            if (applied && isHidden(state)) return;
            super.emitQuads(emitter, level, pos, state, random, cullTest);
""", """            if (!applied || isVisible(state)) {
                super.emitQuads(emitter, level, pos, state, random, cullTest);
                return;
            }
            if (isHidden(state)) return;

            emitter.pushTransform(quad -> {
                quad.color(0xFF000000, 0xFF000000, 0xFF000000, 0xFF000000);
                quad.tintIndex(-1);
                return true;
            });
            super.emitQuads(emitter, level, pos, state, random, cullTest);
            emitter.popTransform();
""")
    s = s.replace("return applied && isHidden(state) ? null :", "return applied ? null :")
    s = s.replace("""    private static boolean isHidden(""", """    private static final Set<String> VISIBLE = Set.of(
            "sand", "red_sand", "gravel", "suspicious_sand", "suspicious_gravel", "dragon_egg",
            "pointed_dripstone", "fire", "soul_fire", "magma_block", "cactus", "sweet_berry_bush",
            "wither_rose", "cobweb", "powder_snow", "soul_sand", "honey_block", "slime_block", "tnt",
            "tripwire", "tripwire_hook", "redstone_wire", "piston", "sticky_piston", "piston_head",
            "dispenser", "dropper", "observer", "trapped_chest", "sculk_sensor",
            "calibrated_sculk_sensor", "sculk_shrieker", "respawn_anchor", "ladder", "scaffolding",
            "nether_portal", "end_portal", "tall_grass", "large_fern");

    private static boolean isVisible(BlockState state) {
        String name = BuiltInRegistries.BLOCK.getKey(state.getBlock()).getPath();
        return VISIBLE.contains(name)
                || name.endsWith("_concrete_powder") || name.endsWith("anvil")
                || name.endsWith("campfire") || name.endsWith("_pressure_plate")
                || name.endsWith("_bed") || name.contains("vine");
    }

    private static boolean isHidden(""")
    s = s.replace("import java.util.function.Predicate;", "import java.util.Set;\nimport java.util.function.Predicate;")
    s = s.replace("import net.minecraft.core.Direction;", "import net.minecraft.core.Direction;\nimport net.minecraft.core.registries.BuiltInRegistries;")
    open(p, "w").write(s)

# The shader, plus one effect file for each frame of the opening wave.
import json, os
a = "src/main/resources/assets/domainexpansion"
os.makedirs(a + "/post_effect", exist_ok=True)

def effect(radius):
    return {"targets": {"swap": {}}, "passes": [
        {"vertex_shader": "minecraft:core/screenquad",
         "fragment_shader": "domainexpansion:post/silhouette",
         "inputs": [{"sampler_name": "In", "target": "minecraft:main"},
                    {"sampler_name": "Depth", "target": "minecraft:main", "use_depth_buffer": True}],
         "uniforms": {"DomainConfig": [{"name": "Radius", "type": "float", "value": radius}]},
         "output": "swap"},
        {"vertex_shader": "minecraft:core/screenquad",
         "fragment_shader": "minecraft:post/blit",
         "inputs": [{"sampler_name": "In", "target": "swap"}],
         "uniforms": {"BlitConfig": [{"name": "ColorModulate", "type": "vec4", "value": [1.0, 1.0, 1.0, 1.0]}]},
         "output": "minecraft:main"}]}

for i in range(30):
    json.dump(effect(round(1.5 * (200 / 1.5) ** (i / 29), 2)), open(f"{a}/post_effect/wave_{i}.json", "w"))
json.dump(effect(100000.0), open(a + "/post_effect/domain.json", "w"))
PY

cat > $A/shaders/post/silhouette.fsh <<'GLSL'
#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;

layout(std140) uniform DomainConfig {
    float Radius;
};

layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;

const vec3 EDGE = vec3(0.45, 0.8, 1.0);

float depthAt(ivec2 p) {
    return texelFetch(DepthSampler, clamp(p, ivec2(0), textureSize(DepthSampler, 0) - 1), 0).r;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec3 color = texelFetch(InSampler, p, 0).rgb;
    float c = depthAt(p);

    // Sky: black with small stars.
    if (c <= 0.0 || c >= 1.0) {
        float seed = hash(vec2(p / 3));
        float star = step(0.996, seed) * step(length(vec2(p % 3) - 1.0), 0.5);
        fragColor = vec4(vec3(star * (0.4 + 0.6 * fract(seed * 917.0))), 1.0);
        return;
    }

    float bend = abs(depthAt(p - ivec2(1, 0)) + depthAt(p + ivec2(1, 0)) - 2.0 * c)
               + abs(depthAt(p - ivec2(0, 1)) + depthAt(p + ivec2(0, 1)) - 2.0 * c);
    float nearness = max(min(c, 1.0 - c), 0.000001);
    float distance = 0.05 / nearness; // rough distance in blocks

    // Only black surfaces get outlines. Textured things are left as they are.
    float dark = 1.0 - step(0.08, max(color.r, max(color.g, color.b)));
    float edge = step(0.0004, bend / nearness) * dark;

    // Fainter far away, so distant edges do not merge into solid blue.
    edge *= mix(1.0, 0.12, smoothstep(16.0, 80.0, distance));

    // Opening wave: outlines appear behind a glowing front.
    edge *= step(distance, Radius);
    float glow = (1.0 - smoothstep(0.0, 1.0 + Radius * 0.08, abs(distance - Radius))) * 0.6;

    fragColor = vec4(mix(color, EDGE, edge) + EDGE * glow, 1.0);
}
GLSL

python3 - <<'PY'
p = "src/client/java/com/domainexpansion/DomainState.java"
s = open(p).read()
if "openTicks" not in s:
    s = s.replace("private static int cooldown;", "private static int cooldown;\n    private static int openTicks;")
    s = s.replace("        active = true;\n", "        active = true;\n        openTicks = 0;\n")
    s = s.replace("        if (cooldown > 0) cooldown--;\n", "        if (cooldown > 0) cooldown--;\n        if (active && openTicks < 30) openTicks++;\n")
    s = s.replace("public static int cooldownSeconds()", "public static int openTicks() { return openTicks; }\n\n    public static int cooldownSeconds()")
    open(p, "w").write(s)

p = "src/client/java/com/domainexpansion/DomainRenderer.java"
s = open(p).read()
if "wave_" not in s:
    s = s.replace("getPostChain(EFFECT,", """getPostChain(
                    DomainState.openTicks() < 30
                            ? Identifier.fromNamespaceAndPath("domainexpansion", "wave_" + DomainState.openTicks())
                            : EFFECT,""")
    open(p, "w").write(s)
PY
echo "Done. Now run: ./gradlew build"