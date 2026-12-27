"""Receitas dos efeitos: chave -> (versões, volume em dB, camadas...). Ver build_sfx.py.
Volumes por família: passo -30, interface -26, coleta -23, golpe -20, poder -18, chefe -16."""


def RECIPES(L):
    R = {}
    bam = "swish-bamboo*/swosh-0[1-9]*|swish-bamboo*/swosh-1*"
    bamh = "swish-bamboo*/swosh-2[4,9]*|swish-bamboo*/swosh-3[0,3,4,7,8]*"
    punch = "punches/hits/hit0*|punches/hits/hit1*"
    punch2 = "punches/hits/hit2*|punches/hits/hit3*"
    clash = "@combat_sword/sfx/sword-knife-clash-[0-3]*"
    fire = "rpg80/spell_fire_0*"
    icesh = "ice-breaking*/IceShatters/*.ogg"

    # --- Golpes no ar
    R["swing_light"] = (6, -23, L(bam, 0, -1), L("swishes/swishes/*", -6, -4), L("air", -9, sec=0.2, a=700, b=3200))
    R["swing_dual"] = (6, -23, L(bam, 0, 3), L("rpg80/blade_0*", -9, 3, hp=1500, cut=0.22), L("swishes/swishes/*", -6, 0))
    R["swing_heavy"] = (4, -20, L(bamh, 0, -5, cut=0.5), L("air", -3, sec=0.4, a=220, b=1500, top=0.5), L("rpg80/blade_0*", -14, -3, at=0.08, hp=1200))
    R["swing_claw"] = (5, -22, L(bam, 0, -3), L("air", -4, sec=0.22, a=900, b=4200, top=0.3), L("creature2/attack_0[1,5]*", -10, -4))
    R["swing_vine"] = (4, -22, L(bamh, 0, 0, cut=0.45), L("kddsteps/leaves*", -7, 2, at=0.06), L("rpg80/wood_0[1-3]*", -12, 4, at=0.1))
    R["dash"] = (4, -23, L("air", 0, sec=0.34, a=350, b=2400, top=0.3), L("rpgpack/RPG Sound Pack/inventory/cloth*", -7), L("kddsteps/gravel*", -14, at=0.02))
    R["whirl"] = (3, -20, L("air", 0, sec=0.55, a=260, b=1900, top=0.5), L(bamh, -4, -4, cut=0.5), L(bam, -6, -2, at=0.22))

    # --- Impacto por material do alvo
    R["hit_flesh"] = (7, -20, L(punch, 0, 0, cut=0.3), L("rpg80/blade_0*", -9, -2, hp=900, cut=0.18), L("water/slime_1*", -13, -3, cut=0.2), L("sub", -5, sec=0.16, a=150, b=60))
    R["hit_gel"] = (6, -20, L("creature2/slime_0*", 0, -2), L("water/slime_0*", -4, 0), L("sub", -9, sec=0.14, a=170, b=70))
    R["hit_bone"] = (6, -20, L("bones-rattle/*", 0, -4), L("rpg80/item_wood_0*", -5, 3, cut=0.25), L(punch2, -5, 2, cut=0.22))
    R["hit_stone"] = (6, -20, L("rpg80/item_stone_0*|rpg80/stones_0[1,4]*", 0, -2, cut=0.45), L(clash, -10, 2, hp=1800, cut=0.25), L("sub", -5, sec=0.16, a=130, b=55))
    R["hit_metal"] = (6, -20, L("woodmetal/metal_hit_0*", 0, -1), L(clash, -5, -2, cut=0.35), L("sub", -8, sec=0.14, a=140, b=60))
    R["hit_ice"] = (5, -20, L(icesh, 0, 0, cut=0.45), L("sfx100v2/*glass_0[1-6]*", -8, -3, cut=0.3), L(punch, -5, -2, cut=0.25))
    R["hit_armor"] = (5, -20, L(clash, 0, -3, cut=0.35), L(punch, -2, -1, cut=0.25), L("rpg80/chain_0[1,2]*", -11, 0))
    # reforço do golpe pesado/crítico: grave + estalo por cima do impacto normal
    R["hit_big"] = (4, -19, L("sub", 2, sec=0.42, a=170, b=38, hard=2.4), L(punch2, 0, -5, cut=0.4), L("click", -7), L("rpg80/stones_0*", -13, -4, cut=0.35))

    # --- Defesa e dano no herói
    R["block"] = (5, -20, L("woodmetal/wood_hit_0*", 0, -4), L("woodmetal/metal_hit_0*", -4, -4), L("sub", -5, sec=0.16, a=130, b=55))
    R["parry"] = (3, -18, L(clash, 0, 3, cut=0.6), L("shimmer", -8, sec=0.7, base=2300, n=6, fall=7, spread=0.01), L("woodmetal/metal_hit_0*", -3, 2), L("sub", -3, sec=0.24, a=180, b=50))
    R["hurt"] = (5, -21, L(punch2, 0, -2, cut=0.3), L("rpgpack/RPG Sound Pack/inventory/cloth-heavy*", -8), L("sub", -4, sec=0.18, a=140, b=52))
    R["voice_m_hurt"] = (8, -23, L("malevoice/slightscream-*", 0, -1, j=0.4))
    R["voice_f_hurt"] = (9, -23, L("femvoice/*/Type */damaged*", 0, -2, j=0.4))
    R["voice_m_effort"] = (4, -25, L("malevoice/slightscream-0[2,8]*|malevoice/slightscream-1[1,2]*", 0, -3, j=0.3, cut=0.3))
    R["voice_f_effort"] = (9, -25, L("femvoice/*/Type */attack*", 0, -2, j=0.3))
    R["downed"] = (2, -20, L(punch2, 0, -5), L("sub", 0, sec=0.8, a=90, b=32), L("rpgpack/RPG Sound Pack/inventory/cloth-heavy*", -6, -3, at=0.1), L("tone", -10, notes=[57, 53, 48], step=0.16, sec=1.0, fall=4))
    R["heal"] = (4, -23, L("cure-magic/Cure[1-5].wav", 0, 0, cut=1.2), L("shimmer", -9, sec=0.9, base=1500))
    R["revive"] = (1, -20, L("cure-magic/Cure6.wav", 0), L("tone", -4, notes=[60, 64, 67, 72], step=0.1, sec=1.0, fall=3.5))

    # --- Tiros
    R["bow_shot"] = (6, -21, L("twang", 0, sec=0.2, hz=165), L("battle/*/Bow.wav", -2, 0, j=2, cut=0.35), L("@combat_sword/sfx/arrow-feathers-0*", -8), L("swishes/swishes/*", -7, -2, at=0.02))
    R["bow_heavy"] = (3, -19, L("twang", 1, sec=0.32, hz=112), L("battle/*/Bow.wav", 0, -5, cut=0.5), L("air", -4, sec=0.34, a=600, b=3600, top=0.15), L("sub", -5, sec=0.2, a=150, b=55))
    R["gun_shot"] = (5, -18, L("bang/shot_0*", 0, -2), L("@sidearms/gun_[1-3].wav", -3), L("bang/bang_0[2,7,8]*", -7, -2, cut=0.5), L("sub", -2, sec=0.2, a=170, b=48))
    R["gun_heavy"] = (3, -16, L("bang/cannon_0[3-5]*", 0, 0, cut=0.8), L("bang/shot_0*", -2, -3), L("sub", 1, sec=0.4, a=160, b=38, hard=2.2))
    R["handbow_shot"] = (4, -21, L("@sidearms/handbow_*.wav", 0), L("twang", -4, sec=0.12, hz=240), L("rpg80/lock_0*", -10, 3))
    R["cast_ice"] = (4, -22, L("air", 0, sec=0.26, a=1400, b=5200, top=0.2), L("shimmer", -5, sec=0.5, base=2600, n=7, fall=9), L(icesh, -13, 5, cut=0.25))
    R["cast_fire"] = (4, -22, L(fire, 0, 2, cut=0.45), L("air", -4, sec=0.26, a=400, b=2200, top=0.2))
    R["cast_thunder"] = (4, -22, L("buzz", 0, sec=0.26, hz=120, fall=12), L("@magic_thunder/zap_*.wav", -4, 0, cut=0.35), L("click", -4))
    R["cast_nature"] = (4, -22, L("swishes/swishes/*", 0, -5), L("rpg80/wood_0[1-3]*", -4, 2), L("kddsteps/leaves*", -4, 3), L("shimmer", -14, sec=0.4, base=1200, fall=9))
    R["cast_spirit"] = (3, -22, L("air", 0, sec=0.36, a=500, b=2600, top=0.3), L("shimmer", -8, sec=0.6, base=1300, fall=7))
    # --- Chegada dos tiros
    R["imp_arrow"] = (5, -21, L("woodmetal/wood_hit_0*", 0, 2, cut=0.25), L(punch, -4, 3, cut=0.18), L("click", -9))
    R["imp_ice"] = (5, -20, L(icesh, 0, 2, cut=0.5), L("shimmer", -9, sec=0.5, base=2800, fall=9), L(punch, -6, 0, cut=0.2))
    R["imp_fire"] = (5, -20, L(fire, 0, 0, cut=0.5), L("bang/bang_0*", -7, 2, cut=0.35), L("crackle", -10, sec=0.4))
    R["imp_thunder"] = (5, -20, L("buzz", -2, sec=0.24, hz=90, fall=12), L("@magic_thunder/zap_*.wav", 0, -2, cut=0.4), L("sub", -5, sec=0.16, a=190, b=60))
    R["imp_thorn"] = (5, -21, L("woodmetal/wood_cracking_0*", 0, 0), L(punch, -4, 2, cut=0.2), L("kddsteps/leaves*", -7))
    R["imp_spirit"] = (3, -21, L("air", -2, sec=0.2, a=800, b=3000, top=0.1), L(punch, 0, 3, cut=0.2), L("shimmer", -10, sec=0.4, base=1700, fall=10))
    R["ricochet"] = (2, -22, L("@sidearms/ricochet_*.wav", 0, 0))
    R["reload"] = (2, -24, L("@sidearms/reload.wav", 0, 0), L("rpg80/lock_0*", -8, 0, at=0.05))
    R["reload_snap"] = (2, -21, L("@sidearms/reload_snap.wav", 0, 0), L("shimmer", -11, sec=0.4, base=2100, n=4, fall=10))

    # --- Poderes: gelo
    R["ice_charge"] = (3, -22, L("freeze-spell-0/*", 0, 2, cut=0.8), L("shimmer", -6, sec=0.9, base=2200, fall=4, spread=0.4))
    R["ice_burst"] = (4, -17, L(icesh, 0, -4), L("ice/coldsnap.wav|ice/ice.wav", -3, 0, cut=1.0), L("sub", 0, sec=0.4, a=140, b=40), L("shimmer", -11, sec=0.9, base=2400))
    R["ice_beam"] = (2, -20, L("ice/coldsnap.wav", 0, 1), L("air", -4, sec=1.1, a=1500, b=4500, top=0.3), L("shimmer", -10, sec=1.1, base=2500, fall=2, spread=0.8))
    R["ice_wall"] = (3, -18, L(icesh, 0, -7), L("rpg80/stones_0*", -5, -4), L("rumble", -5, sec=0.7), L("freeze-spell-0/*", -7, -2, cut=0.9))
    R["ice_spike"] = (4, -20, L(icesh, 0, -2, cut=0.6), L("rpg80/stones_04*|rpg80/item_stone_0*", -6, -2), L("sub", -5, sec=0.2, a=130, b=55))
    R["frozen"] = (3, -20, L("freeze-spell-0/*", 0, 4, cut=0.7), L(icesh, -5, 4, at=0.05, cut=0.4))
    # fogo
    R["fire_charge"] = (3, -22, L(fire, 0, -2, att=0.25), L("air", -5, sec=0.5, a=250, b=1500, top=0.7))
    R["fire_burst"] = (4, -17, L("bang/bang_0[1,3,4,5]*", 0, -2), L(fire, 0, -2), L("sub", 1, sec=0.5, a=150, b=36), L("crackle", -12, sec=0.9))
    R["fire_meteor"] = (2, -15, L("bang/cannon_0[1,2]*", 0, -3), L(fire, -2, -4), L("sub", 3, sec=0.8, a=130, b=30, hard=2.4), L("rumble", -2, sec=1.2, fall=2.6), L("rpg80/stones_0*", -8, -4, at=0.08))
    R["fire_ring"] = (3, -18, L("rpg80/spell_fire_0[3,4]*", 0, -1), L("air", -3, sec=0.6, a=250, b=1800, top=0.3), L("sub", -4, sec=0.3, a=120, b=42))
    R["fire_breath"] = (2, -19, L("rpg80/spell_fire_0[3,4]*", 0, -4), L("air", -2, sec=1.0, a=300, b=1500, top=0.25), L("crackle", -9, sec=1.0, fall=1.5))
    # raio
    R["thunder_charge"] = (3, -22, L("buzz", 0, sec=0.5, hz=70, fall=1.5, ), L("crackle", -4, sec=0.5, per=90, hz=3000, fall=1), L("@magic_thunder/zap_*.wav", -7, -3))
    R["thunder_big"] = (3, -16, L("@magic_thunder/thunder_*.wav", 0, 0, cut=1.8), L("buzz", -5, sec=0.3, hz=80, fall=10), L("bang/bang_0*", -4, -3), L("sub", 2, sec=0.6, a=170, b=34, hard=2.4))
    R["thunder_strike"] = (4, -20, L("@magic_thunder/thunder_*.wav", 0, 3, cut=0.8), L("click", -2), L("sub", -3, sec=0.25, a=170, b=48))
    R["zap"] = (5, -21, L("@magic_thunder/zap_*.wav", 0, 0), L("buzz", -4, sec=0.24, hz=105, fall=11))
    # aço, terra, luz
    R["quake"] = (4, -16, L("rpg80/stones_0*", 0, -5), L("bang/cannon_0[3-5]*", -3, -4), L("sub", 3, sec=0.6, a=130, b=32, hard=2.4), L("rumble", -3, sec=0.9))
    R["warcry"] = (2, -17, L("rpgpack/*/NPC/ogre/ogre[2,4]*", 0, -2), L("creature2/roar_0*", -5, -5), L("sub", -3, sec=0.6, a=110, b=45), L("air", -8, sec=0.7, a=200, b=1100))
    R["shield_up"] = (3, -19, L("woodmetal/metal_hit_0*", 0, -5), L("shimmer", -7, sec=0.9, base=900, n=7, fall=4, spread=0.05), L("sub", -5, sec=0.3, a=120, b=50))
    R["holy"] = (3, -18, L("tone", 0, notes=[62, 69, 74], step=0.03, sec=1.1, fall=3.6), L("bang/cannon_0[3-5]*", -5, -2, cut=0.6), L("shimmer", -8, sec=1.1, base=1500), L("sub", 0, sec=0.5, a=140, b=38))
    R["blade_cross"] = (4, -18, L("rpg80/blade_0*", 0, -2), L(bamh, -1, -2, cut=0.5), L(clash, -9, 4, hp=1500, cut=0.5), L("sub", -5, sec=0.2, a=150, b=55))
    R["blade_throw"] = (2, -19, L("air", 0, sec=0.6, a=400, b=2300, top=0.3), L(bam, -3, 0), L(bam, -4, 1, at=0.13), L(bam, -6, 2, at=0.26), L("rpg80/blade_0*", -8, 2))
    R["buff"] = (3, -21, L("tone", -2, notes=[57, 64], step=0.05, sec=0.7, fall=5), L("air", 0, sec=0.6, a=300, b=1900, top=0.6), L("shimmer", -9, sec=0.7, base=1300))
    R["arcane_cast"] = (3, -22, L("@magic_spells/magical_[1-6].ogg", 0, 0, cut=0.9), L("air", -6, sec=0.4, a=500, b=2400))
    # natureza
    R["roots"] = (4, -19, L("woodmetal/wood_breaking_0*", 0, -4), L("woodmetal/wood_squeak_0*", -6, -5), L("rpg80/stones_0*", -5, -3), L("sub", -3, sec=0.35, a=110, b=42))
    R["leaves"] = (3, -21, L("air", 0, sec=0.6, a=500, b=2400, top=0.4), L("kddsteps/leaves*", -3, 0), L("kddsteps/leaves*", -5, 3, at=0.14), L("kddsteps/leaves*", -7, -2, at=0.27))
    R["gale"] = (3, -19, L("air", 0, sec=0.9, a=300, b=2000, top=0.35), L("dragon-flap-0/*.wav", -8, 3, cut=0.6))
    R["shift"] = (2, -19, L("air", 0, sec=0.6, a=250, b=2200, top=0.7), L("shimmer", -6, sec=1.0, base=1000, fall=4), L("sub", -2, sec=0.4, a=100, b=45, ), L("kddsteps/leaves*", -7, at=0.2))
    R["water_burst"] = (4, -18, L("water/splash_0[1,4,5,7]*", 0, -3), L("air", -5, sec=0.4, a=300, b=1800), L("sub", -4, sec=0.3, a=120, b=45))
    R["smoke"] = (2, -21, L("air", 0, sec=0.5, a=250, b=1400, top=0.12), L("rpg80/spell_fire_07*", -8, -5))
    R["blink"] = (3, -21, L("air", 0, sec=0.3, a=600, b=4000, top=0.8), L("shimmer", -6, sec=0.6, base=1900, fall=7, spread=0.2), L("sub", -7, sec=0.2, a=220, b=70, ))
    R["trap_set"] = (2, -22, L("woodmetal/metal_spring_0*", 0, 0), L("rpg80/lock_0*", -4))
    R["trap_snap"] = (2, -18, L("woodmetal/metal_slam*", 0, 2), L("woodmetal/metal_spring_0*", -4, 3), L("sub", -4, sec=0.2, a=160, b=55))
    R["teleport"] = (2, -20, L("@ambience_town/teleport.wav", 0, 0, cut=1.6), L("shimmer", -9, sec=1.0, base=1400))

    # --- Monstros: aviso, ataque, dor e morte de cada família
    rp = "rpgpack/RPG Sound Pack/NPC/"
    m1, m2, mv = "@monsters_roar/monster_sfx_pack/monster-", "@monsters_roar/monster_sfx_pack_2/monster-", "@monsters_roar/Monster-Sounds-Volume-2/"
    c1, c2 = "80-cc0-creature-sfx/", "creature2/"
    fam = {  # família: (aviso, ataque, dor, morte, tom, grave por baixo)
        "slime": (rp + "slime/slime[1-5].wav", rp + "slime/slime[6-9].wav", "water/slime_0*", c2 + "slime_0[5,8]*|" + rp + "slime/slime8.wav", 0, 0),
        "wolf": ("@wolf/wolf_monster_*.mp3", c1 + "barking_0*|" + rp + "misc/wolfman.wav", c1 + "hurt_0[1-3]*", c2 + "die_0[1,2]*", -1, 0),
        "boar": (c1 + "grunt_0[1-3]*", c1 + "grunt_0[4,5]*|" + c2 + "grunt_0[6,8]*", c2 + "grunt_0[7,9]*|" + c1 + "hurt_04*", c1 + "scream_0*", -3, 0),
        "cat": (c2 + "roar_0*", c1 + "roar_0*", c1 + "hurt_0[3,5]*|" + c2 + "monster_1[0,1]*", c2 + "die_0[3,4]*", -1, 1),
        "goblin": ("@goblin/goblins/goblin-[1-5].wav", "25-sounds*/Monsters/goblin[0-3]*", "@goblin/goblins/goblin-[6-9].wav", "@goblin/goblins/goblin-1[0-4].wav", 0, 0),
        "brute": (rp + "ogre/ogre[2-4].wav", rp + "ogre/ogre[1,5].wav|" + c1 + "troll_0[1,3]*", c1 + "troll_0*", rp + "giant/giant2.wav|" + rp + "giant/giant5.wav", -1, 1),
        "raider": (c2 + "human_0[1-3]*", c2 + "human_0[4,5]*|" + c2 + "attack_03*", "malevoice/slightscream-0[4-6]*", c2 + "human_0[6-8]*", -3, 0),
        "spider": ("insect-or-alien-scream-short/*|" + c1 + "bug_0[1,2]*", rp + "beetle/bite-small*", c1 + "bug_0[3,4]*|" + c2 + "bug_0[5-7]*", "insect-or-alien-scream/*|" + c2 + "bug_10*", -2, 0),
        "undead": (c1 + "monster_0[2,3,6]*", "retro-monster-roar/*|" + c1 + "breath*", c1 + "monster_05*|" + c2 + "monster_15*", "bones-2/*.wav|25-sounds*/Monsters/wraith_death*", -3, 0),
        "wraith": (rp + "shade/shade[7-9].wav", rp + "shade/shade[1-3].wav", rp + "shade/shade[4,5].wav|" + rp + "shade/shade15.wav", rp + "shade/shade1[1-3].wav", 0, 0),
        "mech": (c2 + "alien_0[7-9]*", c2 + "alien_1[1,2]*", "woodmetal/metal_spring_0*|woodmetal/metal_sheet_0[3,6]*", "woodmetal/metal_falling_0*", -4, 0),
        "zoifly": (c1 + "alien_0[1-3]*", c1 + "alien_0[4-6]*", c2 + "alien_1*", c1 + "weird_0[1,5]*", 1, 0),
        "scorpion": (c2 + "monster_0[8,9]*", c2 + "monster_1[2,4]*", c1 + "hurt_0[1,2]*", c2 + "monster_1[6,7]*", 2, 0),
        "troll": (rp + "giant/giant[1-3].wav", rp + "giant/giant[4,5].wav", c1 + "troll_0*", "25-sounds*/Monsters/big_monster_death*|" + c1 + "monster_04*", -4, 1),
        "dragon": ("rpg80/creature_roar_0[2,3]*|" + c2 + "monster_20*", c2 + "roar_0*", c2 + "monster_1[3,8]*", "25-sounds*/Monsters/big_monster_death*", -7, 1),
        "toad": (c1 + "burp_0*", c1 + "spit_0*", c1 + "burble_0*", c2 + "misc_1[0,3]*", -3, 0),
        "golem": ("rpg80/stones_0*", "rpg80/item_stone_0*", "rpg80/item_stone_0*", "rpg80/stones_0[2,3]*", -7, 1),
        "walrus": (c2 + "monster_1[7,9]*", c2 + "grunt_0*", "penguin-sounds/ogg/*", c1 + "monster_0[4,7]*", -5, 1),
        "bear": ("bear-growls/ogg/*", "bear-growls/ogg/*|" + c1 + "roar_02*", rp + "gutteral beast/mnstr[2,3].wav", rp + "gutteral beast/mnstr1[1,4].wav", -1, 1),
        "owl": ("vulture-imitation/*.wav", "vulture-imitation/*.wav", c2 + "bug_1[1-3]*", "vulture-imitation/*.wav", 3, 0),
        "ice": (icesh, icesh, icesh, icesh, -8, 1),
    }
    for name, (idle, attack, hurt, death, tone, low) in fam.items():
        cut = 0.45 if name == "owl" else 0
        base = [L("sub", -5, sec=0.4, a=95, b=42)] if low else []
        if name in ["golem", "ice"]:      # sem garganta: pedra que range com um ronco no fundo
            throat = "rpgpack/RPG Sound Pack/NPC/giant/giant[1-4].wav"
            base.append(L(throat, -5, -9 if name == "golem" else -6, lp=900 if name == "golem" else 2500))
        if name == "undead":
            base.append(L("bones-rattle/*", -7, -2, at=0.05))
        if name == "mech":
            base.append(L("buzz", -9, sec=0.3, hz=70, fall=7))
        R["mob_%s_idle" % name] = (3, -20 if low else -22, L(idle, 0, tone), *base)
        R["mob_%s_attack" % name] = (3, -19 if low else -21, L(attack, 0, tone + 0.5, cut=cut), *base)
        R["mob_%s_hurt" % name] = (4, -23, L(hurt, 0, tone + 1), *base[1 if low else 0:])
        R["mob_%s_death" % name] = (2, -18 if low else -20, L(death, 0, tone - 1.5), *base)
    # golpe do monstro caindo
    R["slam_small"] = (5, -21, L(punch2, 0, -3, cut=0.3), L("kddsteps/gravel*", -7, -2, cut=0.35), L("sub", -3, sec=0.2, a=130, b=48))
    R["slam_big"] = (4, -15, L("rpg80/stones_0*", 0, -6), L("bang/cannon_0[3-5]*", -2, -6), L("sub", 4, sec=0.7, a=120, b=30, hard=2.6), L("rumble", -3, sec=1.0))
    R["slam_ice"] = (4, -18, L(icesh, 0, -6), L("rpg80/stones_0*", -5, -4), L("sub", 0, sec=0.4, a=120, b=38))
    R["bite"] = (4, -21, L(rp + "beetle/bite-small*", 0, -3), L(punch, -4, 0, cut=0.2))
    R["wing"] = (3, -20, L("dragon-flap-0/*.wav", 0, -1, cut=0.8), L("air", -5, sec=0.5, a=150, b=900))
    R["poof"] = (3, -23, L("air", 0, sec=0.4, a=250, b=1500, top=0.15), L("water/bubble_0*", -9, 2))

    # --- Passos (seis por chão) e corpo
    R["step_grass"] = (8, -31, L("fantozzi/*/ogg/Fantozzi-Sand*", 0, 1), L("kddsteps/leaves*", -6, 3, j=3, cut=0.2))
    R["step_dirt"] = (8, -30, L("@50-rpg-sound-effects/OGG/footstep0[0-7].ogg", 0, -1), L("fantozzi/*/ogg/Fantozzi-Sand*", -5, -3))
    R["step_sand"] = (6, -31, L("fantozzi/*/ogg/Fantozzi-Sand*", 0, -3), L("air", -10, sec=0.14, a=1500, b=3000))
    R["step_snow"] = (9, -29, L("9-wet-snow-steps/*/*", 0, 0, cut=0.35), L("4-dry-snow-steps/*/*", -4, 0, cut=0.32))
    R["step_stone"] = (6, -30, L("fantozzi/*/ogg/Fantozzi-Stone*", 0, 0), L("@combat_sword/sfx/boots-leather-step-0*", -5))
    R["step_wood"] = (6, -29, L("sfx100v2/*footstep_wood*|kddsteps/wood0*", 0, -1))
    R["step_water"] = (6, -28, L("sfx100v2/*footstep_wet*", 0, 0), L("water/splash_[0,1][9,0,6]*", -6, 2, cut=0.3))
    R["step_heavy"] = (5, -25, L(punch2, 0, -9, lp=1400, cut=0.4), L("rpg80/stones_0*", -9, -7, cut=0.4), L("sub", 2, sec=0.28, a=95, b=36))
    # --- Roupa que se ouve: o que o set é feito (GearSounds). gear_X = cada passo, bem baixo;
    # gearmove_X = golpe, esquiva e pancada, com o corpo inteiro.
    mail = "rpgpack/RPG Sound Pack/inventory/chainmail*|rpgpack/RPG Sound Pack/inventory/armor-light.wav|rpg80/chain_0*"
    small = "rpgpack/RPG Sound Pack/inventory/metal-small*"
    cloth = "@50-rpg-sound-effects/OGG/cloth[1-4].ogg|rpgpack/RPG Sound Pack/inventory/cloth*.wav"
    hide = "@combat_sword/sfx/quiver-leather-squeeze-*|@combat_sword/sfx/sheath-squeeze-*"
    buckle = "@combat_sword/sfx/belt-buckle-0*|@combat_sword/sfx/sheath-*buckle-0*"
    plume = "@combat_sword/sfx/arrow-feathers-0*|@combat_sword/sfx/arrow-return-to-quiver-0*"
    leaf = "kddsteps/leaves*"
    bone = "bones-rattle/*"
    wear = {
        "plate": (0, [(mail, 0, -3, .30, {}), (small, -7, -5, .22, {}), ("woodmetal/metal_hit_0*", -17, -6, .16, {"lp": 3200})]),
        "royal": (-1, [(mail, 0, 0, .26, {}), (small, -6, 0, .22, {}), ("rpg80/item_coins_0*", -17, 3, .20, {})]),
        "scale": (-1, [(mail, 0, -6, .30, {"lp": 5200}), (hide, -3, -2, .28, {}), (bone, -14, -5, .18, {})]),
        "leather": (-2, [(hide, 0, 0, .28, {}), (buckle, -8, 0, .20, {})]),
        "cloth": (-4, [(cloth, 0, 1, .30, {})]),
        "fur": (-2, [(cloth, 0, -5, .32, {"lp": 3000}), (hide, -6, -5, .28, {}), (bone, -12, 2, .20, {})]),
        "feather": (-3, [(plume, 0, 2, .28, {}), (cloth, -6, 3, .26, {}), (leaf, -13, 7, .18, {})]),
        "leaf": (-2, [(leaf, 0, 2, .30, {}), ("rpg80/wood_0[1-3]*", -9, 4, .20, {}), (hide, -10, 0, .24, {})]),
        "shell": (-2, [(cloth, 0, 0, .28, {}), (bone, -5, 7, .20, {"hp": 1400}), ("rpg80/item_gem_0*", -14, 5, .20, {})]),
    }
    glow = {
        "star": (-4, "shimmer", dict(base=2600, n=5, fall=12)),
        "ember": (-4, "crackle", dict(per=40, hz=1800, fall=6)),
        "dew": (-4, "bubbles", dict(per=16, lo=900, hi=2600, fall=6)),
    }
    for name, (db, layers) in wear.items():
        R["gear_" + name] = (6, -34 + db, *[L(f, g, st, cut=cut, **kw) for f, g, st, cut, kw in layers])
        R["gearmove_" + name] = (4, -27 + db, *[L(f, g, st - 1, cut=cut * 1.8, **kw) for f, g, st, cut, kw in layers],
            *[L(f, g - 5, st + 1, at=0.11, cut=cut, **kw) for f, g, st, cut, kw in layers[:2]])
    for name, (db, synth, kw) in glow.items():     # tecido + o encanto do set por cima
        R["gear_" + name] = (6, -34 + db, L(cloth, 0, 0, cut=.30), L(synth, -13, sec=.28, **kw))
        R["gearmove_" + name] = (4, -27 + db, L(cloth, 0, -1, cut=.5), L(cloth, -5, 1, at=.11, cut=.3), L(synth, -10, sec=.5, **kw))
    R["jump"] = (3, -28, L("@combat_sword/sfx/boots-leather-jump-0*", 0), L("rpgpack/RPG Sound Pack/inventory/cloth.wav", -7, 2))
    R["land"] = (4, -26, L("@50-rpg-sound-effects/OGG/footstep0*.ogg", 0, -5), L("rpgpack/RPG Sound Pack/inventory/cloth-heavy.wav", -8), L("sub", -5, sec=0.14, a=110, b=50))
    R["dodge_roll"] = (4, -24, L("@50-rpg-sound-effects/OGG/cloth[1-4].ogg", 0, -1), L("air", -4, sec=0.32, a=300, b=1500, top=0.35), L("kddsteps/gravel*", -10, -2, at=0.12, cut=0.3))
    # Nado de peito: a mão puxa debaixo d'água (sopro grave + bolhas), quase sem respingo.
    soft = "water/splash_0[2,3,8]*"
    R["swim_stroke"] = (6, -29, L("air", 0, sec=0.75, a=170, b=760, top=0.32), L("bubbles", -5, sec=0.7, per=34, lo=260, hi=1100, fall=2.2, at=0.2), L(soft, -9, -1, j=2, lp=5200, att=0.06, at=0.05))
    R["swim_glide"] = (4, -35, L("bubbles", 0, sec=0.6, per=22, lo=420, hi=1700, fall=2.5), L("surf", -7, sec=0.6, lo=500, hi=2600, top=0.2, fall=5))
    R["swim_tread"] = (5, -34, L("air", 0, sec=0.95, a=200, b=620, top=0.45), L("bubbles", -3, sec=0.8, per=16, lo=300, hi=1000, fall=1.5, at=0.25))
    R["swim_dash"] = (3, -22, L("water/splash_0[1,5,7]*", 0, 0), L("surf", -3, sec=0.8, lo=220, hi=3400, top=0.07, fall=4.5), L("bubbles", -9, sec=0.7, per=50))
    R["swim_out"] = (3, -26, L("surf", 0, sec=0.8, lo=300, hi=3000, top=0.16, fall=4), L("water/splash_0[2,4]*", -5, 1, lp=7000), L("bubbles", -8, sec=1.0, per=16, lo=700, hi=2400, fall=1.8, at=0.3))
    # Bichos do mar
    R["sea_splash"] = (4, -20, L("water/splash_0[1,4,5,7]*", 0, -2), L("surf", -2, sec=1.1, lo=200, hi=3800, top=0.05, fall=3.8), L("bubbles", -12, sec=0.9, per=40))
    R["sea_plip"] = (4, -29, L("water/splash_0[6,9]*|water/splash_10*", 0, 1), L("bubbles", -6, sec=0.3, per=30))
    R["sea_crash"] = (3, -15, L("surf", 0, sec=2.6, lo=120, hi=3600, top=0.10, fall=1.5), L("water/splash_0[1,5,7]*", -3, -7), L("sub", -2, sec=0.8, a=90, b=34), L("rumble", -5, sec=1.4, fall=2.4))
    R["gull_call"] = (6, -26, L("gullcry", 0, times=1, sec=0.42, j=1.5))
    R["gull_laugh"] = (4, -25, L("gullcry", 0, times=5, sec=0.27, gap=0.27, base=940))
    R["gull_alarm"] = (3, -25, L("gullcry", 0, times=3, sec=0.17, gap=0.19, base=1060))
    R["dolphin_call"] = (5, -27, L("whistle", 0, j=0, sec=0.7, turns=1.5), L("clicks", -9, sec=0.45, at=0.5))
    R["dolphin_chat"] = (4, -27, L("clicks", 0, sec=0.6), L("whistle", -2, j=0, sec=0.3, lo=3000, hi=6500, turns=1.0, at=0.42), L("whistle", -4, j=0, sec=0.24, lo=3800, hi=7600, turns=0.5, at=0.76))
    R["whale_blow"] = (2, -21, L("surf", 0, sec=1.7, lo=260, hi=2600, top=0.09, fall=2.6), L("air", -4, sec=1.3, a=220, b=900, top=0.12))
    R["whale_song"] = (3, -27, L("moan", 0, j=0, sec=3.0), L("moan", -7, j=0, sec=2.2, notes=(420, 610, 380), at=1.6))
    R["splash_in"] = (3, -20, L("water/splash_0[1,5,7]*", 0, -3), L("sub", -7, sec=0.25, a=120, b=50))

    # --- Coleta e mundo
    R["chop"] = (6, -21, L("@50-rpg-sound-effects/OGG/chop.ogg", 0, 0, j=2), L("woodmetal/wood_hit_0*", -3, -3), L("woodmetal/wood_cracking_0*", -9, at=0.03), L("sub", -7, sec=0.12, a=140, b=60))
    R["tree_fall"] = (3, -18, L("woodmetal/wood_breaking_0*", 0, -4), L("woodmetal/wood_squeak_0*", -4, -6), L("kddsteps/leaves*", -4, -2, at=0.3), L("woodmetal/wood_slam_0*", -1, -6, at=0.45), L("woodmetal/wood_falling_0*", -4, -4, at=0.45), L("sub", -2, at=0.45, sec=0.4, a=100, b=38))
    R["mine"] = (6, -21, L("woodmetal/hammer_0*", 0, 2), L("rpg80/item_stone_0*", -2, -1), L(clash, -10, 5, hp=2000, cut=0.25))
    R["rock_break"] = (3, -18, L("rpg80/stones_0*", 0, -4), L("sfx100v2/*stones_0*", -2, -2, at=0.05), L("sub", -2, sec=0.35, a=120, b=40))
    R["mine_crystal"] = (4, -21, L("woodmetal/hammer_0*", -4, 4), L("sfx100v2/*glass_0*", 0, -2), L("shimmer", -7, sec=0.7, base=1900, fall=7, spread=0.05))
    R["pick_plant"] = (4, -25, L("kddsteps/leaves*", 0, 2), L("water/bubble_0*", -9, 4, at=0.08, cut=0.2), L("rpgpack/RPG Sound Pack/inventory/cloth.wav", -9, 3))
    R["loot_coin"] = (5, -24, L("rpg80/item_coins_0[1-3]*|rpgpack/RPG Sound Pack/inventory/coin*", 0, 1))
    R["loot_wood"] = (4, -25, L("rpg80/item_wood_0*", 0, 1))
    R["loot_stone"] = (4, -25, L("rpg80/item_stone_0*", 0, 2, cut=0.35))
    R["loot_metal"] = (3, -25, L("rpgpack/RPG Sound Pack/inventory/metal-small*", 0, 0))
    R["loot_gem"] = (4, -24, L("rpg80/item_gem_0*", 0, 0), L("shimmer", -8, sec=0.5, base=2200, n=5, fall=9))
    R["loot_soft"] = (4, -25, L("@50-rpg-sound-effects/OGG/handleSmallLeather*.ogg|@50-rpg-sound-effects/OGG/cloth[3,4].ogg", 0, 0))
    R["loot_food"] = (3, -25, L("water/bubble_0*", 0, 4, cut=0.25), L("rpgpack/RPG Sound Pack/inventory/cloth.wav", -5, 3))
    R["chest_open"] = (2, -20, L("open-chest-sfx/*", 0, 0, cut=1.6), L("rpg80/lock_0*", -4, -2), L("tone", -9, notes=[67, 71, 74, 79], step=0.08, sec=0.8, fall=5))
    R["stone_gate"] = (2, -17, L("rpg80/stones_0[2,3]*", 0, -8), L("rumble", 0, sec=1.6, fall=1.8), L("sub", 0, sec=0.6, a=90, b=32))
    R["plate_ok"] = (3, -21, L("rpg80/item_stone_0*", -2, -4), L("tone", 0, notes=[69, 76], step=0.06, sec=0.8, fall=5))
    R["plate_bad"] = (2, -21, L("rpg80/item_stone_0*", 0, -6), L("tone", -1, notes=[50, 49], step=0.09, sec=0.6, fall=6))
    R["drink"] = (3, -23, L("liquid-bottle*/*/bottle-open-0[2,4,5]*", -3, 0), L("liquid-bottle*/*/swallow-0[1,3,4]*", 0, 0, at=0.22), L("liquid-bottle*/*/swallow-0[3,4]*", -2, 1, at=0.5))
    R["bandage"] = (2, -23, L("@50-rpg-sound-effects/OGG/clothBelt*.ogg", 0), L("@50-rpg-sound-effects/OGG/cloth[1-4].ogg", -2, 2, at=0.22))
    R["fire_light"] = (2, -21, L(fire, 0, 0), L("crackle", -4, sec=1.2, fall=1.5))
    R["fish_cast"] = (2, -23, L(bam, 0, 2), L("water/bubble_0*", -2, 0, at=0.85), L("air", -8, sec=0.5, a=1200, b=3500))
    R["fish_bite"] = (2, -20, L("water/splash_0[2,3]*", 0, 0), L("water/bubble_0*", -2, 0, at=0.1))
    R["fish_reel"] = (3, -25, L("fisheefects/reel.wav", 0, 0, cut=0.55))
    R["fish_land"] = (2, -19, L("water/splash_0[4,5]*", 0, 0), L("tone", -6, notes=[67, 72, 76], step=0.07, sec=0.6, fall=6))
    R["line_snap"] = (2, -21, L("twang", 0, sec=0.3, hz=420), L("click", -2))
    R["smith"] = (4, -20, L("woodmetal/hammer_0*", 0, -2), L("woodmetal/metal_hit_0*", -2, 1), L("woodmetal/hammer_0*", -3, 0, at=0.26), L("shimmer", -12, sec=0.6, base=1600, n=5, at=0.26))
    R["enchant"] = (2, -20, L("@magic_spells/magical_[3-6].ogg", 0), L("shimmer", -4, sec=1.2, base=1500, fall=3, spread=0.4), L("tone", -8, notes=[62, 69, 74, 81], step=0.08, sec=0.9))
    R["mount"] = (2, -21, L("air", 0, sec=0.35, a=300, b=1700, top=0.3), L("@50-rpg-sound-effects/OGG/handleSmallLeather*.ogg", -2), L("80-cc0-creature-sfx/cute_0*", -8, -3, at=0.12))

    # --- Interface: madeira, couro e sino, nada de bipe
    ks = "@interface-sounds/*/addons/kenney_interface_sounds/"
    R["ui_hover"] = (3, -37, L(ks + "tick_00*.wav", 0, -3, lp=4000))
    R["ui_click"] = (3, -28, L("rpg80/wood_0[1-3]*", 0, 3), L(ks + "click_00[1-3].wav", -7, -2))
    R["ui_back"] = (2, -29, L("rpg80/wood_0[1-3]*", 0, -2), L("rpgpack/RPG Sound Pack/inventory/cloth.wav", -7))
    R["ui_error"] = (2, -27, L("tone", 0, notes=[52, 51], step=0.07, sec=0.25, fall=14), L("rpg80/wood_0[1-3]*", -3, -5))
    R["ui_equip"] = (3, -25, L("rpgpack/RPG Sound Pack/inventory/chainmail*|rpgpack/RPG Sound Pack/inventory/armor-light.wav", 0), L("@combat_sword/sfx/belt-buckle-0*", -4))
    R["ui_book"] = (3, -26, L("@50-rpg-sound-effects/OGG/bookOpen.ogg|@50-rpg-sound-effects/OGG/bookFlip[1,2].ogg", 0))
    R["ui_buy"] = (2, -24, L("rpg80/item_coins_0[2,3]*", 0), L("rpg80/item_coins_01*", -4, 2, at=0.12))
    R["ui_quest"] = (1, -22, L("@50-rpg-sound-effects/OGG/bookFlip3.ogg", -3), L("tone", 0, notes=[62, 67, 69, 74], step=0.1, sec=1.0, fall=4))
    R["ui_objective"] = (1, -24, L("tone", 0, notes=[69, 74], step=0.09, sec=0.8, fall=5))
    R["ui_victory"] = (1, -19, L("tone", 0, notes=[55, 62, 67, 71, 74, 79], step=0.11, sec=1.6, fall=2.6), L("sub", -4, sec=0.6, a=110, b=42), L("shimmer", -11, sec=1.6, base=1500, fall=2.5, spread=0.7))
    R["ui_warning"] = (1, -23, L("tone", 0, notes=[57, 60], step=0.14, sec=0.8, fall=4.5), L("sub", -6, sec=0.4, a=90, b=45))
    R["ui_boss"] = (1, -17, L("sub", 2, sec=1.4, a=80, b=30, hard=2.4), L("tone", 0, notes=[38, 45, 44], step=0.02, sec=2.0, fall=1.8), L("rumble", -4, sec=1.8, fall=1.6))
    R["level_up"] = (1, -20, L("tone", 0, notes=[60, 64, 67, 72, 76, 79], step=0.075, sec=1.4, fall=3), L("shimmer", -8, sec=1.6, base=1700, fall=2.6, spread=0.6), L("sub", -5, sec=0.5, a=120, b=45))
    return R
