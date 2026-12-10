# Druid spirits — wolf and bear

Sheets sent in chat on 2026-12-10, saved in `wolf/` and `bear/direction_sheets/`.
They are 4x2 grids turning clockwise (S, SE, E, NE / N, NW, W, SW), two versions each of `walk` and `attack`, played as a two-frame loop.

## In the game

- Build the atlases with `python tools/sprites/build_hero_atlas.py wolf bear`. The output goes to `assets/characters/sprites/<kind>/`.
- Painted art keeps its soft glow:
  - no pixel cut and no colour quantize (`soft` in the atlas json);
  - the grey background haze of `bear_walk_v2` is removed;
  - figures are split by their solid blobs, with sparks and glow joined to the nearest figure.
- Sizes:
  - The wolf's median walk figure is 44 px, the bear's 60 px; the druid is 68.
  - Attack sheets are scaled by canvas width so the creature keeps its size.
- `scripts/game/spirits.gd` draws the sprite through `SpriteHeroVisual`; if the atlas is missing, the old low-poly beast is drawn.
  - Walking plays the walk loop, faster when the spirit moves faster.
  - A bite plays the attack frames once.
  - Standing still shows the first walk frame (no idle sheet yet).
- Check: `godot --path . --script res://tests/hero_sprite_capture.gd -- <folder> druid` covers both spirits. `espiritos_em_jogo.png` shows walking, standing and biting.

## Missing

- An idle loop for each spirit.
- Summon and dismiss frames.
- The spell arcs on the attack sheets are painted in; they would read better as separate VFX.
