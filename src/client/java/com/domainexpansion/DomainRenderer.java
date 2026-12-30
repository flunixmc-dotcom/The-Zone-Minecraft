package com.domainexpansion;

import com.mojang.blaze3d.resource.GraphicsResourceAllocator;

import net.minecraft.client.Minecraft;
import net.minecraft.client.renderer.LevelTargetBundle;
import net.minecraft.client.renderer.PostChain;
import net.minecraft.resources.Identifier;

import net.fabricmc.fabric.api.client.rendering.v1.level.LevelRenderEvents;

/** Redraws the world as black with blue silhouettes while the domain is open. */
public final class DomainRenderer {
    private static String effectName() {
        String look = DomainConfig.color + "_" + DomainConfig.sky + "_";
        int frame = DomainState.openTicks();
        return frame < 30 ? "wave_" + look + frame : "domain_" + look + DomainConfig.fade;
    }

    public static void init() {
        LevelRenderEvents.AFTER_RENDER_PASS.register(context -> {
            if (!DomainState.isActive()) return;

            Minecraft client = Minecraft.getInstance();
            PostChain chain = client.getShaderManager().getPostChain(
                    Identifier.fromNamespaceAndPath("domainexpansion", effectName()), LevelTargetBundle.MAIN_TARGETS);
            if (chain != null) {
                chain.process(client.gameRenderer.mainRenderTarget(), GraphicsResourceAllocator.UNPOOLED);
            }
        });
    }
}
