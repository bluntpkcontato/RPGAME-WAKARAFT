# Bjorn Rotarson (Druid) — sprite sheets

The hero is Bjorn Rotarson (name confirmed 2026-12-10); files keep the id `druid`.

## Source

`direction_sheets/druid_<action>_8dir_v1.png`: 2000x667 strips sent in chat on 2026-12-10, **one row of 8 figures turning clockwise** (S, SE, E, NE, N, NW, W, SW), unlike the 4x2 grids of Runa and Haldor.

Actions: `idle`, `walk`, `run`, `attack` (baked green spell arcs cleaned out), `jump` (faint white haze in the alpha), `dodge_roll` (baked ground dust cleaned out).
HD portrait: `druid_starter_seed_v1.png` (aligned to Runa/Haldor's 40° isometric cel-shaded style) feeds `assets/characters/portraits/druid.png` on the Hero Select screen.
`build` (work crouch) and `mine` (pickaxe) came later as **4x2 grids** in the Runa order (S, SW, W, NW / N, NE, E, SE); the builder splits them by blobs (`layouts`) and keeps that order. Building and repairing use `build`; mining uses `mine`; chopping uses `chop` (axe), a 4x2 grid with only right-facing views (S, wind-up, E, E / N, NE, E, SE): the left side mirrors SE, E and NE (`CHOP_RIGHT`). A second axe sheet with a black, non-transparent background was not used.
Missing: `craft`, `eat`, `sit` (idle is shown), extra run frames.

## In-game preview

- Atlas: `python tools/sprites/build_hero_atlas.py druid`. The builder splits each strip by connected blobs (staff tips and sparks go to the nearest figure), clears alpha below 64, ignores bright green arcs when finding the feet, and targets 74 px for the idle pose (staff above the head). Each strip was drawn at its own scale (walk 13 % smaller than idle, attack 26 %), so every action is rescaled to the idle body area (`match_area`), with the small extra spread of action poses measured on Runa and Haldor (`POSE_SPREAD`). Cells are 132x112 (baseline 104) so the jump is not cut.
- Runtime: Druid class uses this sprite by default (`CLASS_HERO` in `scripts/player/sprite_hero_visual.gd`); `F8` toggles it.
- Check: `godot --path . --script res://tests/hero_sprite_capture.gd -- docs/art/heroes/druid/in_game druid` (`druid_prancha_em_jogo.png` is the summary).
- Spell arcs and dust baked into the attack and roll should move to separate VFX layers when the final frames are drawn.
