package com.domainexpansion;

import java.util.function.IntSupplier;
import java.util.function.IntConsumer;

import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.Component;

/** Click a button to move to the next choice. */
public final class DomainSettingsScreen extends Screen {
    private int row;

    public DomainSettingsScreen() {
        super(Component.literal("Domain Expansion"));
    }

    @Override
    protected void init() {
        row = 0;
        option("Edge color", DomainConfig.COLORS, () -> DomainConfig.color, v -> DomainConfig.color = v);
        option("Sky", DomainConfig.SKIES, () -> DomainConfig.sky, v -> DomainConfig.sky = v);
        option("Edge distance", DomainConfig.FADES, () -> DomainConfig.fade, v -> DomainConfig.fade = v);
        option("Zone music", DomainConfig.MUSIC, () -> DomainConfig.music, v -> DomainConfig.music = v);
        option("Music volume", DomainConfig.VOLUMES, () -> DomainConfig.volume, v -> DomainConfig.volume = v);
        addRenderableWidget(Button.builder(Component.literal("Blocks..."),
                        b -> minecraft.gui.setScreen(new DomainBlockScreen()))
                .bounds(width / 2 - 100, height / 4 + row++ * 24, 200, 20).build());
        addRenderableWidget(Button.builder(Component.literal("Done"), b -> onClose())
                .bounds(width / 2 - 100, height / 4 + row * 24 + 8, 200, 20).build());
    }

    private void option(String label, String[] choices, IntSupplier get, IntConsumer set) {
        addRenderableWidget(Button.builder(Component.literal(label + ": " + choices[get.getAsInt()]), button -> {
            set.accept((get.getAsInt() + 1) % choices.length);
            button.setMessage(Component.literal(label + ": " + choices[get.getAsInt()]));
            DomainConfig.save();
        }).bounds(width / 2 - 100, height / 4 + row++ * 24, 200, 20).build());
    }
}
