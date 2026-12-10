# Runa Hrafnsdottir — visual seed

`runa_starter_seed_v1.png` is the first visual-target candidate for Runa's starter outfit.
It is identity/concept source art, not a runtime animation frame.

## Locked direction

- Role: Arcanist starter hero.
- Camera target: orthographic isometric gameplay view from above.
- Signature hair: raven-black, high asymmetric ponytail, paired temple braids and one frost-blue streak.
- Outfit tier: layered indigo wool, charcoal mantle, practical trousers, leather boots/bracers and reagent pouches.
- Equipment: simple ashwood staff, small rough pale-blue crystal and restrained cold magic.
- Excluded from the starter tier: large hat, heavy armor, legendary robes, ornate runes and excessive glow.
- Background: transparent; gameplay shadow and spell effects remain separate.

## Production status

- Source: generated with the built-in image generation tool on 2026-12-10.
- Status: identity seed and ten 8-direction key-pose sheets generated; awaiting visual and native-game-scale approval.
- Animation production must use the deterministic rig/camera pipeline rather than independently generated frames.
- Future views must preserve hair silhouette, face, body proportions, outfit, staff dimensions and handedness.

## Direction sheets

The files in `direction_sheets/` use this fixed 4x2 direction order:

1. South, southwest, west, northwest.
2. North, northeast, east, southeast.

Generated action references:

- `runa_idle_8dir_v1.png`
- `runa_walk_8dir_v1.png`
- `runa_run_8dir_v1.png`
- `runa_run_8dir_v2.png` — complementary opposite-stride run frame B.
- `runa_run_8dir_v3.png` — mid-stride passing pose between the two extension frames.
- `runa_jump_8dir_v1.png`
- `runa_dodge_blink_8dir_v1.png`
- `runa_attack_8dir_v1.png`
- `runa_sit_8dir_v1.png`
- `runa_eat_8dir_v1.png`
- `runa_build_8dir_v1.png`
- `runa_craft_8dir_v1.png`

These are directional key-pose references, not complete runtime animations. Each action still needs deterministic in-between frames, aligned pivots, consistent cell bounds and in-engine testing. Blink, spell effects, dust, smoke and crafting sparks must remain separate VFX layers.

For the temporary run preview, use `v1 → v3 → v2 → v3`; v2 reverses the leading leg, while v3 carries the weight beneath the hips between the open strides.


## In-game preview (sprite)

- Atlas: `python tools/sprites/build_hero_atlas.py runa` slices every sheet into `assets/characters/sprites/runa/runa_<action>.png` (8 cells of 132x96, feet on y=88, idle 68 px tall = 1 art pixel per screen pixel at 720p, 48-colour palette, hard alpha).
- Runtime: `scripts/player/sprite_hero_visual.gd`, a camera-facing `Sprite3D` that picks the column from the hero's facing and the camera. Arcanist heroes use it by default; `F8` toggles it for any class (local only).
- Motion: run uses a real 4-step cycle; walk still alternates the walk and idle keys with a 1-pixel bob; combat and dodge actions switch to the matching pose; existing pixel FX (blink, dust, hits) play on top.
- Check: `godot --path . --script res://tests/hero_sprite_capture.gd -- docs/art/heroes/runa/in_game arcanist` (screenshots + close-ups; `runa_prancha_em_jogo.png` is the summary).
- Still needed for real animation: in-between frames per action (6 to 8 for walk and run, 4 for idle, 3 to 5 for attack), drawn at 68 px or at 2x and reduced with the script.
- Run cycle in game: the builder stacks `run_8dir_v1/v2/v3` as atlas rows (each version scaled to the same figure height, centred on the torso so strides do not slide) and `runa_atlas.json` plays them `v1 → v3 → v2 → v3` at 9 frames per second. More versions (`_v4`...) are picked up automatically; add them to `sequences` in `tools/sprites/build_hero_atlas.py`. Strip: `in_game/runa_corrida_ciclo.png`.
