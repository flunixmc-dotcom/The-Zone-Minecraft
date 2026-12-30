#!/usr/bin/env bash
# Applies stages 4 to 7. Upload this file (do not paste), then:  bash update.sh
set -euo pipefail
echo 'Applying stage 4...'
bash <<'__STAGE4__'
#!/usr/bin/env bash
# Run from the root of your repository, after stage3.sh:  bash stage4.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
A=src/main/resources/assets/domainexpansion
[ -f $J/DomainBlocks.java ] || { echo "Run stage3.sh first."; exit 1; }

# Ordinary blocks are now painted black, so everything else keeps its own texture.
python3 - <<'PY'
p = "src/client/java/com/domainexpansion/DomainBlocks.java"
s = open(p).read()
if "isVisible" not in s:
    s = s.replace("""            if (applied && isHidden(state)) return;
            super.emitQuads(emitter, level, pos, state, random, cullTest);
""", """            if (!applied || isVisible(state)) {
                super.emitQuads(emitter, level, pos, state, random, cullTest);
                return;
            }
            if (isHidden(state)) return;

            emitter.pushTransform(quad -> {
                quad.color(0xFF000000, 0xFF000000, 0xFF000000, 0xFF000000);
                quad.tintIndex(-1);
                return true;
            });
            super.emitQuads(emitter, level, pos, state, random, cullTest);
            emitter.popTransform();
""")
    s = s.replace("return applied && isHidden(state) ? null :", "return applied ? null :")
    s = s.replace("""    private static boolean isHidden(""", """    private static final Set<String> VISIBLE = Set.of(
            "sand", "red_sand", "gravel", "suspicious_sand", "suspicious_gravel", "dragon_egg",
            "pointed_dripstone", "fire", "soul_fire", "magma_block", "cactus", "sweet_berry_bush",
            "wither_rose", "cobweb", "powder_snow", "soul_sand", "honey_block", "slime_block", "tnt",
            "tripwire", "tripwire_hook", "redstone_wire", "piston", "sticky_piston", "piston_head",
            "dispenser", "dropper", "observer", "trapped_chest", "sculk_sensor",
            "calibrated_sculk_sensor", "sculk_shrieker", "respawn_anchor", "ladder", "scaffolding",
            "nether_portal", "end_portal", "tall_grass", "large_fern");

    private static boolean isVisible(BlockState state) {
        String name = BuiltInRegistries.BLOCK.getKey(state.getBlock()).getPath();
        return VISIBLE.contains(name)
                || name.endsWith("_concrete_powder") || name.endsWith("anvil")
                || name.endsWith("campfire") || name.endsWith("_pressure_plate")
                || name.endsWith("_bed") || name.contains("vine");
    }

    private static boolean isHidden(""")
    s = s.replace("import java.util.function.Predicate;", "import java.util.Set;\nimport java.util.function.Predicate;")
    s = s.replace("import net.minecraft.core.Direction;", "import net.minecraft.core.Direction;\nimport net.minecraft.core.registries.BuiltInRegistries;")
    open(p, "w").write(s)

# The shader, plus one effect file for each frame of the opening wave.
import json, os
a = "src/main/resources/assets/domainexpansion"
os.makedirs(a + "/post_effect", exist_ok=True)

def effect(radius):
    return {"targets": {"swap": {}}, "passes": [
        {"vertex_shader": "minecraft:core/screenquad",
         "fragment_shader": "domainexpansion:post/silhouette",
         "inputs": [{"sampler_name": "In", "target": "minecraft:main"},
                    {"sampler_name": "Depth", "target": "minecraft:main", "use_depth_buffer": True}],
         "uniforms": {"DomainConfig": [{"name": "Radius", "type": "float", "value": radius}]},
         "output": "swap"},
        {"vertex_shader": "minecraft:core/screenquad",
         "fragment_shader": "minecraft:post/blit",
         "inputs": [{"sampler_name": "In", "target": "swap"}],
         "uniforms": {"BlitConfig": [{"name": "ColorModulate", "type": "vec4", "value": [1.0, 1.0, 1.0, 1.0]}]},
         "output": "minecraft:main"}]}

for i in range(30):
    json.dump(effect(round(1.5 * (200 / 1.5) ** (i / 29), 2)), open(f"{a}/post_effect/wave_{i}.json", "w"))
json.dump(effect(100000.0), open(a + "/post_effect/domain.json", "w"))
PY

cat > $A/shaders/post/silhouette.fsh <<'GLSL'
#version 330
#extension GL_ARB_separate_shader_objects : require

uniform sampler2D InSampler;
uniform sampler2D DepthSampler;

layout(std140) uniform DomainConfig {
    float Radius;
};

layout(location = 0) in vec2 texCoord;
layout(location = 0) out vec4 fragColor;

