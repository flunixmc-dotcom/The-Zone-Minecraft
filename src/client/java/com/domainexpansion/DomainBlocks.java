package com.domainexpansion;

import java.util.Set;
import java.util.function.Predicate;

import org.jspecify.annotations.Nullable;

import net.minecraft.client.renderer.block.BlockAndTintGetter;
import net.minecraft.client.renderer.block.dispatch.BlockStateModel;
import net.minecraft.core.BlockPos;
import net.minecraft.core.Direction;
import net.minecraft.core.registries.BuiltInRegistries;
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

    private static final Set<String> VISIBLE = Set.of(
            "sand", "red_sand", "gravel", "suspicious_sand", "suspicious_gravel", "dragon_egg",
            "pointed_dripstone", "fire", "soul_fire", "magma_block", "cactus", "sweet_berry_bush",
            "wither_rose", "cobweb", "powder_snow", "soul_sand", "honey_block", "slime_block", "tnt",
            "tripwire", "tripwire_hook", "redstone_wire", "piston", "sticky_piston", "piston_head",
            "dispenser", "dropper", "observer", "trapped_chest", "sculk_sensor",
            "calibrated_sculk_sensor", "sculk_shrieker", "respawn_anchor", "ladder", "scaffolding",
            "nether_portal", "end_portal", "tall_grass", "large_fern");

    static boolean isVisible(BlockState state) {
        String name = BuiltInRegistries.BLOCK.getKey(state.getBlock()).getPath();
        return VISIBLE.contains(name)
                || name.endsWith("_concrete_powder") || name.endsWith("anvil")
                || name.endsWith("campfire") || name.endsWith("_pressure_plate")
                || name.endsWith("_bed") || name.contains("vine");
    }

    static boolean isHidden(BlockState state) {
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
            if (!applied) {
                super.emitQuads(emitter, level, pos, state, random, cullTest);
                return;
            }
            if (DomainRules.mode(state) == DomainRules.Mode.TEXTURED) {
                emitter.pushTransform(quad -> {
                    quad.emissive(true);
                    return true;
                });
                super.emitQuads(emitter, level, pos, state, random, cullTest);
                emitter.popTransform();
                return;
            }
            if (DomainRules.mode(state) == DomainRules.Mode.HIDDEN) return;

            emitter.pushTransform(quad -> {
                quad.color(0xFF000000, 0xFF000000, 0xFF000000, 0xFF000000);
                quad.tintIndex(-1);
                return true;
            });
            super.emitQuads(emitter, level, pos, state, random, cullTest);
            emitter.popTransform();
        }

        @Override
        @Nullable
        public Object createGeometryKey(BlockAndTintGetter level, BlockPos pos, BlockState state, RandomSource random) {
            return applied ? null : super.createGeometryKey(level, pos, state, random);
        }
    }
}
