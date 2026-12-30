#!/usr/bin/env bash
# Run from the root of your repository, after stage2.sh:  bash stage3.sh
set -euo pipefail
J=src/client/java/com/domainexpansion
[ -f $J/DomainRenderer.java ] || { echo "Run stage2.sh first."; exit 1; }

cat > $J/DomainBlocks.java <<'JAVA'
package com.domainexpansion;

import java.util.function.Predicate;

import org.jspecify.annotations.Nullable;

import net.minecraft.client.renderer.block.BlockAndTintGetter;
import net.minecraft.client.renderer.block.dispatch.BlockStateModel;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.tags.BlockTags;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.world.level.block.state.BlockState;

import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.model.loading.v1.ModelLoadingPlugin;
import net.fabricmc.fabric.api.client.model.loading.v1.ModelModifier;
import net.fabricmc.fabric.api.client.model.loading.v1.wrapper.WrapperBlockStateModel;
import net.fabricmc.fabric.api.client.renderer.v1.mesh.QuadEmitter;

/** Hides small plants and makes leaves solid while the domain is open. */
public final class DomainBlocks {
    private static volatile boolean applied;
    private static boolean savedCutoutLeaves;

    public static void init() {
        ModelLoadingPlugin.register(plugin -> plugin.modifyBlockModelAfterBake()
                .register(ModelModifier.WRAP_PHASE, (model, context) -> new Hideable(model)));

        ClientTickEvents.END_CLIENT_TICK.register(client -> {
            boolean active = DomainState.isActive();
            if (active == applied) return;
            applied = active;

            if (active) {
                savedCutoutLeaves = client.options.cutoutLeaves().get();
                client.options.cutoutLeaves().set(false);
            } else {
                client.options.cutoutLeaves().set(savedCutoutLeaves);
            }
            // Rebuild the terrain so the change shows.
            if (client.level != null) client.levelExtractor.allChanged();
        });
    }

    private static boolean isHidden(BlockState state) {
        if (state.is(Blocks.WITHER_ROSE)) return false; // it hurts, so it stays
        return state.is(BlockTags.SMALL_FLOWERS)
                || state.is(Blocks.SHORT_GRASS) || state.is(Blocks.FERN) || state.is(Blocks.DEAD_BUSH)
                || state.is(Blocks.SUNFLOWER) || state.is(Blocks.LILAC)
                || state.is(Blocks.ROSE_BUSH) || state.is(Blocks.PEONY)
                || state.is(Blocks.PINK_PETALS) || state.is(Blocks.WILDFLOWERS);
    }

    private static final class Hideable extends WrapperBlockStateModel {
        Hideable(BlockStateModel model) {
            super(model);
        }

        @Override
        public void emitQuads(QuadEmitter emitter, BlockAndTintGetter level, BlockPos pos, BlockState state,
                RandomSource random, Predicate<@Nullable Direction> cullTest) {
            if (applied && isHidden(state)) return;
            super.emitQuads(emitter, level, pos, state, random, cullTest);
        }

        @Override
        @Nullable
        public Object createGeometryKey(BlockAndTintGetter level, BlockPos pos, BlockState state, RandomSource random) {
            return applied && isHidden(state) ? null : super.createGeometryKey(level, pos, state, random);
        }
    }
}
JAVA

grep -q "DomainBlocks.init" $J/DomainExpansionClient.java || \
  sed -i 's/public void onInitializeClient() {/&\n        DomainBlocks.init();/' $J/DomainExpansionClient.java
echo "Done. Now run: ./gradlew build"