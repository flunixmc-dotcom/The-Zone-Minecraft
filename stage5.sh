#!/usr/bin/env bash
# Run from the root of your repository, after stage4.sh:  bash stage5.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
A=src/main/resources/assets/domainexpansion
[ -f $A/post_effect/wave_0.json ] || [ -f $J/DomainConfig.java ] || { echo "Run stage4.sh first."; exit 1; }

cat > $J/DomainConfig.java <<'JAVA'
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
JAVA

cat > $J/DomainSettingsScreen.java <<'JAVA'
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
JAVA

cat > $J/DomainMusic.java <<'JAVA'
package com.domainexpansion;

import net.minecraft.client.resources.sounds.SimpleSoundInstance;
import net.minecraft.resources.Identifier;
import net.minecraft.sounds.SoundEvent;

import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;

/** Plays the chosen track, on repeat, while the domain is open. */
public final class DomainMusic {
    private static final String[] IDS = { null, "minecraft:music_disc.pigstep",
            "minecraft:music_disc.otherside", "minecraft:music_disc.creator", "domainexpansion:zone" };

    private static SimpleSoundInstance playing;
    private static int track, volume, age;

    public static void init() {
        ClientTickEvents.END_CLIENT_TICK.register(client -> {
            int wanted = DomainState.isActive() ? DomainConfig.music : 0;

            if (playing != null && (wanted != track || DomainConfig.volume != volume)) {
                client.getSoundManager().stop(playing);
                playing = null;
            }
            if (wanted == 0) return;

            client.getMusicManager().stopPlaying(); // keep the normal game music out of the way
            if (playing != null && (++age < 40 || client.getSoundManager().isActive(playing))) return;

            track = wanted;
            volume = DomainConfig.volume;
            age = 0;
            SoundEvent event = SoundEvent.createVariableRangeEvent(Identifier.parse(IDS[track]));
            playing = SimpleSoundInstance.forUI(event, 1.0F, (volume + 1) * 0.25F);
            client.getSoundManager().play(playing);
        });
    }
}
JAVA

# A slot for your own track: put it at assets/domainexpansion/sounds/zone.ogg
mkdir -p $A/sounds
cat > $A/sounds.json <<'JSON'
{ "zone": { "sounds": [ { "name": "domainexpansion:zone", "stream": true } ] } }
JSON

python3 - <<'PY'
import json, os, glob
J = "src/client/java/com/domainexpansion"
A = "src/main/resources/assets/domainexpansion"

def edit(path, old, new):
    s = open(path).read()
    if new in s: return
    if old not in s: raise SystemExit("Could not update " + path)
    open(path, "w").write(s.replace(old, new, 1))

shader = A + "/shaders/post/silhouette.fsh"
s = open(shader).read()
if "vec3 EdgeColor;" not in s:
    s = s.replace("    float Radius;\n", "    float Radius;\n    vec3 EdgeColor;\n    float Stars;\n    float FadeStart;\n")
    s = s.replace("const vec3 EDGE = vec3(0.45, 0.8, 1.0);\n", "")
    s = s.replace("EDGE", "EdgeColor")
    s = s.replace("float star = step(", "float star = Stars * step(")
    s = s.replace("smoothstep(16.0, 80.0, distance)", "smoothstep(FadeStart, FadeStart * 5.0, distance)")
    open(shader, "w").write(s)

# Settings are baked into effect files, one for each combination.
colors = [[0.45, 0.8, 1.0], [1.0, 0.25, 0.25], [0.7, 0.4, 1.0], [0.3, 1.0, 0.5], [1.0, 1.0, 1.0]]
fades = [8.0, 16.0, 32.0]

def effect(radius, color, stars, fade):
    uniforms = [("Radius", "float", radius), ("EdgeColor", "vec3", color),
                ("Stars", "float", stars), ("FadeStart", "float", fade)]
    return {"targets": {"swap": {}}, "passes": [
        {"vertex_shader": "minecraft:core/screenquad",
         "fragment_shader": "domainexpansion:post/silhouette",
         "inputs": [{"sampler_name": "In", "target": "minecraft:main"},
                    {"sampler_name": "Depth", "target": "minecraft:main", "use_depth_buffer": True}],
         "uniforms": {"DomainConfig": [{"name": n, "type": t, "value": v} for n, t, v in uniforms]},
         "output": "swap"},
        {"vertex_shader": "minecraft:core/screenquad",
         "fragment_shader": "minecraft:post/blit",
         "inputs": [{"sampler_name": "In", "target": "swap"}],
         "uniforms": {"BlitConfig": [{"name": "ColorModulate", "type": "vec4", "value": [1.0, 1.0, 1.0, 1.0]}]},
         "output": "minecraft:main"}]}

for old in glob.glob(A + "/post_effect/*.json"):
    os.remove(old)

def write(name, data):
    with open(f"{A}/post_effect/{name}.json", "w") as f:
        json.dump(data, f)

for c, color in enumerate(colors):
    for k, stars in enumerate([1.0, 0.0]):
        for i in range(30):
            write(f"wave_{c}_{k}_{i}", effect(round(1.5 * (200 / 1.5) ** (i / 29), 2), color, stars, 16.0))
        for d, fade in enumerate(fades):
            write(f"domain_{c}_{k}_{d}", effect(100000.0, color, stars, fade))

renderer = J + "/DomainRenderer.java"
s = open(renderer).read()
if "effectName" not in s:
    start = s.index("            PostChain chain =")
    end = s.index("            if (chain != null)")
    s = s[:start] + """            PostChain chain = client.getShaderManager().getPostChain(
                    Identifier.fromNamespaceAndPath("domainexpansion", effectName()), LevelTargetBundle.MAIN_TARGETS);
""" + s[end:]
    s = s.replace("""    private static final Identifier EFFECT = Identifier.fromNamespaceAndPath("domainexpansion", "domain");
""", """    private static String effectName() {
        String look = DomainConfig.color + "_" + DomainConfig.sky + "_";
        int frame = DomainState.openTicks();
        return frame < 30 ? "wave_" + look + frame : "domain_" + look + DomainConfig.fade;
    }
""")
    open(renderer, "w").write(s)

main = J + "/DomainExpansionClient.java"
edit(main, "public void onInitializeClient() {",
     "public void onInitializeClient() {\n        DomainConfig.load();\n        DomainMusic.init();")
edit(main, "        ClientTickEvents.END_CLIENT_TICK.register(client -> {\n",
     """        KeyMapping settings = KeyMappingHelper.registerKeyMapping(new KeyMapping(
                "key.domainexpansion.settings", InputConstants.Type.KEYBOARD, InputConstants.KEY_O, category));

        ClientTickEvents.END_CLIENT_TICK.register(client -> {
            while (settings.consumeClick()) client.gui.setScreen(new DomainSettingsScreen());
""")
edit(A + "/lang/en_us.json", '"key.domainexpansion.toggle": "Toggle domain"',
     '"key.domainexpansion.toggle": "Toggle domain",\n  "key.domainexpansion.settings": "Domain settings"')
PY
echo "Done. Now run: ./gradlew build"