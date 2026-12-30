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