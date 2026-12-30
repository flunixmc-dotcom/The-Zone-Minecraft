package com.domainexpansion;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;

import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.components.EditBox;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.network.chat.Component;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.LiquidBlock;

/** Search for a block, then click it to change how it looks. */
public final class DomainBlockScreen extends Screen {
    private final List<Button> rows = new ArrayList<>();
    private final List<Block> matches = new ArrayList<>();
    private String query = "";
    private int page;
    private boolean changed;

    public DomainBlockScreen() {
        super(Component.literal("Domain blocks"));
    }

    @Override
    protected void init() {
        rows.clear();
        int x = width / 2 - 125;
        int perPage = Math.max(1, (height - 80) / 22);

        EditBox search = new EditBox(font, x, 12, 250, 20, Component.literal("Search blocks"));
        search.setValue(query);
        search.setResponder(text -> {
            query = text;
            page = 0;
            refresh();
        });
        addRenderableWidget(search);
        setInitialFocus(search);

        for (int i = 0; i < perPage; i++) {
            int row = i;
            rows.add(addRenderableWidget(Button.builder(Component.empty(), button -> {
                int index = page * rows.size() + row;
                if (index >= matches.size()) return;
                DomainRules.cycle(matches.get(index));
                changed = true;
                refresh();
            }).bounds(x, 38 + i * 22, 250, 20).build()));
        }

        int bottom = height - 28;
        addRenderableWidget(Button.builder(Component.literal("<"), b -> {
            page--;
            refresh();
        }).bounds(x, bottom, 30, 20).build());
        addRenderableWidget(Button.builder(Component.literal(">"), b -> {
            page++;
            refresh();
        }).bounds(x + 34, bottom, 30, 20).build());
        addRenderableWidget(Button.builder(Component.literal("Reset all"), b -> {
            DomainRules.resetAll();
            changed = true;
            refresh();
        }).bounds(x + 72, bottom, 86, 20).build());
        addRenderableWidget(Button.builder(Component.literal("Done"), b -> onClose())
                .bounds(x + 164, bottom, 86, 20).build());
        refresh();
    }

    private void refresh() {
        String wanted = query.toLowerCase(Locale.ROOT).trim();
        matches.clear();
        for (Block block : BuiltInRegistries.BLOCK) {
            // Water and lava are always textured, and air has nothing to show.
            if (block instanceof LiquidBlock || block.defaultBlockState().isAir()) continue;
            if (block.getName().getString().toLowerCase(Locale.ROOT).contains(wanted)) matches.add(block);
        }
        matches.sort(Comparator.comparing(block -> block.getName().getString()));

        int lastPage = Math.max(0, (matches.size() - 1) / rows.size());
        page = Math.max(0, Math.min(page, lastPage));

        for (int i = 0; i < rows.size(); i++) {
            Button button = rows.get(i);
            int index = page * rows.size() + i;
            button.visible = index < matches.size();
            if (!button.visible) continue;
            Block block = matches.get(index);
            button.setMessage(Component.literal(block.getName().getString() + ": "
                    + DomainRules.mode(block.defaultBlockState()).label));
        }
    }

    @Override
    public void removed() {
        if (changed && DomainState.isActive() && minecraft.level != null) {
            minecraft.levelExtractor.allChanged();
        }
        changed = false;
    }
}
