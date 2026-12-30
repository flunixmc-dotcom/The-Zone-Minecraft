#!/usr/bin/env bash
# Run from the root of your repository, after setup.sh:  bash stage2.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
A=src/main/resources/assets/domainexpansion
[ -f $J/DomainExpansionClient.java ] || { echo "Run setup.sh first."; exit 1; }
mkdir -p $A/post_effect $A/shaders/post

cat > $A/post_effect/domain.json <<'JSON'
{
  "targets": { "swap": {} },
  "passes": [
    {
      "vertex_shader": "minecraft:core/screenquad",
      "fragment_shader": "domainexpansion:post/silhouette",
      "inputs": [ { "sampler_name": "Depth", "target": "minecraft:main", "use_depth_buffer": true } ],
      "output": "swap"
    },
    {
      "vertex_shader": "minecraft:core/screenquad",
      "fragment_shader": "minecraft:post/blit",
      "inputs": [ { "sampler_name": "In", "target": "swap" } ],
      "uniforms": {
        "BlitConfig": [ { "name": "ColorModulate", "type": "vec4", "value": [ 1.0, 1.0, 1.0, 1.0 ] } ]
      },
      "output": "minecraft:main"
    }
  ]
}
JSON

cat > $A/shaders/post/silhouette.fsh <<'GLSL'
#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D DepthSampler;

layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;

void main() {
    ivec2 size = textureSize(DepthSampler, 0);
    ivec2 p = ivec2(texCoord * vec2(size));
    ivec2 hi = size - 1;

    float c = texelFetch(DepthSampler, p, 0).r;
    float l = texelFetch(DepthSampler, clamp(p - ivec2(1, 0), ivec2(0), hi), 0).r;
    float r = texelFetch(DepthSampler, clamp(p + ivec2(1, 0), ivec2(0), hi), 0).r;
    float d = texelFetch(DepthSampler, clamp(p - ivec2(0, 1), ivec2(0), hi), 0).r;
    float u = texelFetch(DepthSampler, clamp(p + ivec2(0, 1), ivec2(0), hi), 0).r;

    // Depth changes evenly across a flat face, so only corners and ledges stand out.
    float bend = abs(l + r - 2.0 * c) + abs(d + u - 2.0 * c);
    float edge = step(0.0004, bend / max(min(c, 1.0 - c), 0.000001));

    fragColor = vec4(vec3(0.45, 0.8, 1.0) * edge, 1.0);
}
GLSL

cat > $J/DomainRenderer.java <<'JAVA'
package com.domainexpansion;

import com.mojang.blaze3d.resource.GraphicsResourceAllocator;

import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.LevelTargetBundle;
import net.minecraft.client.renderer.PostChain;
import net.minecraft.resources.Identifier;

import net.fabricmc.fabric.api.client.rendering.v1.level.LevelRenderEvents;

/** Redraws the world as black with blue silhouettes while the domain is open. */
public final class DomainRenderer {
    private static final Identifier EFFECT = Identifier.fromNamespaceAndPath("domainexpansion", "domain");

    public static void init() {
        LevelRenderEvents.AFTER_RENDER_PASS.register(context -> {
            if (!DomainState.isActive()) return;

            Minecraft client = Minecraft.getInstance();
            PostChain chain = client.getShaderManager().getPostChain(EFFECT, LevelTargetBundle.MAIN_TARGETS);
            if (chain != null) {
                chain.process(client.gameRenderer.mainRenderTarget(), GraphicsResourceAllocator.UNPOOLED);
            }
        });
    }
}
JAVA

grep -q "DomainRenderer.init" $J/DomainExpansionClient.java || \
  sed -i 's/public void onInitializeClient() {/&\n        DomainRenderer.init();/' $J/DomainExpansionClient.java
echo "Done. Now run: ./gradlew build"