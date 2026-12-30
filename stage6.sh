#!/usr/bin/env bash
# Run from the root of your repository, after stage5.sh:  bash stage6.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
[ -f $J/DomainSettingsScreen.java ] || { echo "Run stage5.sh first."; exit 1; }

cat > $J/DomainRules.java <<'JAVA'
package com.domainexpansion;

import java.io.IOException;
import java.io.Reader;
import java.io.Writer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.Properties;
import java.util.concurrent.ConcurrentHashMap;

import net.minecraft.core.BlockPos;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.world.level.EmptyBlockGetter;
import net.minecraft.world.level.block.Block;
import net.minecraft.world.level.block.state.BlockState;

import net.fabricmc.loader.api.FabricLoader;

/** How each block looks in the domain: the player's choice, or the default. */
public final class DomainRules {
    public enum Mode {
        TEXTURED("Textured"), OUTLINE("Outline"), HIDDEN("Hidden");

        final String label;

        Mode(String label) { this.label = label; }
    }

    private static final Map<String, Mode> CHOICES = new ConcurrentHashMap<>();
    private static final Path FILE = FabricLoader.getInstance().getConfigDir().resolve("domainexpansion-blocks.properties");

    private static String id(Block block) {
        return BuiltInRegistries.BLOCK.getKey(block).toString();
    }

    /** Only blocks you can walk through may be hidden, so this never becomes X-ray. */
    public static boolean canHide(BlockState state) {
        return !state.canOcclude()
                && state.getCollisionShape(EmptyBlockGetter.INSTANCE, BlockPos.ZERO).isEmpty();
    }

    public static Mode mode(BlockState state) {
        Mode chosen = CHOICES.get(id(state.getBlock()));
        if (chosen == null) {
            if (DomainBlocks.isVisible(state)) return Mode.TEXTURED;
            return DomainBlocks.isHidden(state) ? Mode.HIDDEN : Mode.OUTLINE;
        }
        return chosen == Mode.HIDDEN && !canHide(state) ? Mode.OUTLINE : chosen;
    }

    public static void cycle(Block block) {
        BlockState state = block.defaultBlockState();
        Mode next = switch (mode(state)) {
            case TEXTURED -> Mode.OUTLINE;
            case OUTLINE -> canHide(state) ? Mode.HIDDEN : Mode.TEXTURED;
            case HIDDEN -> Mode.TEXTURED;
        };
        CHOICES.put(id(block), next);
        save();
    }

    public static void resetAll() {
        CHOICES.clear();
        save();
    }

    public static void load() {
        if (!Files.exists(FILE)) return;
        Properties p = new Properties();
        try (Reader reader = Files.newBufferedReader(FILE)) {
            p.load(reader);
        } catch (IOException e) {
            return;
        }
        for (String key : p.stringPropertyNames()) {
            for (Mode mode : Mode.values()) {
                if (mode.name().equals(p.getProperty(key))) CHOICES.put(key, mode);
            }
        }
    }

    private static void save() {
        Properties p = new Properties();
        CHOICES.forEach((key, mode) -> p.setProperty(key, mode.name()));
        try (Writer writer = Files.newBufferedWriter(FILE)) {
            p.store(writer, "Domain Expansion blocks");
        } catch (IOException e) {
            System.err.println("Could not save Domain Expansion block choices: " + e);
        }
    }
}
JAVA

cat > $J/DomainBlockScreen.java <<'JAVA'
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
JAVA

python3 - <<'PY'
J = "src/client/java/com/domainexpansion"

def edit(name, old, new):
    path = f"{J}/{name}.java"
    s = open(path).read()
    if new in s and not old.startswith("private "): return
    if old.startswith("private ") and old not in s and new in s: return
    if old not in s: raise SystemExit("Could not update " + path)
    open(path, "w").write(s.replace(old, new, 1))

edit("DomainBlocks", "private static boolean isVisible(", "static boolean isVisible(")
edit("DomainBlocks", "private static boolean isHidden(", "static boolean isHidden(")
edit("DomainBlocks", "if (!applied || isVisible(state)) {",
     "if (!applied || DomainRules.mode(state) == DomainRules.Mode.TEXTURED) {")
edit("DomainBlocks", "if (isHidden(state)) return;",
     "if (DomainRules.mode(state) == DomainRules.Mode.HIDDEN) return;")
edit("DomainExpansionClient", "DomainConfig.load();", "DomainConfig.load();\n        DomainRules.load();")
edit("DomainSettingsScreen", '        addRenderableWidget(Button.builder(Component.literal("Done")',
     '''        addRenderableWidget(Button.builder(Component.literal("Blocks..."),
                        b -> minecraft.gui.setScreen(new DomainBlockScreen()))
                .bounds(width / 2 - 100, height / 4 + row++ * 24, 200, 20).build());
        addRenderableWidget(Button.builder(Component.literal("Done")''')
PY
echo "Done. Now run: ./gradlew build"