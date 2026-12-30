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
