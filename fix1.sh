#!/usr/bin/env bash
# Stops outlines being drawn over textured things. Upload this file, then:  bash fix.sh
set -euo pipefail
[ -f src/client/java/com/domainexpansion/DomainRules.java ] || { echo "Run update.sh first."; exit 1; }

python3 - <<'PY'
def edit(path, old, new):
    s = open(path).read()
    if new in s: return
    if old not in s: raise SystemExit("Could not update " + path)
    open(path, "w").write(s.replace(old, new, 1))

shader = "src/main/resources/assets/domainexpansion/shaders/post/silhouette.fsh"
edit(shader, "void main() {", """// 1 if this pixel and everything close to it is black, so lines stay off textured things.
float blackAround(ivec2 p) {
    ivec2 hi = textureSize(InSampler, 0) - 1;
    float brightest = 0.0;
    for (int x = -2; x <= 2; x++) {
        for (int y = -2; y <= 2; y++) {
            vec3 s = texelFetch(InSampler, clamp(p + ivec2(x, y), ivec2(0), hi), 0).rgb;
            brightest = max(brightest, max(s.r, max(s.g, s.b)));
        }
    }
    return 1.0 - step(0.08, brightest);
}

void main() {""")
edit(shader, "float dark = 1.0 - step(0.08, max(color.r, max(color.g, color.b)));",
     "float dark = blackAround(p);")

# Textured blocks are drawn at full brightness, so shadows cannot make them look black.
edit("src/client/java/com/domainexpansion/DomainBlocks.java",
     """            if (!applied || DomainRules.mode(state) == DomainRules.Mode.TEXTURED) {
                super.emitQuads(emitter, level, pos, state, random, cullTest);
                return;
            }
""", """            if (!applied) {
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
""")
PY
sed -i 's/^version=.*/version=1.1.1/' gradle.properties
./gradlew clean build
ls -l build/libs