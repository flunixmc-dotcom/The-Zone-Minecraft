package com.domainexpansion;

import java.io.IOException;
import java.io.Reader;
import java.io.Writer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Properties;

import net.fabricmc.loader.api.FabricLoader;

/** The saved settings. Each one is an index into its list of choices. */
public final class DomainConfig {
    public static final String[] COLORS = { "Light blue", "Red", "Purple", "Green", "White" };
    public static final String[] SKIES = { "Stars", "Plain black" };
    public static final String[] FADES = { "Short", "Medium", "Far" };
    public static final String[] MUSIC = { "None", "Pigstep", "Otherside", "Creator", "Custom (zone.ogg)" };
    public static final String[] VOLUMES = { "25%", "50%", "75%", "100%" };

    public static int color, sky, fade = 1, music, volume = 2;

    private static final Path FILE = FabricLoader.getInstance().getConfigDir().resolve("domainexpansion.properties");

    public static void load() {
        if (!Files.exists(FILE)) return;
        Properties p = new Properties();
        try (Reader reader = Files.newBufferedReader(FILE)) {
            p.load(reader);
        } catch (IOException e) {
            return;
        }
        color = read(p, "color", color, COLORS);
        sky = read(p, "sky", sky, SKIES);
        fade = read(p, "fade", fade, FADES);
        music = read(p, "music", music, MUSIC);
        volume = read(p, "volume", volume, VOLUMES);
    }

    public static void save() {
        Properties p = new Properties();
        p.setProperty("color", Integer.toString(color));
        p.setProperty("sky", Integer.toString(sky));
        p.setProperty("fade", Integer.toString(fade));
        p.setProperty("music", Integer.toString(music));
        p.setProperty("volume", Integer.toString(volume));
        try (Writer writer = Files.newBufferedWriter(FILE)) {
            p.store(writer, "Domain Expansion");
        } catch (IOException e) {
            System.err.println("Could not save Domain Expansion settings: " + e);
        }
    }

    private static int read(Properties p, String key, int fallback, String[] choices) {
        try {
            int value = Integer.parseInt(p.getProperty(key));
            return value >= 0 && value < choices.length ? value : fallback;
        } catch (NumberFormatException e) {
            return fallback;
        }
    }
}
