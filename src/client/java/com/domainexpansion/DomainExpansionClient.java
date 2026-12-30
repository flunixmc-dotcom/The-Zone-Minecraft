package com.domainexpansion;

import com.mojang.blaze3d.platform.InputConstants;

import net.minecraft.client.KeyMapping;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.screens.PauseScreen;
import net.minecraft.network.chat.Component;
import net.minecraft.resources.Identifier;

import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.screen.v1.ScreenEvents;
import net.fabricmc.fabric.api.client.screen.v1.Screens;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.keymapping.v1.KeyMappingHelper;

public class DomainExpansionClient implements ClientModInitializer {
    @Override
    public void onInitializeClient() {
        ScreenEvents.AFTER_INIT.register((client, screen, width, height) -> {
            if (screen instanceof PauseScreen) {
                Screens.getWidgets(screen).add(Button.builder(Component.literal("Domain settings"),
                        button -> client.gui.setScreen(new DomainSettingsScreen()))
                        .bounds(8, 8, 110, 20).build());
            }
        });
        DomainConfig.load();
        DomainRules.load();
        DomainMusic.init();
        DomainBlocks.init();
        DomainRenderer.init();
        KeyMapping.Category category = KeyMapping.Category.register(
                Identifier.fromNamespaceAndPath("domainexpansion", "main"));
        KeyMapping toggle = KeyMappingHelper.registerKeyMapping(new KeyMapping(
                "key.domainexpansion.toggle", InputConstants.Type.KEYBOARD, InputConstants.KEY_G, category));

        KeyMapping settings = KeyMappingHelper.registerKeyMapping(new KeyMapping(
                "key.domainexpansion.settings", InputConstants.Type.KEYBOARD, InputConstants.KEY_O, category));

        ClientTickEvents.END_CLIENT_TICK.register(client -> {
            while (settings.consumeClick()) client.gui.setScreen(new DomainSettingsScreen());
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
