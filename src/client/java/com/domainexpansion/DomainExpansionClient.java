package com.domainexpansion;

import com.mojang.blaze3d.platform.InputConstants;

import net.minecraft.client.KeyMapping;
import net.minecraft.network.chat.Component;
import net.minecraft.resources.Identifier;

import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.keymapping.v1.KeyMappingHelper;

public class DomainExpansionClient implements ClientModInitializer {
    @Override
    public void onInitializeClient() {
        KeyMapping.Category category = KeyMapping.Category.register(
                Identifier.fromNamespaceAndPath("domainexpansion", "main"));
        KeyMapping toggle = KeyMappingHelper.registerKeyMapping(new KeyMapping(
                "key.domainexpansion.toggle", InputConstants.Type.KEYBOARD, InputConstants.KEY_G, category));

        ClientTickEvents.END_CLIENT_TICK.register(client -> {
            if (client.player == null) {
                DomainState.reset();
                return;
            }
            if (!client.isPaused()) DomainState.tick();

            while (toggle.consumeClick()) {
                String message = !DomainState.toggle()
                        ? "Domain on cooldown: " + DomainState.cooldownSeconds() + "s"
                        : DomainState.isActive() ? "Domain Expansion" : "Domain closed";
                client.player.sendOverlayMessage(Component.literal(message));
            }
        });
    }
}
