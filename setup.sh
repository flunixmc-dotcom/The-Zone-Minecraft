#!/usr/bin/env bash
# Run from the root of your (empty) repository:  bash setup.sh
set -euo pipefail
if [ -e src ] || [ -e build.gradle ]; then echo "src/ or build.gradle already exists, stopping."; exit 1; fi

tmp=$(mktemp -d)
git clone -q --depth 1 -b 26.3 https://github.com/FabricMC/fabric-example-mod "$tmp"
cp -r "$tmp"/{gradle,gradlew,gradlew.bat,build.gradle,settings.gradle,gradle.properties} .
[ -e .gitignore ] || cp "$tmp/.gitignore" .
rm -rf "$tmp"

sed -i 's/^fabric_api_version=.*/fabric_api_version=0.168.0+26.3/; s/^group=.*/group=com.domainexpansion/' gradle.properties
sed -i "s/rootProject.name = .*/rootProject.name = 'domain-expansion'/" settings.gradle
sed -i 's/"modid"/"domainexpansion"/' build.gradle

J=src/client/java/com/domainexpansion
R=src/main/resources
mkdir -p $J $R/assets/domainexpansion/lang

cat > $R/fabric.mod.json <<'JSON'
{
  "schemaVersion": 1,
  "id": "domainexpansion",
  "version": "${version}",
  "name": "Domain Expansion",
  "description": "A focus mode for combat and traps.",
  "environment": "client",
  "entrypoints": { "client": ["com.domainexpansion.DomainExpansionClient"] },
  "depends": {
    "fabricloader": ">=0.20.1",
    "minecraft": "~26.3",
    "java": ">=25",
    "fabric-api": ">=0.168.0"
  }
}
JSON

cat > $R/assets/domainexpansion/lang/en_us.json <<'JSON'
{
  "key.category.domainexpansion.main": "Domain Expansion",
  "key.domainexpansion.toggle": "Toggle domain"
}
JSON

cat > $J/DomainState.java <<'JAVA'
package com.domainexpansion;

/** Whether the domain is open, plus the cooldown that starts when it closes. */
public final class DomainState {
    private static final int COOLDOWN_TICKS = 10 * 20;
    private static boolean active;
    private static int cooldown;

    public static boolean isActive() { return active; }

    public static int cooldownSeconds() { return (cooldown + 19) / 20; }

    /** Returns false if the cooldown blocked opening. */
    public static boolean toggle() {
        if (active) {
            active = false;
            cooldown = COOLDOWN_TICKS;
            return true;
        }
        if (cooldown > 0) return false;
        active = true;
        return true;
    }

    public static void tick() {
        if (cooldown > 0) cooldown--;
    }

    public static void reset() {
        active = false;
        cooldown = 0;
    }
}
JAVA

cat > $J/DomainExpansionClient.java <<'JAVA'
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
JAVA

chmod +x gradlew
echo "Done. Now run: ./gradlew build"