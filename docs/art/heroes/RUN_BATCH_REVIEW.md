# Haldor / Runa / Bjorn: run animation draft batch

Generated using the built-in image tool, one call per character, using each hero's existing `direction_sheets/<hero>_run_8dir_v1.png` as identity, style, equipment and camera reference. Output: six chronological NE back-three-quarter running poses per sheet, 3 columns by 2 rows, 1536x1024 PNG. These are temporal sequences for one facing, not complete eight-direction animations.

Files: `<hero>/drafts/<hero>_run_ne_cycle6_attempt_01.png`, for `haldor`, `runa`, `druid`. Viewer: `run_batch_preview.html` with synchronized playback, pause, stepping and speed control.

Prompt common spec: same NE camera in every cell; stable character scale and pelvis anchor; right contact, left passing, left flight, left contact, right passing, right flight; opposite anatomical leg roles in second half; two connected arms and legs; full silhouettes and true transparent background without labels, floor or cast shadows.

Character-specific prompt locks:

- Haldor: exact brown-haired/bearded Guardian, torn ochre cape and leather/metal armor; sword in right hand, shield on left arm, painted fantasy chibi rendering.
- Runa: exact purple braided ponytail with blue accent, grey-teal cloak, purple tunic and crystal staff; staff always in right hand, left fist empty; painted fantasy chibi rendering.
- Bjorn: exact red dreadlocks, green eyes, spiral cloak and shoulder tattoo, leather/fur gear; staff strapped to back, both fists empty; retain textured pixel rendering from source.

Visual review: identities and broad equipment arrangement retained; lower rows contain repeated/similar leg arrangements rather than reliably reciprocal strides, especially Runa. Haldor's sword orientation and cape silhouette vary; inspect continuity. Bjorn has visible pose differences but still needs leg-role review. Treat all eighteen cells as generated candidate poses, not eighteen approved animation frames. Existing atlases were not changed.

Technical check: corner and central gutter alpha samples tested in the copied PNGs. This checks sampled transparency, not exhaustive matte quality or in-game readiness. Next gate: motion review, select or correct useful phases, normalize anchors and inspect at native scale before extending other facings or importing.
