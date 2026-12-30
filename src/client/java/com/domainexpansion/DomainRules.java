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