const vec3 EDGE = vec3(0.45, 0.8, 1.0);

float depthAt(ivec2 p) {
    return texelFetch(DepthSampler, clamp(p, ivec2(0), textureSize(DepthSampler, 0) - 1), 0).r;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec3 color = texelFetch(InSampler, p, 0).rgb;
    float c = depthAt(p);

    // Sky: black with small stars.
    if (c <= 0.0 || c >= 1.0) {
        float seed = hash(vec2(p / 3));
        float star = step(0.996, seed) * step(length(vec2(p % 3) - 1.0), 0.5);
        fragColor = vec4(vec3(star * (0.4 + 0.6 * fract(seed * 917.0))), 1.0);
        return;
    }

    float bend = abs(depthAt(p - ivec2(1, 0)) + depthAt(p + ivec2(1, 0)) - 2.0 * c)
               + abs(depthAt(p - ivec2(0, 1)) + depthAt(p + ivec2(0, 1)) - 2.0 * c);
    float nearness = max(min(c, 1.0 - c), 0.000001);
    float distance = 0.05 / nearness; // rough distance in blocks

    // Only black surfaces get outlines. Textured things are left as they are.
    float dark = 1.0 - step(0.08, max(color.r, max(color.g, color.b)));
    float edge = step(0.0004, bend / nearness) * dark;

    // Fainter far away, so distant edges do not merge into solid blue.
    edge *= mix(1.0, 0.12, smoothstep(16.0, 80.0, distance));

    // Opening wave: outlines appear behind a glowing front.
    edge *= step(distance, Radius);
    float glow = (1.0 - smoothstep(0.0, 1.0 + Radius * 0.08, abs(distance - Radius))) * 0.6;

    fragColor = vec4(mix(color, EDGE, edge) + EDGE * glow, 1.0);
}
GLSL

python3 - <<'PY'
p = "src/client/java/com/domainexpansion/DomainState.java"
s = open(p).read()
if "openTicks" not in s:
    s = s.replace("private static int cooldown;", "private static int cooldown;\n    private static int openTicks;")
    s = s.replace("        active = true;\n", "        active = true;\n        openTicks = 0;\n")
    s = s.replace("        if (cooldown > 0) cooldown--;\n", "        if (cooldown > 0) cooldown--;\n        if (active && openTicks < 30) openTicks++;\n")
    s = s.replace("public static int cooldownSeconds()", "public static int openTicks() { return openTicks; }\n\n    public static int cooldownSeconds()")
    open(p, "w").write(s)

p = "src/client/java/com/domainexpansion/DomainRenderer.java"
s = open(p).read()
if "wave_" not in s:
    s = s.replace("getPostChain(EFFECT,", """getPostChain(
                    DomainState.openTicks() < 30
                            ? Identifier.fromNamespaceAndPath("domainexpansion", "wave_" + DomainState.openTicks())
                            : EFFECT,""")
    open(p, "w").write(s)
PY
echo "Done. Now run: ./gradlew build"
__STAGE4__
echo 'Applying stage 5...'
bash <<'__STAGE5__'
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
__STAGE5__
echo 'Applying stage 6...'
bash <<'__STAGE6__'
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
__STAGE6__
echo 'Applying stage 7...'
bash <<'__STAGE7__'
#!/usr/bin/env bash
# Adds the pause menu button and marks the build as 1.1.0:  bash stage7.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
[ -f $J/DomainBlockScreen.java ] || { echo "Run stage6.sh first."; exit 1; }

python3 - <<'PY'
path = "src/client/java/com/domainexpansion/DomainExpansionClient.java"
s = open(path).read()
if "PauseScreen" not in s:
    s = s.replace("public void onInitializeClient() {", """public void onInitializeClient() {
        ScreenEvents.AFTER_INIT.register((client, screen, width, height) -> {
            if (screen instanceof PauseScreen) {
                Screens.getWidgets(screen).add(Button.builder(Component.literal("Domain settings"),
                        button -> client.gui.setScreen(new DomainSettingsScreen()))
                        .bounds(8, 8, 110, 20).build());
            }
        });""", 1)
    s = s.replace("import net.minecraft.client.KeyMapping;", """import net.minecraft.client.KeyMapping;
import net.minecraft.client.gui.components.Button;
import net.minecraft.client.gui.screens.PauseScreen;""")
    s = s.replace("import net.fabricmc.api.ClientModInitializer;", """import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.screen.v1.ScreenEvents;
import net.fabricmc.fabric.api.client.screen.v1.Screens;""")
    open(path, "w").write(s)
PY
sed -i 's/^version=.*/version=1.1.0/' gradle.properties
echo "Done. Now run: ./gradlew clean build"
__STAGE7__
if ./gradlew clean build; then
  ls -l build/libs
else
  echo "BUILD FAILED. Send the lines containing error:"; exit 1
fi