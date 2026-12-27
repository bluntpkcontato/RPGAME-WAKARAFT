extends Node3D
const PerfCounters = preload("res://scripts/core/perf_counters.gd")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
## Herói 3D montado pelo jogador no criador de personagem.
##
## Carrega SK_Hero_Modular.glb (base humanoide + todas as peças trocáveis), liga uma peça
## por categoria, aplica blend shapes, cores e cel shading com contorno, e toca as
## animações da base conforme o movimento. Mesma interface dos outros visuais do avatar
## (ratio, ground_speed, airborne, fallen, action, hit_stop, flash...).

const Appearance = preload("res://scripts/player/hero_appearance.gd")
const MODEL_PATH := "res://assets/characters/hero/SK_Hero_Modular.glb"
const MIXAMO_PATH := "res://assets/characters/hero/animations/mixamo_water_gestures.glb"
const FISHING_PATH := "res://assets/characters/hero/animations/fishing_clips.glb"   # KayKit, CC0
const GUN_PATH := "res://assets/characters/hero/animations/gun_clips.glb"           # tools/blender/gun_clips.py
const DUAL_PATH := "res://assets/characters/hero/animations/dual_clips.glb"         # tools/blender/dual_clips.py
const DANCE_PATH := "res://assets/characters/hero/animations/dance_clips.glb"       # tools/blender/dance_clips.py
static var _mixamo_clips: Dictionary = {}
## Peças geradas uma a uma (tools/blender/hunyuan/export_vest.py): mesmo esqueleto do herói.
## Pano da base: segue o osso como a pele, sem ArmorRigid (as peças do alfaiate, idem: ver _tailored).
const ClothMotion = preload("res://scripts/player/cloth_motion.gd")   # saia e capa balançam
const CLOTH := ["gibao"]
const OUTFITS := ["res://assets/characters/hero/outfits/top__gibao.glb",
		# roupa inicial (tools/alfaiate/iniciais.py)
		"res://assets/characters/hero/outfits/top__suspensorio.glb",
		"res://assets/characters/hero/outfits/top__colete_couro.glb",
		"res://assets/characters/hero/outfits/top__tunica_capuz.glb",
		"res://assets/characters/hero/outfits/top__casaco_longo.glb",
		"res://assets/characters/hero/outfits/top__gibao_acolchoado.glb",
		"res://assets/characters/hero/outfits/bottom__viagem.glb",
		"res://assets/characters/hero/outfits/bottom__cintas.glb",
		"res://assets/characters/hero/outfits/bottom__curta.glb",
		"res://assets/characters/hero/outfits/gloves__tiras.glb",
		"res://assets/characters/hero/outfits/feet__cadarco.glb",
		"res://assets/characters/hero/outfits/feet__fivela.glb",
		"res://assets/characters/hero/outfits/feet__sapato.glb",
		"res://assets/characters/hero/outfits/helm__dragao.glb",
		"res://assets/characters/hero/outfits/top__dragao.glb",
		"res://assets/characters/hero/outfits/bottom__dragao.glb",
		"res://assets/characters/hero/outfits/gloves__dragao.glb",
		"res://assets/characters/hero/outfits/feet__dragao.glb",
		"res://assets/characters/hero/outfits/helm__cavaleiro.glb",
		"res://assets/characters/hero/outfits/gloves__cavaleiro.glb",
		"res://assets/characters/hero/outfits/bottom__cavaleiro.glb",
		"res://assets/characters/hero/outfits/feet__cavaleiro.glb",
		"res://assets/characters/hero/outfits/top__cavaleiro.glb",
		"res://assets/characters/hero/outfits/top__couro.glb",
		"res://assets/characters/hero/outfits/bottom__couro.glb",
		"res://assets/characters/hero/outfits/feet__couro.glb",
		"res://assets/characters/hero/outfits/feet__sombrio.glb",
		"res://assets/characters/hero/outfits/feet__carmesim.glb",
		"res://assets/characters/hero/outfits/feet__safira.glb",
		"res://assets/characters/hero/outfits/feet__musgo.glb",
		"res://assets/characters/hero/outfits/feet__violeta.glb",
		"res://assets/characters/hero/outfits/feet__pelagem.glb",
		"res://assets/characters/hero/outfits/feet__real.glb",
		"res://assets/characters/hero/outfits/feet__noturno.glb",
		"res://assets/characters/hero/outfits/feet__andarilho.glb",
		"res://assets/characters/hero/outfits/gloves__sombrio.glb",
		"res://assets/characters/hero/outfits/bottom__sombrio.glb",
		"res://assets/characters/hero/outfits/gloves__carmesim.glb",
		"res://assets/characters/hero/outfits/bottom__carmesim.glb",
		"res://assets/characters/hero/outfits/gloves__safira.glb",
		"res://assets/characters/hero/outfits/bottom__safira.glb",
		"res://assets/characters/hero/outfits/gloves__musgo.glb",
		"res://assets/characters/hero/outfits/bottom__musgo.glb",
		"res://assets/characters/hero/outfits/gloves__violeta.glb",
		"res://assets/characters/hero/outfits/bottom__violeta.glb",
		"res://assets/characters/hero/outfits/gloves__pelagem.glb",
		"res://assets/characters/hero/outfits/bottom__pelagem.glb",
		"res://assets/characters/hero/outfits/gloves__real.glb",
		"res://assets/characters/hero/outfits/bottom__real.glb",
		"res://assets/characters/hero/outfits/gloves__noturno.glb",
		"res://assets/characters/hero/outfits/bottom__noturno.glb",
		"res://assets/characters/hero/outfits/gloves__andarilho.glb",
		"res://assets/characters/hero/outfits/bottom__andarilho.glb",
		"res://assets/characters/hero/outfits/gloves__couro.glb",
		"res://assets/characters/hero/outfits/top__sombrio.glb",
		"res://assets/characters/hero/outfits/top__carmesim.glb",
		"res://assets/characters/hero/outfits/top__safira.glb",
		"res://assets/characters/hero/outfits/top__musgo.glb",
		"res://assets/characters/hero/outfits/top__violeta.glb",
		"res://assets/characters/hero/outfits/top__pelagem.glb",
		"res://assets/characters/hero/outfits/top__real.glb",
		"res://assets/characters/hero/outfits/top__noturno.glb",
		"res://assets/characters/hero/outfits/top__andarilho.glb",
		"res://assets/characters/hero/outfits/helm__dragao_espiritual.glb",
		"res://assets/characters/hero/outfits/top__dragao_espiritual.glb",
		"res://assets/characters/hero/outfits/bottom__dragao_espiritual.glb",
		"res://assets/characters/hero/outfits/gloves__dragao_espiritual.glb",
		"res://assets/characters/hero/outfits/feet__dragao_espiritual.glb",
		"res://assets/characters/hero/outfits/helm__ferro.glb",
		"res://assets/characters/hero/outfits/top__ferro.glb",
		"res://assets/characters/hero/outfits/bottom__ferro.glb",
		"res://assets/characters/hero/outfits/gloves__ferro.glb",
		"res://assets/characters/hero/outfits/feet__ferro.glb",
		"res://assets/characters/hero/outfits/helm__mago.glb",
		"res://assets/characters/hero/outfits/top__mago.glb",
		"res://assets/characters/hero/outfits/gloves__mago.glb",
		"res://assets/characters/hero/outfits/bottom__mago.glb",
		"res://assets/characters/hero/outfits/feet__mago.glb",
		"res://assets/characters/hero/outfits/helm__feiticeiro.glb",
		"res://assets/characters/hero/outfits/top__feiticeiro.glb",
		"res://assets/characters/hero/outfits/bottom__feiticeiro.glb",
		"res://assets/characters/hero/outfits/feet__feiticeiro.glb",
		"res://assets/characters/hero/outfits/helm__patrulheiro.glb",
		"res://assets/characters/hero/outfits/top__patrulheiro.glb",
		"res://assets/characters/hero/outfits/bottom__patrulheiro.glb",
		"res://assets/characters/hero/outfits/feet__patrulheiro.glb",
		"res://assets/characters/hero/outfits/helm__arcano.glb",
		"res://assets/characters/hero/outfits/top__arcano.glb",
		"res://assets/characters/hero/outfits/bottom__arcano.glb",
		"res://assets/characters/hero/outfits/feet__arcano.glb",
		"res://assets/characters/hero/outfits/helm__cacador.glb",
		"res://assets/characters/hero/outfits/top__cacador.glb",
		"res://assets/characters/hero/outfits/bottom__cacador.glb",
		"res://assets/characters/hero/outfits/feet__cacador.glb",
		"res://assets/characters/hero/outfits/helm__elmo_carmesim.glb",
		"res://assets/characters/hero/outfits/helm__elmo_real.glb",
		"res://assets/characters/hero/outfits/helm__elmo_sombrio.glb",
		"res://assets/characters/hero/outfits/helm__elmo_musgo.glb",
		"res://assets/characters/hero/outfits/helm__elmo_violeta.glb",
		"res://assets/characters/hero/outfits/helm__elmo_pelagem.glb",
		"res://assets/characters/hero/outfits/helm__elmo_safira.glb",
		"res://assets/characters/hero/outfits/helm__elmo_noturno.glb",
		"res://assets/characters/hero/outfits/helm__elmo_andarilho.glb",
		"res://assets/characters/hero/outfits/helm__alvorada.glb",
		"res://assets/characters/hero/outfits/top__alvorada.glb",
		"res://assets/characters/hero/outfits/bottom__alvorada.glb",
		"res://assets/characters/hero/outfits/gloves__alvorada.glb",
		"res://assets/characters/hero/outfits/feet__alvorada.glb",
		"res://assets/characters/hero/outfits/helm__astral.glb",
		"res://assets/characters/hero/outfits/top__astral.glb",
		"res://assets/characters/hero/outfits/bottom__astral.glb",
		"res://assets/characters/hero/outfits/gloves__astral.glb",
		"res://assets/characters/hero/outfits/feet__astral.glb",
		"res://assets/characters/hero/outfits/helm__falcao.glb",
		"res://assets/characters/hero/outfits/top__falcao.glb",
		"res://assets/characters/hero/outfits/bottom__falcao.glb",
		"res://assets/characters/hero/outfits/gloves__falcao.glb",
		"res://assets/characters/hero/outfits/feet__falcao.glb",
		"res://assets/characters/hero/outfits/helm__raizes.glb",
		"res://assets/characters/hero/outfits/top__raizes.glb",
		"res://assets/characters/hero/outfits/bottom__raizes.glb",
		"res://assets/characters/hero/outfits/gloves__raizes.glb",
		"res://assets/characters/hero/outfits/feet__raizes.glb",
		"res://assets/characters/hero/outfits/helm__urso.glb",
		"res://assets/characters/hero/outfits/top__urso.glb",
		"res://assets/characters/hero/outfits/bottom__urso.glb",
		"res://assets/characters/hero/outfits/gloves__urso.glb",
		"res://assets/characters/hero/outfits/feet__urso.glb",
		"res://assets/characters/hero/outfits/helm__tigre.glb",
		"res://assets/characters/hero/outfits/top__tigre.glb",
		"res://assets/characters/hero/outfits/bottom__tigre.glb",
		"res://assets/characters/hero/outfits/gloves__tigre.glb",
		"res://assets/characters/hero/outfits/feet__tigre.glb",
		"res://assets/characters/hero/outfits/helm__aguia.glb",
		"res://assets/characters/hero/outfits/top__aguia.glb",
		"res://assets/characters/hero/outfits/bottom__aguia.glb",
		"res://assets/characters/hero/outfits/gloves__aguia.glb",
		"res://assets/characters/hero/outfits/feet__aguia.glb",
		"res://assets/characters/hero/outfits/helm__golfinho.glb",
		"res://assets/characters/hero/outfits/top__golfinho.glb",
		"res://assets/characters/hero/outfits/bottom__golfinho.glb",
		"res://assets/characters/hero/outfits/gloves__golfinho.glb",
		"res://assets/characters/hero/outfits/feet__golfinho.glb",
		"res://assets/characters/hero/outfits/helm__fenix.glb",
		"res://assets/characters/hero/outfits/top__fenix.glb",
		"res://assets/characters/hero/outfits/bottom__fenix.glb",
		"res://assets/characters/hero/outfits/gloves__fenix.glb",
		"res://assets/characters/hero/outfits/feet__fenix.glb",
		"res://assets/characters/hero/outfits/helm__serpe.glb",
		"res://assets/characters/hero/outfits/top__serpe.glb",
		"res://assets/characters/hero/outfits/bottom__serpe.glb",
		"res://assets/characters/hero/outfits/gloves__serpe.glb",
		"res://assets/characters/hero/outfits/feet__serpe.glb",
		"res://assets/characters/hero/outfits/helm__lunar.glb",
		"res://assets/characters/hero/outfits/top__lunar.glb",
		"res://assets/characters/hero/outfits/bottom__lunar.glb",
		"res://assets/characters/hero/outfits/gloves__lunar.glb",
		"res://assets/characters/hero/outfits/feet__lunar.glb",
		"res://assets/characters/hero/outfits/helm__jade_lendario.glb",
		"res://assets/characters/hero/outfits/top__jade_lendario.glb",
		"res://assets/characters/hero/outfits/bottom__jade_lendario.glb",
		"res://assets/characters/hero/outfits/gloves__jade_lendario.glb",
		"res://assets/characters/hero/outfits/feet__jade_lendario.glb",
		"res://assets/characters/hero/outfits/helm__onix_lendario.glb",
		"res://assets/characters/hero/outfits/top__onix_lendario.glb",
		"res://assets/characters/hero/outfits/bottom__onix_lendario.glb",
		"res://assets/characters/hero/outfits/gloves__onix_lendario.glb",
		"res://assets/characters/hero/outfits/feet__onix_lendario.glb",
		"res://assets/characters/hero/outfits/helm__mare_lendaria.glb",
		"res://assets/characters/hero/outfits/top__mare_lendaria.glb",
		"res://assets/characters/hero/outfits/bottom__mare_lendaria.glb",
		"res://assets/characters/hero/outfits/gloves__mare_lendaria.glb",
		"res://assets/characters/hero/outfits/feet__mare_lendaria.glb",
		"res://assets/characters/hero/outfits/helm__oni_rubro.glb",
		"res://assets/characters/hero/outfits/top__oni_rubro.glb",
		"res://assets/characters/hero/outfits/bottom__oni_rubro.glb",
		"res://assets/characters/hero/outfits/gloves__oni_rubro.glb",
		"res://assets/characters/hero/outfits/feet__oni_rubro.glb",
		"res://assets/characters/hero/outfits/helm__lobo_boreal.glb",
		"res://assets/characters/hero/outfits/top__lobo_boreal.glb",
		"res://assets/characters/hero/outfits/bottom__lobo_boreal.glb",
		"res://assets/characters/hero/outfits/gloves__lobo_boreal.glb",
		"res://assets/characters/hero/outfits/feet__lobo_boreal.glb",
		"res://assets/characters/hero/outfits/helm__medico_cobre.glb",
		"res://assets/characters/hero/outfits/top__medico_cobre.glb",
		"res://assets/characters/hero/outfits/bottom__medico_cobre.glb",
		"res://assets/characters/hero/outfits/gloves__medico_cobre.glb",
		"res://assets/characters/hero/outfits/feet__medico_cobre.glb",
		"res://assets/characters/hero/outfits/helm__oraculo_violeta.glb",
		"res://assets/characters/hero/outfits/top__oraculo_violeta.glb",
		"res://assets/characters/hero/outfits/bottom__oraculo_violeta.glb",
		"res://assets/characters/hero/outfits/gloves__oraculo_violeta.glb",
		"res://assets/characters/hero/outfits/feet__oraculo_violeta.glb",
		"res://assets/characters/hero/outfits/helm__colosso_magma.glb",
		"res://assets/characters/hero/outfits/top__colosso_magma.glb",
		"res://assets/characters/hero/outfits/bottom__colosso_magma.glb",
		"res://assets/characters/hero/outfits/gloves__colosso_magma.glb",
		"res://assets/characters/hero/outfits/feet__colosso_magma.glb",
		"res://assets/characters/hero/outfits/helm__jarl_gelo.glb",
		"res://assets/characters/hero/outfits/top__jarl_gelo.glb",
		"res://assets/characters/hero/outfits/bottom__jarl_gelo.glb",
		"res://assets/characters/hero/outfits/gloves__jarl_gelo.glb",
		"res://assets/characters/hero/outfits/feet__jarl_gelo.glb",
		"res://assets/characters/hero/outfits/helm__escafandro.glb",
		"res://assets/characters/hero/outfits/top__escafandro.glb",
		"res://assets/characters/hero/outfits/bottom__escafandro.glb",
		"res://assets/characters/hero/outfits/gloves__escafandro.glb",
		"res://assets/characters/hero/outfits/feet__escafandro.glb"]
## Texturas pintadas a partir das folhas do usuário (tools/pintar_armaduras). Dragão vermelho e
## verde-água são o mesmo modelo, assim como ferro e ferro azulado: só a textura muda.
const ARMOR_TEX := {
	"dragao": "res://assets/characters/hero/outfits/tex/placas_vermelho_aco.jpg",
	"ferro": "res://assets/characters/hero/outfits/tex/placas_vermelho_aco.jpg",
	"dragao_espiritual": "res://assets/characters/hero/outfits/tex/placas_agua_azulado.jpg",
	"cavaleiro": "res://assets/characters/hero/outfits/tex/placas_agua_azulado.jpg",
	"sombrio": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"carmesim": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"safira": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"musgo": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"violeta": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"pelagem": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"real": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"noturno": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"andarilho": "res://assets/characters/hero/outfits/tex/nove_sets.jpg",
	"elmo_carmesim": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_real": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_sombrio": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_musgo": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_violeta": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_pelagem": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_safira": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_noturno": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
	"elmo_andarilho": "res://assets/characters/hero/outfits/tex/nove_elmos.jpg",
}
## Cor de referência das peças de armadura pintadas por vértice (Mat_Armor): tom da sombra.
const ARMOR_COLOR := Color("#a8423a")
## Roupa de baixo da armadura (a malha escura da folha) no lugar da pele.
const SUIT_COLOR := Color("#3a2e2a")
const METAL_DETAIL := preload("res://assets/third_party/poly-haven/blue_metal_plate_diff_1k.jpg")
const METAL_NORMAL := preload("res://assets/third_party/poly-haven/blue_metal_plate_nor_gl_1k.jpg")
const CLOTH_NORMAL := preload("res://assets/third_party/poly-haven/fabric_pattern_07_nor_gl_1k.jpg")
const VEST_COLOR := Color("#5e3822")   # cor de referência para o tom de sombra
const TOON := preload("res://shaders/toon_character.gdshader")
const OUTLINE := preload("res://shaders/toon_outline.gdshader")
const GEAR_INK := preload("res://shaders/gear_ink.gdshader")   # traço preto por dentro da roupa
const XRAY := preload("res://shaders/hero_xray.gdshader")
const FACE := preload("res://shaders/anime_face.gdshader")
const AnimeFace := preload("res://scripts/player/anime_face.gd")
const ArmorRigid := preload("res://scripts/player/armor_rigid.gd")
const HairLift := preload("res://scripts/player/hair_lift.gd")
const FittedHair := preload("res://scripts/player/fitted_hair.gd")
const FittedWardrobe := preload("res://scripts/player/fitted_wardrobe.gd")
var _fitted_wardrobe := false
var _fitted_hair := false
const HeadLift := preload("res://scripts/player/head_lift.gd")
const Sculpt := preload("res://scripts/player/body_sculpt.gd")   # corpo feminino, narizes, orelhas
const LegPlant := preload("res://scripts/player/leg_plant.gd")
const BladeApart := preload("res://scripts/player/blade_apart.gd")   # duas espadas não se atravessam
const HeroStance := preload("res://scripts/player/hero_stance.gd")   # ombros, braços da corrida, peito
const HeroFlow := preload("res://scripts/player/hero_flow.gd")   # peso: arranque, freada, curva, passo de lado
const HeroGhost := preload("res://scripts/player/hero_ghost.gd")   # vultos de luz
const AnimeInk := preload("res://scripts/combat/anime_ink.gd")
const GameData := preload("res://scripts/game/game_data.gd")
const OrganicFx := preload("res://scripts/combat/organic_fx.gd")
const PixelFx := preload("res://scripts/combat/pixel_fx.gd")
## Volumes do corpo que a silhueta ignora: [osso de um lado, do outro, raio em metros].
const BODY_PARTS := [["hips", "neck", 0.32], ["head", "head", 0.29],
		["upperarm.l", "lowerarm.l", 0.2], ["lowerarm.l", "hand.l", 0.19],
		["upperarm.r", "lowerarm.r", 0.2], ["lowerarm.r", "hand.r", 0.19],
		["upperleg.l", "lowerleg.l", 0.21], ["lowerleg.l", "foot.l", 0.2],
		["upperleg.r", "lowerleg.r", 0.21], ["lowerleg.r", "foot.r", 0.2],
		["foot.l", "toes.l", 0.2], ["foot.r", "toes.r", 0.2]]

const OUTLINE_COLOR := Color("#0e0b0a")
const LEATHER := Color("#5a3c2c")
## Ação do jogo -> animação da base
const ACTION_CLIPS := {
	"attack": "Attack", "shoot": "Attack", "cast": "Attack", "special": "Attack",
	"chop": "Attack", "mine": "Attack", "build": "Attack", "revive": "Crouch",
	"cheer": "Jump", "hit": "Hit", "jump": "Jump",
}
## Equipamento de classe: o Guardião usa espada e escudo (modelos em assets/weapons).
const SWORD_PATH := "res://assets/weapons/guardian_sword.glb"
const SHIELD_PATH := "res://assets/weapons/guardian_shield.glb"
const SWORD_SCALE := 1.25     # o modelo tem 1 m: espada de 1,25 m
const SWORD_GRIP_Y := 0.34     # ponto do cabo (no modelo) que fica no meio do punho; a lâmina aponta para -Y
## Meio do punho fechado, no espaço do osso hand.r (+Y = dedos, -X = lado do polegar).
const SWORD_GRIP_AT := Vector3(0.005, 0.072, -0.012)
const SIDEARM_SCALE := 1.15    # um pouco maior que o real, para ler na câmera do jogo
const SWORD_TILT := 14.0       # graus que a lâmina cai na direção dos nós dos dedos
## Punho fechado com o polegar para cima (tools/blender/hero_grip_hand.py), no lugar da
## mão da escultura: nela o indicador ficou preso aos ossos do polegar e não fecha.
const GRIP_HAND_PATH := "res://assets/characters/hero/grip_hand_r.glb"
const WRIST_CUT := -0.006   # onde a mão esculpida é cortada, rente ao osso hand (m)
static var _handless := {}
const SHIELD_SCALE := 0.82   # o modelo tem 1 m: escudo de 82 x 56 cm
const SHIELD_OUT := 0.11     # do eixo do antebraço até o meio do escudo: encostado no braço
const SHIELD_TURN := 25.0    # graus que a face vira para a frente do herói
## Cajado do Arcanista (tools/blender/arcanist_staff.py): origem no punho, +Y = cristal.
const STAFF_PATH := "res://assets/weapons/arcanist_staff.glb"
## Garras do Druida (tools/blender/druid_claws.py): origem no punho, +X = dedos, +Y = polegar, +Z = costas da mão.
const CLAWS_PATH := "res://assets/weapons/root_claws.glb"
const CLAWS_TIP := Vector3(0.335, 0.0, 0.0)
const CASTERS: Array[String] = ["arcanist", "druid", "necromancer"]
const STAFF_BOTTOM := 0.935    # do punho à ponta de baixo, que não pode entrar no chão
const STAFF_CRYSTAL := 0.76    # do punho ao cristal, de onde saem os poderes
const GEAR_CLASSES: Array[String] = ["guardian", "arcanist", "ranger", "druid", "necromancer"]
## Arco do Patrulheiro (tools/blender/ranger_bow.py): origem no punho, +X = lado da corda.
const BOW_PATH := "res://assets/weapons/ranger_bow.glb"
const BowGrip := preload("res://scripts/player/bow_grip.gd")
## Como o arco fica em cada animação: [alto aberto para o lado, alto caído para a frente]
const BOW_POSES := {
	"Idle": [0.12, 0.35], "Walk": [0.12, 0.45], "BowIdle": [0.12, 0.5], "BowWalk": [0.12, 0.55], "BowRun": [0.15, 0.8],
	"BowShot": [0.14, 0.0], "BowDraw": [0.14, 0.0],
}
## Como o cajado é segurado em cada animação: [braço dobrado, cajado endireitado, cristal para a frente]
const STAFF_POSES := {
	"Idle": [1.0, 1.0, 0.08], "Walk": [0.7, 1.0, 0.15], "Run": [0.15, 1.0, 0.4],
	"Cast1": [0.0, 0.85, 0.9], "Cast2": [0.0, 0.85, 0.9], "Cast3": [0.0, 0.7, 0.55],
	"CastArea": [0.0, 1.0, 0.3], "CastTech": [0.0, 1.0, 0.0],
	"Comet": [0.0, 0.8, 0.6], "Beam": [0.0, 0.9, 1.7], "Barrier": [0.0, 1.0, 0.05],
	"Wave": [0.0, 0.7, 0.2], "Spikes": [0.0, 1.0, 0.1],
}
const CAST_TIMES := [0.34, 0.34, 0.5]
## Quanto do começo de cada clipe é cortado (s): a preparação lenta do Mixamo some e o
## golpe encosta mais cedo. Casa com o "contact" dos golpes em game_data.gd.
const CLIP_SKIP := {"Attack1": 0.06, "Attack2": 0.06, "Attack3": 0.10, "Cast1": 0.06, "Cast2": 0.06,
		"Cast3": 0.12, "BowShot": 0.04, "Beam": 0.05, "Spikes": 0.05, "JumpAttack": 2.85}
## Clipe longo do qual só um trecho serve: onde o trecho acaba (o começo está em CLIP_SKIP).
## No JumpAttack a lâmina desce aos 3,1 s, junto com o contato do golpe.
const CLIP_END := {"JumpAttack": 4.15}
## Golpes do combo corpo a corpo (Attack1..3) e quanto cada um dura na tela.
const COMBO_TIMES := [0.32, 0.32, 0.52]
## Em que fração do golpe a lâmina/mão/flecha encosta (contact / time em game_data.gd).
const DUAL_ACTIONS := {"attack": ["Dual1", "Dual2", "Dual3"], "special": ["Dual3", "WarCry"], "counter": ["Dual3"], "counter_guard": ["DualGuard"]}
## Armas de mão: tiro alternado, recarga, técnica ("volley") e especial.
const GUN_ACTIONS := {"attack": ["GunShotR", "GunShotL"], "shoot": ["GunShotR", "GunShotL"], "reload": ["GunReload"],
		"reload_snap": ["GunBoth"], "volley": ["GunReload"], "special": ["GunVolley"]}
const GUN_ARMS := ["GunShotR", "GunShotL", "GunReload", "GunVolley", "GunBoth"]
const CONTACT_RATIO := {"dual": [0.4, 0.4, 0.43], "guardian": [0.19, 0.23, 0.33], "arcanist": [0.26, 0.31, 0.44], "druid": [0.26, 0.31, 0.40], "ranger": [0.23, 0.23, 0.23], "necromancer": [0.26, 0.31, 0.44]}
## Curva de tempo do golpe: reta de preparação lenta e chicote até o contato, pausa de
## impacto logo depois e retorno ágil. As duas metades têm média 1: o contato continua
## no mesmo instante e o clipe termina no mesmo instante, só muda o peso do movimento.
const WARP_WIND := 0.5
const WARP_WHIP := 2.0
const WARP_HOLD := 0.34
const WARP_RECOVER := 1.55
## Esquiva: rolamento (cambalhota em volta do quadril) ou arrancada inclinada.
const ROLL_PIVOT := 0.55
const DASH_LEAN := 24.0
const TOOLS := {
	"chop": "res://assets/third_party/kenney/survival-kit/tool-axe.glb",
	"mine": "res://assets/third_party/kenney/survival-kit/tool-pickaxe.glb",
}

var _visual_asleep := false
var _class_id := ""
var _gear_enabled := true
var _gear: Array[Node3D] = []
var _gear_items := {}      # "shield" / "sword" / "staff" -> nó do modelo
var _gear_class := ""      # classe do equipamento montado
var _grip: HandGrip
var _fist_meshes: Array[MeshInstance3D] = []
var _crystal_light: OmniLight3D
var _cast_spark := 0.0     # tempo até a faísca sair do cristal
var _bow: BowGrip
var _action_length := 0.0  # duração da ação atual, para saber quando a flecha sai

const WALK_SPEED := 1.05  # m/s em que a animação Walk tem o passo certo (medido no pé apoiado)
const RUN_SPEED := 5.0   # idem para Run
const WALK_MAX := 2.2     # abaixo disso o herói anda; acima, corre
# idem, para BowRun
const BOW_RUN_SPEED := 2.95
const GUARD_WALK_SPEED := 1.4   # idem, para GuardWalk e GuardRun
const NPC_WALK_SPEED := 0.96     # sem a pisada
const NPC_GUARD_WALK_SPEED := 1.3
const GUARD_RUN_SPEED := 3.45
const SWIM_RATE := 1.2   # ritmo das braçadas nadando; boiar parado não usa

var ratio := 0.0
var ground_speed := 0.0
var move_forward := 1.0
var move_side := 0.0
var airborne := false
var swimming := false
var _gear_ink: ShaderMaterial
var water_level := -1000.0   # o contorno não aparece abaixo desta altura
var _water_shown := -1000.0
var guarding := false      # escudo erguido (bloqueio)
var _shield_arm: ShieldArm
var _parry_left := 0.0
var _parry_length := 0.25
var _was_swimming := false
var dance := ""            # clipe da dança em andamento (emotes.gd); as armas somem da mão
var _was_dancing := false
var riding := false        # sentado na montaria
var _was_riding := false
var _rider: SkeletonModifier3D
var _was_fallen := false
var turn_lean := 0.0
var fallen := false
## Pausa as animações (usado pelo criador para mostrar a pose parada).
var animate := true
## Leitura no jogo: luz própria mínima, borda de luz no lado escuro e silhueta quando
## algo cobre o herói. O criador desliga (in_world = false) para mostrar o modelo puro.
var in_world := true
var _xray: ShaderMaterial
var _xray_enabled := true
var _skeleton: Skeleton3D
var _head_lift: HeadLift
var _posture: Posture
var _legs: LegPlant
var _stance: HeroStance
var _flow: HeroFlow
var _fall := 0.0             # velocidade da queda, para o tranco ao tocar o chão
var _was_airborne := false
var _last_y := 0.0
var _leaping := false
const LEAP_START := 0.05   # s do impulso; o resto do clipe dobra o corpo já no ar
const JUMP_PACE := 5.5    # m/s de subida ou queda em que a pose do salto está completa

var appearance: Dictionary = Appearance.defaults()
var model: Node3D
var anim: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _parts := {}            # nome do objeto -> MeshInstance3D
var _toon: Array[ShaderMaterial] = []
var _action_left := 0.0
var _action_rate := 1.0
var _warp_contact := -1.0   # fração do contato; negativo = sem curva
var _warp_mean_a := 1.0
var _warp_mean_b := 1.0
var _hold := 0.0
var _flash := 0.0
var _flash_color := Color(1, 0.25, 0.2)
var _current := ""
## Ataque andando: as pernas seguem a corrida (anim, só ossos de baixo) e o tronco faz o golpe
## (_upper, só ossos de cima). Sem isso o herói desliza com os pés parados.
var _upper: AnimationPlayer
var _split := false
var _upper_speed := 1.0
## Golpes de corpo inteiro que saltam ou caem: aí o pé não é puxado para o chão.
const AIR_CLIPS := ["JumpAttack", "LeapSlam", "BowLeap", "BowRoll", "BowKick", "Death", "GuardDeath", "StandUp", "Dodge", "MixamoJump", "Jumping", "Jump", "DualDash"]
const LOWER_BONES := ["root", "hips", "upperleg", "lowerleg", "foot", "toes"]
const SPLIT_KINDS := ["attack", "shoot", "cast"]
const SPLIT_MIN_SPEED := 0.35
const DEATH_SPEED := 1.25
var _dodge := ""
var _dodge_t := 0.0
var _dodge_len := 0.3
var _dodge_clip := false   # rolamento do Patrulheiro vem da animação (BowRoll), não da cambalhota
var _tools := {}           # "chop"/"mine" -> nó preso à mão
var _tool_left := 0.0
const TOOL_SCALE := 3.0    # o modelo do kit tem 25 cm: ferramenta de 75 cm
const TOOL_GRIP_Y := 0.05  # ponto do cabo (no modelo) que fica no punho


func _ready() -> void:
	# figurante (não é o herói de um jogador): npc_rest.gd pode pô-lo para descansar
	if in_world and not _belongs_to_player():
		add_to_group("npc_bodies")
		# silhueta atrás do cenário é só para o herói de um jogador: nos figurantes era
		# uma passada transparente a mais em cada peça (e a máscara recalculada todo quadro)
		_xray_enabled = false
	AnimeInk.ensure_inner_lines(self)   # linhas internas (uma passada por viewport)
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Modelo do herói não encontrado: " + MODEL_PATH)
		return
	model = packed.instantiate()
	model.rotation.y = PI  # a base olha para -Y no Blender (= +Z no Godot)
	add_child(model)
	var body := model.find_child("Body", true, false) as MeshInstance3D
	var rig := model.find_children("*", "Skeleton3D", true, false)
	if body != null and not rig.is_empty():
		body.mesh = Sculpt.body(_refine_hand_volume(body.mesh as ArrayMesh, rig[0]))
		Sculpt.add_band(model)
	AnimeFace.build(model)
	_fitted_hair = FittedHair.install(model)
	_fitted_wardrobe = FittedWardrobe.install(model)
	_index(model)
	anim = _find_anim(model)
	_add_mixamo_clips()
	_add_posture(model)
	_make_upper_player()
	if anim:
		for clip: String in ["Idle", "Walk", "Run", "BowIdle", "BowWalk", "BowRun", "GuardIdle", "GuardWalk", "GuardRun"]:
			if anim.has_animation(clip):
				anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	apply_appearance(appearance)
	_play("Idle", 0.0)


## Cache clips once; share immutable animations across characters.
func _add_mixamo_clips() -> void:
	if anim == null or not ResourceLoader.exists(MIXAMO_PATH):
		return
	if _mixamo_clips.is_empty():
		_cache_clips(MIXAMO_PATH)
		_cache_clips(FISHING_PATH)
		_cache_clips(DUAL_PATH)
		_cache_clips(GUN_PATH)
		_cache_clips(DANCE_PATH)
	var library := anim.get_animation_library("")
	for name: StringName in _mixamo_clips:
		if not library.has_animation(name):
			library.add_animation(name, _mixamo_clips[name])


func _cache_clips(path: String) -> void:
	var source := (load(path) as PackedScene).instantiate()
	var player := _find_anim(source)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	var target_skeleton := skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	if player != null and target_skeleton != null:
		var target_path := anim.get_node(anim.root_node).get_path_to(target_skeleton)
		for name: StringName in player.get_animation_list():
			if name == &"RESET":
				continue
			var clip := player.get_animation(name).duplicate() as Animation
			for track in range(clip.get_track_count() - 1, -1, -1):
				var bone := clip.track_get_path(track)
				if bone.get_subname_count() != 1 or target_skeleton.find_bone(bone.get_subname(0)) < 0:
					clip.remove_track(track)
				else:
					clip.track_set_path(track, NodePath(str(target_path) + ":" + str(bone.get_subname(0))))
			if name in [&"Swim", &"TreadWater", &"FishingIdle", &"FishingStruggling", &"FishingReeling", &"DualIdle", &"DualSpin", &"GunIdle", &"GunSpin"] or name.begins_with("Dance_"):
				clip.loop_mode = Animation.LOOP_LINEAR
			_mixamo_clips[name] = clip
	source.free()


func _belongs_to_player() -> bool:
	var node := get_parent()
	while node != null:
		if node.is_in_group("players"):
			return true
		node = node.get_parent()
	return false


## Guarda-roupa sob demanda: só as peças vestidas existem no esqueleto. Antes cada herói e
## NPC carregava as 80 peças escondidas (42 milhões de vértices e 1 GB de vídeo na vila).
static var _outfit_paths := {}      # "top__couro" -> caminho do .glb
static var _outfit_scenes := {}     # idem -> PackedScene já usada, para trocar sem travar
var _worn_outfits := {}             # "top__couro" -> malhas presas ao esqueleto
var _outfits_feminine := false
var _parked := {}                   # peça da base escondida -> malha guardada


func _wear_outfits(show: Array[String]) -> void:
	if _outfit_paths.is_empty():
		for path: String in OUTFITS:
			_outfit_paths[path.get_file().get_basename()] = path
	# a roupa é moldada ao corpo ao vestir: trocou o tipo de corpo, veste de novo
	var feminine := Appearance.is_feminine(appearance)
	var refit := feminine != _outfits_feminine
	_outfits_feminine = feminine
	for id: String in _worn_outfits.keys():
		if id in show and not refit:
			continue
		for mi: MeshInstance3D in _worn_outfits[id]:
			_meshes.erase(mi)
			_parts.erase(str(mi.name))
			_parked.erase(str(mi.name))
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		_worn_outfits.erase(id)
	for id: String in show:
		if _outfit_paths.has(id) and not _worn_outfits.has(id):
			_attach_outfit(id)
	if is_instance_valid(_skeleton):
		var worn: Array = []
		for id: String in _worn_outfits:
			worn.append_array(_worn_outfits[id])
		ClothMotion.ensure(_skeleton, worn)


## Passa as malhas da peça para o esqueleto do herói, para animarem junto.
func _attach_outfit(id: String) -> void:
	if not is_instance_valid(_skeleton):
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		_skeleton = found[0]
	if not _outfit_scenes.has(id):
		_outfit_scenes[id] = load(_outfit_paths[id]) as PackedScene
	var packed := _outfit_scenes[id] as PackedScene
	if packed == null:
		push_warning("Peça de roupa não encontrada: " + str(_outfit_paths[id]))
		return
	var worn: Array[MeshInstance3D] = []
	var piece := packed.instantiate()
	for mi: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		mi.get_parent().remove_child(mi)
		mi.owner = null
		_skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		if _outfits_feminine:
			mi.mesh = Sculpt.garment(mi.mesh as ArrayMesh, mi.skin, _skeleton)
		# peça do alfaiate (tools/alfaiate) já vem com o peso certo: placa num osso só, pano solto
		var tailored := _tailored(mi.mesh)
		if not tailored and not CLOTH.any(func(k: String) -> bool: return k in id):
			ArmorRigid.apply(mi, id)
		if id.begins_with("gloves__") and not tailored:
			mi.mesh = _refine_hand_volume(mi.mesh as ArrayMesh, _skeleton)
		_index(mi)
		worn.append(mi)
	piece.free()
	_worn_outfits[id] = worn


static func _tailored(mesh: Mesh) -> bool:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat != null and mat.resource_name in ["Mat_Pano", "Mat_Couro", "Mat_Metal", "Mat_Malha", "Mat_Brilho", "Mat_Luz", "Mat_PanoTinto", "Mat_CouroTinto", "Mat_CalcaTinta"]:
			return true
	return false


## Black, moicano ou rabo não atravessam a copa do chapéu.
func _fit_hair_under_hat(line := Appearance.hat_line(appearance), drop := Appearance.hat_drop(appearance)) -> void:
	if not _fitted_hair:
		return
	for pname: String in _parts:
		var piece: MeshInstance3D = _parts[pname]
		if not pname.begins_with("hair__") or not piece.visible or piece.mesh == null:
			continue
		if not piece.has_meta("full_hair"):
			piece.set_meta("full_hair", _with_rest(piece.mesh as ArrayMesh))
		var full: ArrayMesh = piece.get_meta("full_hair")
		if line > 0.0 and pname in ["hair__rabo", "hair__samurai"]:
			full = FittedHair.low_tail(full, line, pname == "hair__samurai")
		# capa, gola alta e couraça: o comprido cai por cima delas
		for id: String in _worn_outfits:
			if id.begins_with("top__") and not Appearance.hair_inside(appearance):
				full = FittedHair.over_clothes(full, _worn_outfits[id], id + str(_outfits_feminine))
		if line > 0.0:
			full = FittedHair.under_hat(full, line, drop)
		var ring: Array = Appearance.CHOICES["helm"].get(appearance.get("helm", ""), {}).get("hair_ring", [])
		piece.mesh = FittedHair.under_band(full, ring) if not ring.is_empty() and pname != "hair__black" else full


## Peça escondida não segura malha: com esqueleto, cada uma custa memória de vídeo e
## conta de ossos mesmo invisível.
func _park_hidden_parts() -> void:
	for pname: String in _parts:
		var mi: MeshInstance3D = _parts[pname]
		if mi.visible and _parked.has(pname):
			mi.mesh = _parked[pname]
			_parked.erase(pname)
		elif not mi.visible and mi.mesh != null and not _parked.has(pname):
			_parked[pname] = mi.mesh
			mi.mesh = null


func _index(node: Node) -> void:
	if node is MeshInstance3D:
		# os penteados são 22 e só um aparece: o escolhido é preparado em _fit_hair_under_hat
		if not (_fitted_hair and str(node.name).begins_with("hair__")):
			node.mesh = _with_rest(node.mesh as ArrayMesh)
		_meshes.append(node)
		if "__" in node.name:
			_parts[str(node.name)] = node
			if not _fitted_hair and str(node.name).begins_with("hair__"):
				HairLift.apply(node)
				for style: String in HairLift.STYLES:
					if HairLift.STYLES[style] == str(node.name) and not _parts.has("hair__" + style):
						var dup := MeshInstance3D.new()
						dup.name = "hair__" + style
						dup.mesh = HairLift.styled(node.mesh as ArrayMesh, style)
						dup.skin = node.skin
						dup.transform = node.transform
						node.get_parent().add_child(dup)
						dup.skeleton = node.skeleton
						_meshes.append(dup)
						_parts[str(dup.name)] = dup
	for c in node.get_children():
		_index(c)


func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


# --- Aparência -------------------------------------------------------------------

func apply_profile(profile: Dictionary) -> void:
	_class_id = str(profile.get("class", _class_id))
	apply_appearance(profile.get("appearance", {}))
	_update_gear()


func apply_appearance(app: Dictionary) -> void:
	appearance = Appearance.normalize(app)
	if model == null:
		return
	var show := Appearance.parts(appearance)
	_wear_outfits(show)
	for pname: String in _parts:
		# os globos dos olhos dão lugar ao rosto desenhado (anime_face.gd)
		_parts[pname].visible = pname.trim_suffix("_pele") in show and not pname.begins_with("eye__")
		# com armadura, a pele que sobraria entre as peças vira roupa de baixo (no corpo)
		# peitoral de armadura (opção com "suit", mesmo vazio): a pele que vem com ele some
		if pname.ends_with("_pele") and (Appearance.suit_regions(appearance) != 0
				or Appearance.CHOICES["top"].get(appearance.get("top", ""), {}).has("suit")):
			_parts[pname].visible = false
	# elmo fechado: some o cabelo e o rosto desenhado (a cabeça some pela região 1)
	if Appearance.hides_hair(appearance):
		for pname: String in _parts:
			if pname.begins_with("hair__"):
				_parts[pname].visible = false
	_park_hidden_parts()
	_fit_hair_under_hat()
	if Appearance.is_feminine(appearance):   # camisa, calça e botas da base
		for pname: String in _parts:
			var piece: MeshInstance3D = _parts[pname]
			if piece.visible and piece.mesh != null and pname.get_slice("__", 0) in ["top", "bottom", "feet"]:
				piece.mesh = Sculpt.garment(piece.mesh as ArrayMesh, piece.skin, piece.get_node(piece.skeleton) as Skeleton3D)
	var face := model.find_child("face_features", true, false)
	if face:
		face.visible = not Appearance.covers_head(appearance)
	var shapes := Appearance.blend_shapes(appearance)
	for mi in _meshes:
		var mesh := mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_blend_shape_count():
			mi.set_blend_shape_value(i, float(shapes.get(str(mesh.get_blend_shape_name(i)), 0.0)))
	model.scale = Vector3.ONE * float(appearance.get("height", 1.0))
	_apply_materials()


## Pintura da armadura pelo set que está no nome da malha ("top__dragao").
static func _armor_tex(mesh_name: String, fallback: Texture2D) -> Texture2D:
	var set_id := mesh_name.get_slice("__", 1)
	if not ARMOR_TEX.has(set_id):
		return fallback
	return load(ARMOR_TEX[set_id]) as Texture2D


# As duas ordens usam moldes do guarda-roupa com acabamentos próprios por peça.
const NECRO_DYES := {"ossario": Color("#56eac1"), "ceifador": Color("#ad89fa")}


func _apply_materials() -> void:
	_toon.clear()
	_water_shown = -1000.0
	var skin := Appearance.color("skin", appearance["skin"])
	var hair := Appearance.color("hair_color", appearance["hair_color"])
	var eye := Appearance.color("eye_color", appearance["eye_color"])
	var top := Appearance.color("top_color", appearance["top_color"])
	var bottom := Appearance.color("bottom_color", appearance["bottom_color"])
	var hidden := Appearance.hidden_regions(appearance)
	var hide_body_brow := false   # sobrancelha esculpida faz parte do corpo
	var cache := {}
	for mi in _meshes:
		var mesh := mi.mesh
		if mesh == null:
			continue
		# sem a simplificação por distância do Godot para o jogador; nos NPCs usa LOD suave
		# para poupar centenas de milhares de triângulos na vila sem perder leitura.
		var is_npc := is_in_group("npc_bodies")
		if is_npc:
			mi.lod_bias = 1.6 if _tailored(mi.mesh) else 3.0
			mi.visibility_range_end = 95.0
		else:
			mi.lod_bias = 14.0 if _tailored(mi.mesh) else 128.0   # roupa do alfaiate é fechada: aguenta simplificar de longe
		var field := str(mi.name).get_slice("__", 0)
		var finish := str(appearance.get(field, ""))
		var necro_piece := NECRO_DYES.has(finish)
		for i in mesh.get_surface_count():
			var src := mesh.surface_get_material(i)
			# o export do Blender marca os materiais dos olhos com "__toon"
			var mname := src.resource_name.trim_suffix("__toon") if src else ""
			var tex: Texture2D = (src as BaseMaterial3D).albedo_texture if src is BaseMaterial3D else null
			if mname.begins_with("Mat_Armor"):
				tex = _armor_tex(str(mi.name), tex)
			var cache_key := "%s:%d" % [mname, tex.get_rid().get_id()] if tex != null else mname
			var soft_armor := "__couro" in str(mi.name) or "__pelagem" in str(mi.name) or "__andarilho" in str(mi.name) \
					or str(mi.name).get_slice("__", 1) in ["elmo_andarilho", "elmo_pelagem", "elmo_noturno", "elmo_musgo", "elmo_violeta"]
			if soft_armor:
				cache_key += ":soft"
			if necro_piece:
				cache_key += ":" + finish
			if not cache.has(cache_key):
				var made := _material_for(mname, skin, hair, eye, top, bottom, hidden, hide_body_brow, tex, soft_armor)
				if made is ShaderMaterial and (made as ShaderMaterial).shader == TOON:
					if necro_piece:
						made.set_shader_parameter("soul_dye", NECRO_DYES[finish])
						made.set_shader_parameter("spirit_tint", NECRO_DYES[finish])
					made.set_shader_parameter("has_rest", mname in REST_PAINTED)
					made.set_shader_parameter("garment", 1 if mname == "Mat_Pants" else (2 if mname in ["Mat_PantsTrim", "Mat_Cloth", "Mat_ClothTrim"] else 0))
				cache[cache_key] = made
			mi.set_surface_override_material(i, cache[cache_key])
	_hide_sculpted_hands()   # materiais novos: a mão escondida tem de continuar escondida


func _material_for(mname: String, skin: Color, hair: Color, eye: Color, top: Color,
		bottom: Color, hidden: int, hide_body_brow: bool, tex: Texture2D = null, soft_armor: bool = false) -> Material:
	match mname:
		"Mat_Vest":
			var vest := _sculpt_mat(VEST_COLOR, 4)
			vest.set_shader_parameter("use_vertex_color", true)
			vest.set_shader_parameter("self_light", 0.045)
			return vest
		"Mat_Pano", "Mat_Couro", "Mat_Metal", "Mat_Malha", "Mat_Brilho", "Mat_Luz":   # alfaiate: cor no vértice
			var surface: int = {"Mat_Pano": 2, "Mat_Metal": 5, "Mat_Malha": 5}.get(mname, 4)
			var sewn := _sculpt_mat({2: Color("#a89a80"), 5: Color("#8b909a")}.get(surface, LEATHER), surface)
			sewn.set_shader_parameter("use_vertex_color", true)
			sewn.set_shader_parameter("self_light", {"Mat_Brilho": 0.45, "Mat_Luz": 0.95}.get(mname, 0.03))   # Luz: pedra das lendárias
			if surface == 5:
				sewn.set_shader_parameter("metal", 1.0 if mname == "Mat_Metal" else 0.55)
				sewn.set_shader_parameter("metal_detail", METAL_DETAIL)
				sewn.set_shader_parameter("metal_normal", METAL_NORMAL)
				sewn.set_shader_parameter("metal_detail_strength", 0.10)
				sewn.set_shader_parameter("metal_normal_strength", 0.035)
				sewn.set_shader_parameter("paint_variation", 0.0)
			_ink_gear(sewn)
			return sewn
		"Mat_PanoTinto", "Mat_CouroTinto", "Mat_CalcaTinta":   # roupa inicial: sombra no vértice, cor do jogador
			var dye := bottom if mname == "Mat_CalcaTinta" else top
			var dyed := _sculpt_mat(dye, 4 if mname == "Mat_CouroTinto" else 2)
			dyed.set_shader_parameter("use_vertex_color", true)
			dyed.set_shader_parameter("dye", dye)
			dyed.set_shader_parameter("self_light", 0.03)
			_ink_gear(dyed)
			return dyed
		"Mat_Armor":
			var armor := _sculpt_mat(ARMOR_COLOR, 5)
			if tex != null:   # pintura da referência (tools/pintar_armaduras)
				armor.set_shader_parameter("use_albedo_tex", true)
				armor.set_shader_parameter("albedo_tex", tex)
			armor.set_shader_parameter("use_vertex_color", true)
			armor.set_shader_parameter("self_light", 0.055 if in_world else 0.02)
			armor.set_shader_parameter("metal", 0.12 if soft_armor else 1.0)
			armor.set_shader_parameter("metal_detail", METAL_DETAIL)
			armor.set_shader_parameter("metal_normal", METAL_NORMAL)
			armor.set_shader_parameter("metal_detail_strength", 0.10)
			armor.set_shader_parameter("metal_normal_strength", 0.035)
			armor.set_shader_parameter("paint_variation", 0.0)
			return armor
		"Mat_ArmorTex", "Mat_ArmorSpirit":
			var is_spirit := mname == "Mat_ArmorSpirit"
			var ref_col := Color("#4f7c61") if is_spirit else Color("#6e8494")
			var armor := _sculpt_mat(ref_col, 5)
			if tex != null:
				armor.set_shader_parameter("use_albedo_tex", true)
				armor.set_shader_parameter("albedo_tex", tex)
			armor.set_shader_parameter("self_light", 0.065 if in_world else 0.03)
			armor.set_shader_parameter("metal", 0.12 if soft_armor else 1.0)
			armor.set_shader_parameter("metal_detail", METAL_DETAIL)
			armor.set_shader_parameter("metal_normal", METAL_NORMAL)
			armor.set_shader_parameter("metal_detail_strength", 0.10)
			armor.set_shader_parameter("metal_normal_strength", 0.035)
			armor.set_shader_parameter("paint_variation", 0.0)
			if is_spirit:
				armor.set_shader_parameter("spirit_tint", Color("#46f0a6"))
			return armor
		"Mat_Skin":
			var scalp := _sculpt_mat(skin, 1, hidden)
			scalp.set_shader_parameter("neck_seam_fill", _fitted_wardrobe and appearance.get("top", "") in ["camisa", "colete", "tunica", "casaco", "gibao"])
			scalp.set_shader_parameter("waist_seam_fill", appearance.get("bottom", "") in ["bermuda", "calca", "calca_cintas"])
			scalp.set_shader_parameter("suit_regions", Appearance.suit_regions(appearance))
			scalp.set_shader_parameter("suit_color", SUIT_COLOR)
			# braçadeira com "hand_color": a mão vira luva da cor do set
			var hand_glove: Dictionary = Appearance.CHOICES["gloves"].get(appearance.get("gloves", ""), {})
			if hand_glove.has("hand_color"):
				# braçadeira que não esconde o antebraço: ele também vira luva
				scalp.set_shader_parameter("glove_regions", 1 << 7 | (0 if 6 in hand_glove.get("hides", []) else 1 << 6))
				scalp.set_shader_parameter("glove_color", Color(str(hand_glove["hand_color"])))
			# cabelo pintado onde a escultura do cabelo deixa a pele à mostra
			var mode: int = {"topete": 1, "medio": 2, "atras": 1, "espetado": 1, "chanel": 2, "coque": 1, "curto": 3}.get(str(appearance.get("hair", "")), 0)
			scalp.set_shader_parameter("scalp_mode", 0 if _fitted_hair else mode)
			scalp.set_shader_parameter("scalp_color", hair.darkened(0.05 if mode == 2 else 0.12))
			return scalp
		"Mat_GripSkin":
			# mão que segura a arma: a luva da armadura que cobre a mão dá a cor ("grip_color");
			# sem ela, pele (ou a roupa de baixo, se a mão está coberta)
			var glove: Dictionary = Appearance.CHOICES["gloves"].get(appearance.get("gloves", ""), {})
			if glove.has("grip_color"):
				return _sculpt_mat(Color(str(glove["grip_color"])), 4)
			return _sculpt_mat(SUIT_COLOR if Appearance.suit_regions(appearance) & (1 << 7) else skin, 1)
		"Mat_NoseSkin":
			return _toon_mat(skin, false)
		"Mat_Hair", "Mat_Beard":
			var strands := _sculpt_mat(hair, 3)
			strands.set_shader_parameter("hair_shine", 0.0)
			if _fitted_hair:
				strands.set_shader_parameter("shade_softness", 0.10)
				strands.set_shader_parameter("hair_strands", mname == "Mat_Hair")
			# visto de cima o cabelo recebia luz por inteiro e virava um disco chapado
			strands.set_shader_parameter("shade_threshold", 0.18 if _fitted_hair else 0.4)
			return strands
		"Mat_Stubble":
			return _toon_mat(skin.lerp(hair, 0.42), false)
		"Mat_Cloth":
			return _sculpt_mat(top, 2)
		"Mat_ClothTrim":
			return _sculpt_mat(top.darkened(0.16), 2)
		"Mat_Pants":
			return _sculpt_mat(bottom, 2)
		"Mat_PantsTrim":
			return _sculpt_mat(bottom.darkened(0.16), 2)
		"Mat_Leather":
			return _sculpt_mat(LEATHER, 4)
		"Mat_EyeWhite":
			return _flat(Color("#fbf7f0"))
		"Mat_EyeIris":
			return _flat(eye)
		"Mat_Pupil":
			return _flat(eye.darkened(0.75))
		"Mat_Lash":
			return _flat(OUTLINE_COLOR)
		"Mat_Face":
			return _face_mat(hair)
		"Mat_Mouth", "Mat_Brow", "Mat_BrowPart":   # boca e sobrancelhas vêm do rosto desenhado
			return _invisible()
		"Mat_Outline":
			return _invisible()
	return _toon_mat(Color(0.8, 0.8, 0.8), true)


## Diz à silhueta onde o próprio herói está, para ela só aparecer atrás do cenário.
func _update_silhouette_mask() -> void:
	if not _xray_enabled or _xray == null or model == null or not is_visible_in_tree():
		return
	# o esqueleto é procurado uma vez só: a busca na árvore todo quadro custava caro
	if not is_instance_valid(_skeleton):
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		_skeleton = found[0]
	var skeleton := _skeleton
	var at := func(bone: String) -> Vector3:
		var i := skeleton.find_bone(bone)
		return (skeleton.global_transform * skeleton.get_bone_global_pose(i)).origin if i >= 0 else global_position
	var size := model.global_transform.basis.get_scale().y
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var r := PackedFloat32Array()
	for part: Array in BODY_PARTS:
		var start: Vector3 = at.call(part[0])
		var end: Vector3 = at.call(part[1])
		if part[0] == "head":     # do pescoço ao alto do cabelo, no eixo da cabeça
			var head := skeleton.find_bone("head")
			var axis := (skeleton.global_transform.basis * skeleton.get_bone_global_pose(head).basis.y).normalized()
			end = start + axis * 0.22 * size
		a.append(start)
		b.append(end)
		r.append(float(part[2]) * size)
	# saia, tabardo e capa também são do herói: sem isto a perna atrás do pano saía pintada nele
	var cloth := skeleton.get_node_or_null(ClothMotion.NODE)
	if cloth != null and cloth.active:
		var reach: PackedVector3Array = cloth.reach
		for i in range(0, reach.size(), 2):
			a.append(skeleton.global_transform * reach[i])
			b.append(skeleton.global_transform * reach[i + 1])
			r.append(0.17 * size)
	_xray.set_shader_parameter("part_a", a)
	_xray.set_shader_parameter("part_b", b)
	_xray.set_shader_parameter("part_r", r)
	var blade := "staff" if _gear_items.has("staff") else ("bow" if _gear_items.has("bow") else "claw" if _gear_items.has("claw") else "sword")
	_xray.set_shader_parameter("sword_half", {"staff": Vector3(0.2, 0.95, 0.14), "bow": Vector3(0.34, 0.68, 0.08),
			"claw": Vector3(0.38, 0.09, 0.12), "sword": Vector3(0.15, 0.53, 0.09)}[blade])
	for key: String in ["shield", blade]:
		var item := _gear_items.get(key) as Node3D
		if key == "shield" and item == null:
			item = _gear_items.get("sword2", _gear_items.get("claw2")) as Node3D     # a máscara do escudo cobre a segunda arma
		var armed := item != null and item.is_visible_in_tree()
		_xray.set_shader_parameter(("shield" if key == "shield" else "sword") + "_inv",
				Projection(item.global_transform.affine_inverse()) if armed else Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO))


## The NPC uniform/civilian systems already intend to disable the through-wall
## silhouette. Remove the transparent draw pass itself instead of drawing alpha 0.
## The ordinary anime outline remains the preceding pass, unchanged.
func disable_xray() -> void:
	if not _xray_enabled:
		return
	_xray_enabled = false
	if _xray == null or model == null:
		return
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i)
			while material != null:
				if material.next_pass == _xray:
					material.next_pass = null
					break
				material = material.next_pass

func _xray_pass() -> ShaderMaterial:
	if _xray == null:
		_xray = ShaderMaterial.new()
		_xray.shader = XRAY
		_xray.render_priority = 10
	return _xray


func _toon_mat(c: Color, outline: bool, hidden := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	# cel shading de borda seca, com 2 tons de sombra (meio-tom e núcleo)
	m.set_shader_parameter("shade_softness", 0.025)
	m.set_shader_parameter("shade2_strength", 1.0)
	if in_world:
		m.set_shader_parameter("far_soften", 1.0)   # de longe: sombra sem pintinhas, sem chiado
		m.set_shader_parameter("self_light", 0.14)
		m.set_shader_parameter("rim_in_shade", 0.6)
		m.set_shader_parameter("rim_strength", 0.45)
	m.set_shader_parameter("albedo", c)
	# sombra de anime: puxada para o rosa/roxo, não para o marrom
	m.set_shader_parameter("shade_color", Color(c.r * 0.68, c.g * 0.52, c.b * 0.70))   # sombra contrastada
	m.set_shader_parameter("rim_color", c.lightened(0.35))
	m.set_shader_parameter("hidden_regions", hidden)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("outline_color", OUTLINE_COLOR)
		o.set_shader_parameter("hidden_regions", hidden)
		if in_world:
			# o teto de 2,8 cm deixava o traço com ~1,9 px na câmera do jogo (sumia no MSAA);
			# 4,5 cm dá ~3 px de longe, e de perto continua valendo outline_px
			o.set_shader_parameter("outline_max_m", 0.045)
		o.render_priority = 1      # depois de tudo que grava o stencil
		m.next_pass = o
		if in_world and _xray_enabled:
			o.next_pass = _xray_pass()
	elif in_world and _xray_enabled:
		m.next_pass = _xray_pass()
	_toon.append(m)
	return m


## More dimensional surface finish without changing the mesh, palette or rig.
func _sculpt_mat(c: Color, kind: int, hidden := 0) -> ShaderMaterial:
	var m := _toon_mat(c, true, hidden)
	m.set_shader_parameter("sculpt_surface", kind)
	m.set_shader_parameter("painted", 1.0)   # volume e cor pintados (toon_character.gdshader)
	m.set_shader_parameter("shade_softness", 0.22)
	m.set_shader_parameter("shade2_strength", 0.35)
	m.set_shader_parameter("self_light", 0.035 if in_world else 0.0)
	m.set_shader_parameter("paint_variation", 0.035 if kind == 1 else 0.08)
	m.set_shader_parameter("rim_strength", 0.18)
	if kind == 2 or kind == 1:
		m.set_shader_parameter("cloth_normal", CLOTH_NORMAL)
	if m.next_pass is ShaderMaterial:
		m.next_pass.set_shader_parameter("outline_px", 2.1)
		m.next_pass.set_shader_parameter("outline_max_m", 0.027)
	return m


## Traço preto entre as peças da roupa (placa, pena, debrum, pedra), além do contorno de fora.
## Entra depois do contorno, que continua sendo o primeiro next_pass.
func _ink_gear(m: ShaderMaterial) -> void:
	var line := m.next_pass as ShaderMaterial
	if line == null or line.shader != OUTLINE:
		return
	if _gear_ink == null:
		_gear_ink = ShaderMaterial.new()
		_gear_ink.shader = GEAR_INK
		_gear_ink.next_pass = line.next_pass
	line.next_pass = _gear_ink


func _face_mat(hair: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FACE
	m.set_shader_parameter("iris_tex", AnimeFace.iris(str(appearance.get("eye_color", "castanho"))))
	m.set_shader_parameter("brow_color", hair.darkened(0.52))
	m.set_shader_parameter("blush", 0.30)
	m.set_shader_parameter("sculpted_face", true)
	m.set_shader_parameter("feminine", 1.0 if appearance.get("body_type") == "feminino" else 0.0)
	m.set_shader_parameter("slit", appearance.get("eyes") == "fenda")
	var look: int = int(Appearance.CHOICES["look"].get(str(appearance.get("look", "padrao")), {}).get("look", 0))
	if look > 0:
		m.set_shader_parameter("use_look", true)
		m.set_shader_parameter("look_tex", AnimeFace.look_texture(look))
		m.set_shader_parameter("look_mask", AnimeFace.look_texture(look, true))
		m.set_shader_parameter("iris_color", Appearance.color("eye_color", str(appearance.get("eye_color", "castanho"))))
	m.set_shader_parameter("self_light", 0.035 if in_world else 0.015)
	return m


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	m.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	m.stencil_reference = AnimeInk.HERO
	return m


func _invisible() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


# --- Pescaria ---------------------------------------------------------------------

var _fishing: SkeletonModifier3D
var _was_fishing := false


## Vara, linha e gesto de pesca (fishing_rig.gd); vazio guarda tudo.
func fish(mode: String, at: Vector3) -> void:
	_set_visual_sleep(false)
	VisualSleep.tick_animation(anim, 0.0, false)
	if _fishing == null:
		if mode.is_empty() or model == null:
			return
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		_fishing = preload("res://scripts/player/fishing_rig.gd").new()
		_fishing.name = "Pescaria"
		found[0].add_child(_fishing)
	_fishing.get_parent().move_child(_fishing, -1)   # depois das empunhaduras das armas
	_fishing.call("set_mode", mode, at)
	_stow(true)


func _stow(away: bool) -> void:
	for key: String in ["sword", "staff", "bow", "shield", "sword2", "claw", "claw2"]:
		var weapon := _gear_items.get(key) as Node3D
		if weapon != null:
			weapon.visible = not away
	if _bow != null:
		_bow.active = not away and _gear_enabled and not swimming


# --- Ferramentas -----------------------------------------------------------------

## Machado ou picareta na mão enquanto coleta; a espada some nesse tempo.
func _hold_tool(kind: String, duration: float) -> void:
	if not kind.is_empty() and not _tools.has(kind):
		_tools[kind] = _build_tool(TOOLS[kind])
	for key: String in _tools:
		if _tools[key] != null:
			(_tools[key] as Node3D).visible = key == kind
	_tool_left = duration + 0.25 if not kind.is_empty() else 0.0
	for key: String in ["sword", "staff", "bow", "sword2", "claw", "claw2"]:
		var weapon := _gear_items.get(key) as Node3D
		if weapon != null:
			weapon.visible = kind.is_empty()


func _update_tool(delta: float) -> void:
	if _tool_left > 0.0:
		_tool_left -= delta
		if _tool_left <= 0.0:
			_hold_tool("", 0.0)


## Cabo atravessando o punho, cabeça do lado do polegar e gume para os nós dos dedos.
func _build_tool(path: String) -> Node3D:
	if model == null:
		return null
	var found := model.find_children("*", "Skeleton3D", true, false)
	var packed := load(path) as PackedScene
	if found.is_empty() or packed == null or (found[0] as Skeleton3D).find_bone("hand.r") < 0:
		return null
	var holder := BoneAttachment3D.new()
	holder.bone_name = "hand.r"
	found[0].add_child(holder)
	var item := packed.instantiate() as Node3D
	var tilt := deg_to_rad(SWORD_TILT)
	var handle := Vector3(-cos(tilt), sin(tilt), 0.0)
	var blade := Vector3(sin(tilt), cos(tilt), 0.0)
	var basis := Basis(-blade, handle, (-blade).cross(handle)).scaled_local(Vector3.ONE * TOOL_SCALE)
	item.transform = Transform3D(basis, SWORD_GRIP_AT - basis * Vector3(0, TOOL_GRIP_Y, 0))
	holder.add_child(item)
	AnimeInk.ink(item)
	return item


# --- Animação --------------------------------------------------------------------

func _play(clip: String, blend := 0.15, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	if _current != clip:
		anim.play(clip, blend)
		_current = clip
	anim.speed_scale = speed


## Tela que mostra este boneco (mochila, criador, retrato); nulo no mundo.
var _stage: CanvasItem

func _on_closed_screen() -> bool:
	if in_world or not is_inside_tree():
		return false
	if _stage == null:
		_stage = get_viewport().get_parent() as CanvasItem
	return _stage != null and not _stage.is_visible_in_tree()


func _process(delta: float) -> void:
	if _on_closed_screen():      # animava, com esqueleto e tudo, sem ninguém ver
		_set_visual_sleep(true)
		return
	if not PerfCounters.enabled:
		_update_visual(delta)
		return
	var t0 := Time.get_ticks_usec()
	_update_visual(delta)
	PerfCounters.record(t0)


func _update_visual(delta: float) -> void:
	if VisualSleep.Online.serving and is_in_group("npc_bodies"):
		_set_visual_sleep(true)
		return
	if not is_equal_approx(water_level, _water_shown):
		_water_shown = water_level
		for m in _toon:
			var line := m.next_pass as ShaderMaterial
			if line != null and line.shader == OUTLINE:
				line.set_shader_parameter("water_level", water_level)
	# NPC animation players may sleep, never the NPC or its routine. Complex
	# gestures/IK remain evaluated so the transition is always correct.
	var is_npc := is_in_group("npc_bodies")
	var sleep: bool = is_npc and anim != null and animate and _action_left <= 0.0 and _hold <= 0.0 and _flash <= 0.0 and _parry_left <= 0.0 and _cast_spark <= 0.0 and _tool_left <= 0.0 and not _split and _dodge.is_empty() and not swimming and not airborne and not fallen and not _was_swimming and not _was_fallen and not _was_fishing and (_fishing == null or not _fishing.call("busy")) and (VisualSleep.can_sleep(self) or VisualSleep.skip_frame(self))
	_set_visual_sleep(sleep)
	if sleep:
		# Only the locomotion clock is needed in this state. The NPC parent
		# is still updating motion, goals, timers and network data normally.
		_update_locomotion()
		VisualSleep.tick_animation(anim, delta, true)
		return
	VisualSleep.tick_animation(anim, 0.0, false)
	VisualSleep.tick_animation(_upper, 0.0, false)
	if _posture != null and anim != null:
		_posture.follow(_loco_name(), _split, delta)
		if _stance != null and _stance.active:
			_stance.clip = _loco_name()
			_stance.split = _split
			_stance.air = false
			_stance.dual = is_dual() or has_claws()
		if not is_npc:
			_measure_rise(delta)
			_update_flow(delta)
			_update_legs()
	if _head_lift != null:
		_head_lift.wanted = in_world and animate and not fallen and not swimming and not airborne and not guarding and _dodge.is_empty() and _action_left <= 0.0 and (_fishing == null or not _fishing.call("busy"))
	if _grip != null:
		_grip.active = _gear_enabled and not swimming and not riding and not _was_dancing
	if _bow != null:
		_bow.active = _gear_enabled and not swimming and not riding and not _was_dancing
	if _shield_arm != null:
		_parry_left = maxf(0.0, _parry_left - delta)
		var raised := (guarding or _parry_left > 0.0) and not fallen and not swimming and _dodge.is_empty()
		_shield_arm.weight = move_toward(_shield_arm.weight, 1.0 if raised else 0.0, delta * (16.0 if raised else 7.0))
		_shield_arm.thrust = sin(PI * _parry_left / _parry_length)
	_update_silhouette_mask()
	_tick_ghosts(delta)
	_update_dodge(delta)
	_update_tool(delta)
	_update_staff(delta)
	_update_bow()
	if _fishing != null and _fishing.get("_weight") > 0.0:
		_was_fishing = true
		_stow(true)
	elif _was_fishing:
		_was_fishing = false
		_stow(false)
	if anim == null:
		return
	_update_dance()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.0)
		for m in _toon:
			m.set_shader_parameter("flash", Color(_flash_color, _flash))
	if _hold > 0.0:
		_hold -= delta
		anim.speed_scale = 0.0
		if _split:
			_upper.speed_scale = 0.0
		return
	if _split:
		_upper.speed_scale = _upper_speed
	if not animate:
		anim.speed_scale = 0.0
		return
	if fallen:     # a queda corta qualquer golpe e fica no último quadro até reerguer
		_was_fallen = true
		_play_death()
		return
	if _was_fallen:
		_was_fallen = false
		action("stand_up", 0, 1.0)
	if swimming:
		if not _was_swimming:
			_end_split()
			_end_dodge()
			_hold_tool("", 0.0)
			_action_left = 0.0
			for item in _gear:
				item.visible = false
			_hide_sculpted_hands()
		_was_swimming = true
		_play("Swim" if ground_speed > 0.25 else "TreadWater", 0.22,
			clampf(ground_speed / 2.75, 0.75, 2.2) * SWIM_RATE if ground_speed > 0.25 else 1.0)
		return
	if _was_swimming:
		_was_swimming = false
		_update_gear()
	if riding:
		_rider.set("haste", move_toward(float(_rider.get("haste")), clampf((ground_speed - 2.6) / 5.4, 0.0, 1.15), delta * 2.8))
		var target_bank := clampf(turn_lean * clampf(ground_speed / 4.5, 0.0, 1.0), -1.0, 1.0)
		_rider.set("bank", lerpf(float(_rider.get("bank")), target_bank, 1.0 - exp(-delta * 8.0)))
		var target_surge := clampf((ground_speed - 9.5) / 3.5, 0.0, 1.0)
		_rider.set("surge", lerpf(float(_rider.get("surge")), target_surge, 1.0 - exp(-delta * 6.0)))
		_play("Idle", 0.12)
		return
	if _action_left > 0.0:
		if _warp_contact > 0.0 and _action_length > 0.05:
			var rate := _action_rate * _warp(1.0 - _action_left / _action_length)
			if _split:
				_upper_speed = rate
			else:
				anim.speed_scale = rate
		_action_left -= delta
		if _leaping and airborne and _action_length - _action_left > LEAP_START:
			_action_left = 0.0     # já saiu do chão: segue a pose do salto
		if _action_left <= 0.0:
			_warp_contact = -1.0
		if not _split:
			return
		if _action_left <= 0.0:
			_end_split()
	if _split and airborne:
		_end_split()
	if airborne:
		_play("Idle", 0.12)      # a pose do salto vem do Porte, conforme sobe ou cai
		_stance.air = true
		return
	if _fishing != null and _fishing.call("busy"):
		if ground_speed > 0.4:
			_fishing.call("set_mode", "", Vector3.ZERO)
		else:
			var pose: Array = _fishing.call("clip")
			_play(pose[0], 0.12, pose[1])
			return
	if _was_dancing:
		_play(dance, 0.25)
		return
	_update_locomotion()


## Guarda as armas ao começar a dançar e devolve ao parar.
func _update_dance() -> void:
	var on := not dance.is_empty() and anim.has_animation(dance) and not swimming and not riding and not fallen and not airborne
	if on:
		if not _was_dancing:
			_end_split()
			_end_dodge()
			_hold_tool("", 0.0)
		for item in _gear:      # trocar de arma no meio da dança monta outra visível
			item.visible = false
		if not _was_dancing:
			_hide_sculpted_hands()
	elif _was_dancing and not swimming:
		_update_gear()
	_was_dancing = on


func clip_names() -> Array:
	return Array(anim.get_animation_list()) if anim != null else []


## Subindo (1), no alto (0) ou caindo (-1), medido na própria altura: vale também para os outros jogadores.
func _measure_rise(delta: float) -> void:
	var y := global_position.y if is_inside_tree() else 0.0
	if delta > 0.0 and airborne:
		_fall = maxf((_last_y - y) / delta, 0.0)
		_stance.rise = lerpf(_stance.rise, clampf((y - _last_y) / delta / JUMP_PACE, -1.0, 1.0), 1.0 - exp(-18.0 * delta))
	elif not airborne:
		_stance.rise = 1.0
	_last_y = y


func _set_visual_sleep(value: bool) -> void:
	if _visual_asleep == value or model == null:
		return
	_visual_asleep = value
	# The imported subtree contains only mesh, animation and skeletal modifiers.
	# The visual controller and its gameplay parent never change process mode.
	model.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT


func _update_locomotion() -> void:
	var bow := _class_id == "ranger" and not has_sidearms() and anim.has_animation("BowIdle")
	var dual := is_dual()
	var guard := _class_id == "guardian" and not dual and anim.has_animation("GuardIdle")
	# BowIdle anda agachado e de lado, com o ombro direito puxado para trás: parado, o arco fica na mão ao lado do corpo
	var idle := "DualIdle" if dual or has_claws() else "GunIdle" if has_sidearms() else "Idle"   # GuardIdle gira o corpo 54 graus: não usado
	var walk := ("GuardWalk" if guard else "Walk")      # BowWalk é passo de espreita, agachado
	var run := "BowRun" if bow else ("GuardRun" if guard else "Run")
	var walk_speed := GUARD_WALK_SPEED if guard else WALK_SPEED
	# figurante anda no passo do próprio clipe: a passada mais larga vem da pisada (leg_plant.gd)
	if _legs != null and not _legs.active:
		walk_speed = NPC_GUARD_WALK_SPEED if guard else NPC_WALK_SPEED
	var run_speed := BOW_RUN_SPEED if bow else (GUARD_RUN_SPEED if guard else RUN_SPEED)
	var heading := -1.0 if _flow != null and _flow.back else 1.0      # recuando, a passada toca ao contrário
	if ground_speed < 0.2:
		_play_loco(idle, 0.25, 1.0)
	elif ground_speed < WALK_MAX:
		_play_loco(walk, 0.2, clampf(ground_speed / walk_speed, 0.6, 2.3) * heading)
	else:
		_play_loco(run, 0.2, clampf(ground_speed / run_speed, 0.5, 2.1) * heading)


## Morte: o clipe toca uma vez (não está na lista de loop) e o corpo fica no chão.
func _play_death() -> void:
	var clip := "GuardDeath" if _class_id == "guardian" and not is_dual() else "Death"
	if not anim.has_animation(clip):
		_play("Crouch", 0.25, 0.6)
		return
	_end_split()
	_end_dodge()
	_hold_tool("", 0.0)
	_action_left = 0.0
	_play(clip, 0.12, DEATH_SPEED)


## Cor da energia de cada estilo e o rastro que a arma desenha no ar durante um poder.
const POWER_LOOK := {
	"sword": [Color(1.0, 0.72, 0.2), "power_gold"], "dual": [Color(0.5, 0.78, 1.0), "power_steel"],
	"ice": [Color(0.35, 0.78, 1.0), "power_ice"], "fire": [Color(1.0, 0.46, 0.12), "power_fire"],
	"thunder": [Color(1.0, 0.86, 0.3), "power_volt"], "bow": [Color(0.62, 0.95, 0.35), "power_leaf"],
	"guns": [Color(1.0, 0.62, 0.24), "power_fire"], "druid": [Color(0.45, 0.95, 0.5), "power_leaf"],
	"shadow": [Color(0.24, 0.92, 0.68), "power_necro"],
}
const GHOST_STEP := 0.055      # de quanto em quanto tempo sai um vulto num avanço (s)
const SPIN_STEP := 0.085       # idem girando
var _ghost_left := 0.0         # por quanto tempo ainda saem vultos
var _ghost_wait := 0.0         # quanto falta para o primeiro
var _ghost_next := 0.0
var _ghost_step := GHOST_STEP
var _release := -1.0           # quando o poder sai: a silhueta estoura em luz


func _power_look() -> Array:
	var fallback: String = {"guardian": "sword", "arcanist": "ice", "ranger": "bow", "druid": "druid", "necromancer": "shadow"}.get(_class_id, "sword")
	return POWER_LOOK.get("dual" if is_dual() else _style, POWER_LOOK[fallback])


## Vultos por `seconds`, começando daqui a `wait`.
func ghosts(seconds: float, wait := 0.0, step := GHOST_STEP) -> void:
	if not in_world or not _belongs_to_player():
		return
	_ghost_left = seconds
	_ghost_wait = wait
	_ghost_next = 0.0
	_ghost_step = step


## Corpo de um poder: prepara (afunda), solta (estica e a silhueta estoura) e a arma risca o ar.
func _power_body(power: Dictionary, duration: float) -> void:
	if not in_world or not _belongs_to_player():
		return
	var delay := float(power.get("delay", 0.3))
	_release = delay
	if _flow != null:
		_flow.brace(delay)
	if power.has("move"):
		ghosts(float(power["move"]["time"]) + 0.05, float(power["move"]["at"]))
	elif str(power["clip"]) in ["Whirl", "DualSpin", "DualDance", "GunSpin"]:
		ghosts(duration * 0.8, 0.08, SPIN_STEP)
	_weapon_trail(duration)


func _weapon_trail(seconds: float) -> void:
	for key: String in ["sword", "sword2", "staff", "claw", "claw2"]:
		var item := _gear_items.get(key) as Node3D
		if item == null or not is_instance_valid(item) or not item.is_visible_in_tree():
			continue
		var tip := item.get_node_or_null("PontaRastro") as Node3D
		if tip == null:
			tip = Node3D.new()
			tip.name = "PontaRastro"
			item.add_child(tip)
		tip.position = _staff_crystal if key == "staff" else _claw_tip() if key.begins_with("claw") else Vector3(0, -0.52, 0)
		var ribbon: Node = OrganicFx.trail(get_tree().current_scene, tip, str(_power_look()[1]))
		if ribbon != null:
			ribbon.set("max_time", seconds)


func _tick_ghosts(delta: float) -> void:
	if _release > 0.0:
		_release -= delta
		if _release <= 0.0 and not fallen:
			HeroGhost.leave(self, Color(_power_look()[0], 0.95), 0.36, 0.085)
	if _ghost_left <= 0.0:
		return
	if _ghost_wait > 0.0:
		_ghost_wait -= delta
		return
	_ghost_left -= delta
	_ghost_next -= delta
	if _ghost_next <= 0.0:
		_ghost_next = _ghost_step
		HeroGhost.leave(self, Color(_power_look()[0], 0.6), 0.32)


var next_blow: Array = []      # golpe da fogueira a tocar no próximo action() (set_blow)
var _string_free := -1.0       # fração em que a flecha do golpe da fogueira sai


func action(kind: String, step: int, duration: float) -> void:
	var blow := next_blow
	next_blow = []
	_string_free = -1.0
	var asked := duration
	_set_visual_sleep(false)
	VisualSleep.tick_animation(anim, 0.0, false)
	VisualSleep.tick_animation(_upper, 0.0, false)
	if fallen or swimming or riding:
		return
	_end_split()
	if kind.begins_with("dodge"):
		_start_dodge(kind, duration)
		return
	_end_dodge()
	_hold_tool(kind if TOOLS.has(kind) else "", duration)
	var clip: String = ACTION_CLIPS.get(kind, "")
	if kind == "attack" and anim != null and anim.has_animation("Attack%d" % (step % 3 + 1)):
		clip = "Attack%d" % (step % 3 + 1)
		duration = COMBO_TIMES[step % 3]
	elif kind == "mine" and anim != null and anim.has_animation("Attack3"):
		clip = "Attack3"
		duration = 0.48
	elif kind == "chop" and anim != null and anim.has_animation("Attack1"):
		clip = "Attack2" if (step % 2 == 1 and anim.has_animation("Attack2")) else "Attack1"
		duration = 0.40
	if _class_id in CASTERS and anim != null and anim.has_animation("Cast1"):
		if kind == "cast" or kind == "attack":
			clip = "Cast%d" % (step % 3 + 1)
			duration = CAST_TIMES[step % 3]
			_cast_spark = duration * 0.45
		elif kind == "special":     # passo 1 = técnica (Passo Glacial), 0 = nova de gelo
			clip = "CastTech" if step == 1 else "CastArea"
			duration = 0.5 if step == 1 else 0.65
			_cast_spark = duration * 0.45
	var powers := GameData.class_powers(_class_id, _style)
	if kind == "power" and step >= 0 and step < powers.size():
		var power: Dictionary = powers[step]
		clip = power["clip"]
		duration = power["cast"]
		_cast_spark = float(power["delay"]) if _class_id in CASTERS else -1.0
		_power_body(power, duration)
	if has_sidearms() and GUN_ACTIONS.has(kind):
		clip = str(GUN_ACTIONS[kind][step % (GUN_ACTIONS[kind] as Array).size()])
		if kind == "shoot" or kind == "attack":
			duration = float(GameData.GUNS[GameData.gun_kind(_weapon_skin)]["basic"]["steps"][0]["time"])
		elif kind == "volley":
			duration = 0.32
	elif _class_id == "ranger" and not has_sidearms() and anim != null and anim.has_animation("BowShot"):
		if kind == "shoot" or kind == "attack":
			clip = "BowShot"
			duration = 0.46 if step % 3 == 2 else 0.28
		elif kind == "volley":      # Disparo de Retorno: puxa a corda até o fim
			clip = "BowDraw"
			duration = 0.5
		elif kind == "special":     # armadilha: abaixa para armar no chão
			clip = "Crouch"
			duration = 0.45
	if kind == "attack" and airborne and _class_id == "guardian":
		clip = "JumpAttack"
		blow = []
	elif not blow.is_empty() and anim != null and anim.has_animation(blow[0]):
		clip = blow[0]
		duration = asked
		if kind == "attack" and has_claws():      # golpe de perto não solta faísca de magia
			_cast_spark = 0.0
		_string_free = float(blow[3])
	elif is_dual() and DUAL_ACTIONS.has(kind):
		var pick: Array = DUAL_ACTIONS[kind]
		clip = str(pick[step % pick.size()])
		if kind == "attack":
			var steps: Array = GameData.STYLE_KITS["dual"]["basic"]["steps"]
			duration = float(steps[step % 3]["time"]) / (1.0 + GameData.RHYTHM_SPEED * _rhythm)
		elif kind == "special":
			duration = 0.6
	elif kind == "cheer":
		clip = "Battlecry"
	elif kind == "stand_up":
		clip = "StandUp"
	elif kind == "jump":
		clip = "MixamoJump"
	elif kind.begins_with("gesture_"):
		clip = "Gesture_" + kind.trim_prefix("gesture_")
	if clip.is_empty() or anim == null or not anim.has_animation(clip):
		return
	_leaping = kind == "jump"
	var spinning := clip == "DualSpin"
	if spinning:      # um giro por corte; cada ponto de Ritmo gasto dá um a mais
		duration += float(powers[step]["beat"]) * rhythm_spent
	_action_length = duration
	var skip: float = CLIP_SKIP.get(clip, 0.0)
	var length := float(CLIP_END.get(clip, anim.get_animation(clip).length)) - skip
	if not blow.is_empty():
		skip = blow[1]
		length = (float(blow[2]) if float(blow[2]) > 0.0 else anim.get_animation(clip).length) - skip
	var rate := clampf(length / maxf(duration, 0.05), 0.5, 4.5)
	if spinning:
		rate = length / (2.0 * float(powers[step]["beat"]))
	elif clip == "GunSpin":       # duas voltas durante o poder
		rate = length * 2.0 / duration
	_action_rate = rate
	_warp_contact = -1.0
	if kind == "attack" or kind == "cast" or kind == "shoot":
		var ratios: Array = CONTACT_RATIO.get("dual" if is_dual() else _class_id, [])
		if not ratios.is_empty():
			_warp_contact = float(ratios[step % ratios.size()]) if blow.is_empty() else float(blow[3])
	elif kind == "power" and step >= 0 and step < powers.size() and not spinning:
		_warp_contact = clampf(float(powers[step]["delay"]) / maxf(float(powers[step]["cast"]), 0.05), 0.1, 0.8)
	if _warp_contact > 0.0:
		_warp_means()
	# as armas de mão só usam os braços: as pernas seguem o passo, parado ou andando
	if clip in GUN_ARMS and _upper != null and not fallen and not airborne:
		_warp_contact = -1.0
		_start_split(clip, rate, skip)
		_action_left = duration
		return
	if kind in SPLIT_KINDS and ground_speed >= SPLIT_MIN_SPEED and _upper != null and not fallen and not airborne:
		_start_split(clip, rate, skip)
		_action_left = duration
		return
	_current = ""
	_play(clip, 0.06, rate)
	anim.seek(skip, true)
	_action_left = duration


## Velocidade relativa do clipe no instante `done` (0..1) da ação.
func _warp(done: float) -> float:
	var c := _warp_contact
	if done < c:
		var x := clampf(done / c, 0.0, 1.0)
		return (WARP_WIND + (WARP_WHIP - WARP_WIND) * smoothstep(0.3, 1.0, x)) / _warp_mean_a
	var y := clampf((done - c) / maxf(1.0 - c, 0.01), 0.0, 1.0)
	return (WARP_HOLD + (WARP_RECOVER - WARP_HOLD) * smoothstep(0.2, 0.8, y)) / _warp_mean_b


func _warp_means() -> void:
	var a := 0.0
	var b := 0.0
	for i in 24:
		var x := (float(i) + 0.5) / 24.0
		a += WARP_WIND + (WARP_WHIP - WARP_WIND) * smoothstep(0.3, 1.0, x)
		b += WARP_HOLD + (WARP_RECOVER - WARP_HOLD) * smoothstep(0.2, 0.8, x)
	_warp_mean_a = a / 24.0
	_warp_mean_b = b / 24.0


## Segundo player só para o tronco; os clipes filtrados são criados na primeira vez que servem.
func _make_upper_player() -> void:
	if anim == null:
		return
	_upper = AnimationPlayer.new()
	_upper.name = "TroncoAnim"
	anim.get_parent().add_child(_upper)
	_upper.root_node = _upper.get_path_to(anim.get_node(anim.root_node))
	_upper.add_animation_library("split", AnimationLibrary.new())
	if not anim.has_animation_library("split"):
		anim.add_animation_library("split", AnimationLibrary.new())


func _is_lower_track(path: String) -> bool:
	var bone := path.get_slice(":", path.get_slice_count(":") - 1)
	for prefix: String in LOWER_BONES:
		if bone.begins_with(prefix):
			return true
	return false


## Cópia do clipe só com os ossos de cima (upper) ou só com os de baixo.
func _filtered(clip: String, upper: bool) -> String:
	var key := "%s@%s" % [clip, "U" if upper else "L"]
	var player := _upper if upper else anim
	var lib := player.get_animation_library("split")
	if not lib.has_animation(key):
		var copy := anim.get_animation(clip).duplicate() as Animation
		for i in range(copy.get_track_count() - 1, -1, -1):
			var lower := _is_lower_track(str(copy.track_get_path(i)))
			if lower == upper:
				copy.remove_track(i)
		lib.add_animation(key, copy)
	return "split/" + key


func _start_split(clip: String, rate: float, skip: float) -> void:
	_split = true
	_current = clip      # as tabelas de pose do arco e do cajado usam o nome do golpe
	_upper_speed = rate
	_upper.play(_filtered(clip, true), 0.06)
	_upper.speed_scale = rate
	_upper.seek(skip, true)


func _end_split() -> void:
	if not _split:
		return
	_split = false
	_upper.stop()
	_current = ""


func _loco_name() -> String:
	var cur := anim.current_animation
	if cur.begins_with("split/"):
		return cur.trim_prefix("split/").get_slice("@", 0)
	return cur


## Parado, andando ou correndo. Durante um golpe andando toca a cópia só das pernas, no mesmo
## ponto do ciclo (os pés não dão um salto na troca).
func _play_loco(clip: String, blend: float, speed: float) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	var want := _filtered(clip, false) if _split else clip
	var now := anim.current_animation
	if now != want:
		var same_cycle := _loco_name() == clip and anim.is_playing()
		var at := anim.current_animation_position
		var previous := _loco_name()
		var moving_pair := previous in ["Walk", "Run", "GuardWalk", "GuardRun", "BowWalk", "BowRun"] and clip in ["Walk", "Run", "GuardWalk", "GuardRun", "BowWalk", "BowRun"]
		var phase := at / maxf(anim.get_animation(now).length, 0.01) if moving_pair and anim.has_animation(now) else 0.0
		anim.play(want, 0.0 if same_cycle else blend)
		if same_cycle:
			anim.seek(at, true)
		elif moving_pair:
			anim.seek(fposmod(phase, 1.0) * anim.get_animation(want).length, true)
	if not _split and _current != clip:
		_current = clip
	anim.speed_scale = speed


func _start_dodge(kind: String, duration: float) -> void:
	_hold_tool("", 0.0)
	_dodge = kind
	_dodge_t = 0.0
	_dodge_len = maxf(duration, 0.1)
	_action_left = _dodge_len
	_current = ""
	_dodge_clip = false
	if kind == "dodge_blink":
		_release = -1.0
		if in_world and _belongs_to_player():
			HeroGhost.leave(self, Color(_power_look()[0], 1.0), 0.55, 0.05)      # fica onde ele estava
	else:
		ghosts(_dodge_len * 0.8, 0.03)
	# O Guardião rola com o mesmo clipe de corpo; antes era só a corrida inclinada.
	if (kind == "dodge_roll" and _class_id == "ranger" or kind == "dodge_dash" and _class_id == "guardian") \
			and anim != null and anim.has_animation("BowRoll"):
		_dodge_clip = true
		var length := anim.get_animation("BowRoll").length
		_play("BowRoll", 0.05, clampf(length / _dodge_len, 0.5, 3.0))
		anim.seek(0.0, true)
	elif kind == "dodge_roll" and anim != null and anim.has_animation("Crouch"):
		anim.play("Crouch", 0.05, 0.0)     # encolhido enquanto gira
		anim.seek(anim.get_animation("Crouch").length * 0.5, true)
	else:
		_play("Run", 0.05, 1.8)


func _update_dodge(delta: float) -> void:
	if _dodge.is_empty() or model == null:
		return
	_dodge_t += delta
	var t := clampf(_dodge_t / _dodge_len, 0.0, 1.0)
	if t >= 1.0:
		_end_dodge()
		return
	if _dodge_clip:
		return
	var size := float(appearance.get("height", 1.0))
	var angle := -TAU * smoothstep(0.0, 1.0, t) if _dodge == "dodge_roll" else -deg_to_rad(DASH_LEAN) * sin(PI * t)
	var pivot := Vector3(0, ROLL_PIVOT * size, 0)
	var turn := Basis(Vector3.RIGHT, angle)    # negativo = cabeça para a frente (-Z)
	var squash := 1.0 - (0.7 * sin(PI * t) if _dodge == "dodge_blink" else 0.0)
	model.transform = Transform3D(turn * Basis(Vector3.UP, PI).scaled(Vector3(squash, 1.0, squash) * size),
			pivot - turn * pivot)


func _end_dodge() -> void:
	if _dodge.is_empty() or model == null:
		return
	_dodge = ""
	_action_left = 0.0
	_current = ""
	model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * float(appearance.get("height", 1.0))), Vector3.ZERO)


## Monta ou desce: guarda as armas e liga a pose sentada (rider_pose.gd).
func set_riding(value: bool) -> void:
	riding = value
	if _was_riding == value or model == null:
		return
	_was_riding = value
	_end_split()
	_end_dodge()
	_hold_tool("", 0.0)
	_action_left = 0.0
	if _rider == null:
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		_rider = preload("res://scripts/player/rider_pose.gd").new()
		_rider.name = "Montado"
		found[0].add_child(_rider)
	_rider.get_parent().move_child(_rider, -1)
	_rider.set("weight", 1.0 if value else 0.0)
	_rider.set("haste", 0.0)
	_rider.set("bank", 0.0)
	_rider.set("surge", 0.0)
	_update_gear()
	if _xray != null:      # a própria montaria não conta como algo tampando o herói
		_xray.set_shader_parameter("occluder_gap", 2.8 if value else 0.45)


func hips_height() -> float:
	if model == null:
		return 0.9
	if not is_instance_valid(_skeleton):
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return 0.9
		_skeleton = found[0]
	return _skeleton.get_bone_global_rest(_skeleton.find_bone("hips")).origin.y * model.scale.y


func parry(seconds: float) -> void:
	_parry_length = maxf(seconds, 0.05)
	_parry_left = _parry_length


func hit_stop(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


func flash(color := Color(1, 0.25, 0.2), strength := 1.0) -> void:
	_flash_color = color
	_flash = strength


# O herói criado ainda não tem equipamento de classe nem armaduras próprias.
func set_armor_tier(_tier: int) -> void:
	pass


func set_equipment(_equipment: Dictionary) -> void:
	pass


func set_class_gear_enabled(enabled: bool) -> void:
	_gear_enabled = enabled
	_update_gear()


var _enchant_id := ""
var _enchant_aura: Node3D
var _weapon_skin := ""      # modelo da arma vestida ("" = a arma da classe)
var _rig := {}              # GameData.WEAPON_RIG dessa arma
var _staff_bottom := STAFF_BOTTOM
var _staff_crystal := Vector3(0.0, STAFF_CRYSTAL, 0.0)


## Arma vestida no inventário: troca o modelo que o herói segura (só se for da classe dele).
var _shield_skin := ""      # modelo do escudo vestido ("" = o escudo da classe)


## Escudo vestido no inventário: troca o modelo do braço esquerdo (Guardião).
func set_shield_skin(item_id: String) -> void:
	var skin := GameData.weapon_skin(item_id)
	var blade := GameData.is_offhand(item_id)
	if skin == _shield_skin and blade == _offhand:
		return
	_shield_skin = skin
	_offhand = blade
	_gear_class = ""
	_update_gear()


# --- Duas espadas ----------------------------------------------------------------

var _offhand := false       # há uma espada na vaga do escudo
var _rhythm := 0
var rhythm_spent := 0       # Ritmo gasto pelo último poder: alonga o Ciclone
var _thrown := 0            # arremessos em voo


func is_dual() -> bool:
	return _offhand and _class_id == "guardian"


func set_rhythm(points: int, spent: int) -> void:
	_rhythm = points
	if spent >= 0:
		rhythm_spent = spent


func offhand_model() -> String:
	return SWORD_PATH if _shield_skin.is_empty() else "res://assets/weapons/%s.glb" % _shield_skin


func throw_offhand(seconds: float) -> void:
	var blade := _gear_items.get("sword2") as Node3D
	if blade == null or not is_inside_tree():
		return
	_thrown += 1
	blade.visible = false
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		_thrown -= 1
		var back := _gear_items.get("sword2") as Node3D
		if _thrown <= 0 and is_instance_valid(back):
			back.visible = true)


## Espada da esquerda: o mesmo punho e a mesma lâmina da direita, espelhados.
func _build_offhand(skeleton: Skeleton3D, basis: Basis) -> void:
	var flip := Basis.from_scale(Vector3(-1, 1, 1))
	var grip_at := flip * SWORD_GRIP_AT
	var left := flip * basis * flip
	_attach(skeleton, "hand.l", offhand_model(), "sword2",
			skeleton.get_bone_global_rest(skeleton.find_bone("hand.l")) * Transform3D(left, grip_at - left * Vector3(0, SWORD_GRIP_Y, 0)))
	var grip := HandGrip.new()
	for finger: String in ["thumb", "index", "middle", "ring", "pinky"]:
		var bone := skeleton.find_bone(finger + ".01.l")
		if bone >= 0:
			grip.fingers.append(bone)
	_add_fist(skeleton, "hand.l", true)
	grip.hand = skeleton.find_bone("hand.l")
	var tilt := deg_to_rad(SWORD_TILT)
	grip.tip = grip_at + Vector3(cos(tilt), sin(tilt), 0.0) * (SWORD_GRIP_Y + 0.5) * SWORD_SCALE
	skeleton.add_child(grip)
	_gear.append(grip)
	if _gear_items.has("sword") and _gear_items.has("sword2"):
		var apart := BladeApart.new()      # por último: depois das duas empunhaduras
		apart.hands = [skeleton.find_bone("hand.r"), grip.hand]
		apart.blades = [BladeApart.blade_of(_gear_items["sword"]), BladeApart.blade_of(_gear_items["sword2"])]
		skeleton.add_child(apart)
		_gear.append(apart)


## Estilo do herói (GameData.CLASS_STYLES): poderes e cor da luz do cajado.
var _style := ""


func set_style(style: String) -> void:
	if style == _style:
		return
	_style = style
	if _crystal_light != null:
		_crystal_light.light_color = _staff_light()


func _staff_light() -> Color:
	return GameData.STYLE_INFO[_style]["color"] if _style in ["fire", "thunder"] else _rig.get("light", Color("#7fd4ff"))


func set_weapon_skin(item_id: String) -> void:
	var skin := GameData.weapon_skin(item_id)
	if not skin.is_empty() and not GameData.weapon_usable(item_id, _class_id):
		skin = ""
	if skin == _weapon_skin:
		return
	_weapon_skin = skin
	_rig = GameData.WEAPON_RIG.get(skin, {})
	_staff_bottom = float(_rig.get("bottom", STAFF_BOTTOM))
	_staff_crystal = _rig.get("crystal", Vector3(0.0, STAFF_CRYSTAL, 0.0))
	_gear_class = ""        # remonta tudo no próximo _update_gear
	_update_gear()


func _skin_path(default_path: String) -> String:
	return default_path if _weapon_skin.is_empty() else "res://assets/weapons/%s.glb" % _weapon_skin


func set_weapon_enchant(enchant_id: String) -> void:
	if _enchant_id == enchant_id and is_instance_valid(_enchant_aura):
		return
	_enchant_id = enchant_id
	_apply_weapon_enchant()


func _apply_weapon_enchant() -> void:
	if is_instance_valid(_enchant_aura):
		_enchant_aura.queue_free()
		_enchant_aura = null
	if _enchant_id.is_empty() or not GameData.ENCHANTS.has(_enchant_id):
		return
	var weapon: Node3D = null
	var offset := Vector3.ZERO
	var radius := 0.22
	if _gear_items.has("sword") and is_instance_valid(_gear_items["sword"]):
		weapon = _gear_items["sword"] as Node3D
		offset = _rig.get("aura", Vector3(0.0, 0.72, 0.0))
		radius = float(_rig.get("radius", 0.22))
	elif _gear_items.has("staff") and is_instance_valid(_gear_items["staff"]):
		weapon = _gear_items["staff"] as Node3D
		offset = _staff_crystal
		radius = 0.26
	elif _gear_items.has("bow") and is_instance_valid(_gear_items["bow"]):
		weapon = _gear_items["bow"] as Node3D
		offset = Vector3(0.0, 0.0, 0.0)
		radius = 0.24
	elif _gear_items.has("claw") and is_instance_valid(_gear_items["claw"]):
		weapon = _gear_items["claw"] as Node3D
		offset = _claw_tip() * 0.6
		radius = 0.17
	if weapon == null:
		return
	var color: Color = GameData.ENCHANTS[_enchant_id]["color"]
	var aura := Node3D.new()
	aura.name = "EnchantAura"
	aura.position = offset
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.4
	light.omni_range = 2.4
	aura.add_child(light)
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	orb.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	orb.material_override = mat
	aura.add_child(orb)
	weapon.add_child(aura)
	_enchant_aura = aura


func _update_gear() -> void:
	if model == null:
		return
	var wanted := _gear_enabled and _class_id in GEAR_CLASSES and not swimming and not riding
	if wanted and _gear_class != _class_id:
		_clear_gear()
		_gear_class = _class_id
		match _class_id:
			"guardian":
				_build_guardian_gear()
			"ranger":
				_build_ranger_gear()
			"druid":
				_build_claws()
			_:
				_build_arcanist_gear()
	for node: Node3D in _gear:
		node.visible = wanted
		if node is SkeletonModifier3D:
			(node as SkeletonModifier3D).active = wanted
	_hide_sculpted_hands()
	_apply_weapon_enchant()


## Onde há punho fechado, a mão da escultura sai da malha, num corte reto no pulso (as
## duas juntas deixavam a arma na ponta dos dedos).
func _hide_sculpted_hands() -> void:
	var mask := 0
	for node: Node3D in _gear:
		if node is BoneAttachment3D and node.visible and node.has_meta("fist"):
			mask |= int(node.get_meta("fist"))
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	for mi in _meshes:
		if mi.name != "Body" and not str(mi.name).begins_with("gloves__"):
			continue                      # a manopla também perde a mão: o punho fica no lugar
		if mi.mesh == null:
			continue
		if not mi.has_meta("full_mesh"):
			mi.set_meta("full_mesh", mi.mesh)
		var full := mi.get_meta("full_mesh") as ArrayMesh
		var wanted := full if mask == 0 else _without_hands(full, found[0], mask)
		if mi.mesh == wanted:
			continue
		var shapes: Array[float] = []
		for i in full.get_blend_shape_count():
			shapes.append(mi.get_blend_shape_value(i))
		var mats: Array[Material] = []
		for i in full.get_surface_count():
			mats.append(mi.get_surface_override_material(i))
		mi.mesh = wanted
		for i in shapes.size():
			mi.set_blend_shape_value(i, shapes[i])
		for i in mats.size():
			mi.set_surface_override_material(i, mats[i])


## Cópia da malha (corpo ou luva) sem os triângulos além do pulso (1 = mão direita, 2 = esquerda), medidos
## na pose de descanso. Guardada: todos os heróis usam a mesma.
## Reduce palm and digit width gently, leaving the wrist and finger length intact.
## The same rest-space deformation is used by the body and equipped gauntlets.
static var _refined_hands: Dictionary = {}

static func _refine_hand_volume(source: ArrayMesh, skeleton: Skeleton3D) -> ArrayMesh:
	if source == null or skeleton == null:
		return source
	if _refined_hands.has(source):
		return _refined_hands[source]
	var rests: Array[Transform3D] = []
	for bone: String in ["hand.r", "hand.l"]:
		var index := skeleton.find_bone(bone)
		if index >= 0:
			rests.append(skeleton.get_bone_global_rest(index))
	var result := ArrayMesh.new()
	result.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(i))
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var inverses: Array[Transform3D] = []
		for rest in rests:
			inverses.append(rest.affine_inverse())
		for v in points.size():
			for i in rests.size():
				var p := inverses[i] * points[v]
				if p.y > 0.012 and p.length() < 0.205:
					var strength := smoothstep(0.012, 0.075, p.y)
					p.x *= 1.0 - 0.10 * strength
					p.z *= 1.0 - 0.12 * strength
					points[v] = rests[i] * p
					break
		arrays[Mesh.ARRAY_VERTEX] = points
		var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays, source.surface_get_blend_shape_arrays(s), {}, flags)
		result.surface_set_material(s, source.surface_get_material(s))
		result.surface_set_name(s, source.surface_get_name(s))
	_refined_hands[source] = result
	return result


## Guarda a pose de descanso em UV (x, y) e UV2 (z) das peças sem textura (pele, cabelo e pano da
## base), para a pintura do shader ficar presa ao corpo quando ele se mexe. Uma vez por malha.
const REST_PAINTED := ["Mat_Skin", "Mat_Hair", "Mat_Beard", "Mat_Cloth", "Mat_ClothTrim", "Mat_Pants", "Mat_PantsTrim", "Mat_Leather"]
static var _rested: Dictionary = {}

static func _with_rest(source: ArrayMesh) -> ArrayMesh:
	if source == null:
		return source
	if _rested.has(source):
		return _rested[source]
	var wanted := false
	for s in source.get_surface_count():
		wanted = wanted or _surface_kind(source, s) in REST_PAINTED
	if not wanted:
		return source
	var result := ArrayMesh.new()
	result.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(i))
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		if _surface_kind(source, s) in REST_PAINTED:
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var xy := PackedVector2Array()
			var z := PackedVector2Array()
			xy.resize(points.size())
			z.resize(points.size())
			for v in points.size():
				xy[v] = Vector2(points[v].x, points[v].y)
				z[v] = Vector2(points[v].z, 0.0)
			arrays[Mesh.ARRAY_TEX_UV] = xy
			arrays[Mesh.ARRAY_TEX_UV2] = z
		var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays, source.surface_get_blend_shape_arrays(s), {}, flags)
		result.surface_set_material(s, source.surface_get_material(s))
		result.surface_set_name(s, source.surface_get_name(s))
	_rested[source] = result
	_rested[result] = result
	return result


static func _surface_kind(mesh: ArrayMesh, surface: int) -> String:
	var material := mesh.surface_get_material(surface)
	return material.resource_name.trim_suffix("__toon") if material else ""

## O antebraço esculpido alarga nos últimos 13 cm, à espera da mão aberta; com o punho fechado
## isso virava um inchaço. Só na cópia sem mão: o que passa da elipse do pulso volta para ela.
## x é o do lado direito (espelhado no esquerdo); WRIST_TO = elipse em tools/blender/hero_grip_hand.py.
const WRIST_FROM := [Vector2(0.022, 0.041), Vector2(0.060, 0.053)]   # centro e raios em y = -0.16
const WRIST_TO := [Vector2(-0.004, 0.011), Vector2(0.048, 0.040)]    # em y = -0.01

static func _slim_wrists(points: PackedVector3Array, normals: PackedVector3Array, forearms: PackedInt32Array, wrists: Array) -> void:
	for v in forearms:
		for wrist: Array in wrists:
			var to: Transform3D = wrist[0]
			var p := to * points[v]
			if p.y < -0.16 or p.length() > 0.24:
				continue
			var side: float = wrist[1]
			var t := clampf((p.y + 0.16) / 0.15, 0.0, 1.0)
			var middle: Vector2 = (WRIST_FROM[0] as Vector2).lerp(WRIST_TO[0], t)
			var radii: Vector2 = (WRIST_FROM[1] as Vector2).lerp(WRIST_TO[1], smoothstep(0.0, 0.45, t))
			var d := (Vector2(p.x * side, p.z) - middle) / radii
			var far := d.length()
			if far <= 1.0:
				continue
			var fixed := middle + d / far * radii
			points[v] = to.affine_inverse() * Vector3(fixed.x * side, p.y, fixed.y)
			var out := Vector3(d.x / radii.x * side, 0.0, d.y / radii.y).normalized()
			var smooth_n := (to.basis.inverse() * out).normalized()
			normals[v] = normals[v].lerp(smooth_n, smoothstep(1.0, 1.12, far)).normalized()
			break


static func _without_hands(full: ArrayMesh, skeleton: Skeleton3D, mask: int) -> ArrayMesh:
	var key := "%d:%d" % [full.get_instance_id(), mask]
	if _handless.has(key):
		return _handless[key]
	var wrists: Array[Transform3D] = []
	for side: Array in [[1, "hand.r"], [2, "hand.l"]]:
		if mask & int(side[0]):
			wrists.append(skeleton.get_bone_global_rest(skeleton.find_bone(side[1])).affine_inverse())
	var slim: Array = []
	for i in wrists.size():
		slim.append([wrists[i], -1.0 if mask == 2 or i == 1 else 1.0])
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = full.blend_shape_mode
	for i in full.get_blend_shape_count():
		mesh.add_blend_shape(full.get_blend_shape_name(i))
	for surface in full.get_surface_count():
		var arrays := full.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var gone := PackedByteArray()
		gone.resize(points.size())
		for v in points.size():
			for wrist in wrists:
				var p := wrist * points[v]     # +Y = dedos
				if p.y > WRIST_CUT and p.length() < 0.2:
					gone[v] = 1
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			if gone[indices[t]] + gone[indices[t + 1]] + gone[indices[t + 2]] == 0:
				for k in 3:
					kept.append(indices[t + k])
		if kept.is_empty():
			kept = PackedInt32Array([0, 0, 0])     # superfície inteira na mão: nada a desenhar
		arrays[Mesh.ARRAY_INDEX] = kept
		var flags := full.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var shapes: Array = full.surface_get_blend_shape_arrays(surface)
		if _surface_kind(full, surface) == "Mat_Skin" and arrays[Mesh.ARRAY_COLOR] != null:
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var forearms := PackedInt32Array()
			for v in points.size():
				var c := colors[v]
				if c.g > 0.5 and c.b > 0.5 and c.a < 0.5 and not gone[v]:   # regiões 6 e 7: antebraço e mão
					for wrist in wrists:
						if (wrist * points[v]).length() < 0.27:
							forearms.append(v)
							break
			_slim_wrists(points, normals, forearms, slim)
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_NORMAL] = normals
			if full.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:   # formas guardam a posição inteira
				for shape: Array in shapes:
					var place: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
					var turn: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
					_slim_wrists(place, turn, forearms, slim)
					shape[Mesh.ARRAY_VERTEX] = place
					shape[Mesh.ARRAY_NORMAL] = turn
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, flags)
		mesh.surface_set_material(surface, full.surface_get_material(surface))
	_handless[key] = mesh
	return mesh


func _clear_gear() -> void:
	for mi in _fist_meshes:
		_meshes.erase(mi)
	for node: Node3D in _gear:
		node.queue_free()
	_fist_meshes.clear()
	_gear.clear()
	_gear_items.clear()
	_grip = null
	_bow = null
	_shield_arm = null
	_crystal_light = null
	_gear_class = ""


## Cajado em pé na mão direita (+Y do modelo = lado do polegar), com luz no cristal.
func _build_arcanist_gear() -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found[0]
	for bone: String in ["hand.r", "lowerarm.r", "upperarm.r"]:
		if skeleton.find_bone(bone) < 0:
			push_warning("Herói sem o osso %s: sem cajado" % bone)
			return
	var basis := Basis(Vector3.BACK, Vector3.LEFT, Vector3.DOWN)
	var hand := skeleton.get_bone_global_rest(skeleton.find_bone("hand.r"))
	_attach(skeleton, "hand.r", _skin_path(STAFF_PATH), "staff", hand * Transform3D(basis, SWORD_GRIP_AT))
	_close_grip(skeleton)
	_grip.staff = true
	_grip.upper = skeleton.find_bone("upperarm.r")
	_grip.lower = skeleton.find_bone("lowerarm.r")
	_grip.tip = SWORD_GRIP_AT + Vector3(_staff_bottom, 0.0, 0.0)
	var staff := _gear_items.get("staff") as Node3D
	if staff != null:
		_crystal_light = OmniLight3D.new()
		_crystal_light.position = _staff_crystal
		_crystal_light.light_color = _staff_light()
		_crystal_light.omni_range = 1.8
		_crystal_light.light_energy = 0.5
		staff.add_child(_crystal_light)


## Arco na mão esquerda, com o punho fechado (o punho direito espelhado).
func _build_ranger_gear() -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found[0]
	for bone: String in ["hand.l", "lowerarm.l", "hand.r"]:
		if skeleton.find_bone(bone) < 0:
			push_warning("Herói sem o osso %s: sem arco" % bone)
			return
	if has_sidearms():
		_build_sidearms(skeleton)
		return
	var hand := skeleton.get_bone_global_rest(skeleton.find_bone("hand.l"))
	_attach(skeleton, "hand.l", _skin_path(BOW_PATH), "bow", hand * BowGrip.HOLD)
	var bow := _gear_items.get("bow") as Node3D
	if bow == null:
		return
	_bow = BowGrip.new()
	_bow.apply_rig(_rig)
	for finger: String in ["thumb", "index", "middle", "ring", "pinky"]:
		var bone := skeleton.find_bone(finger + ".01.l")
		if bone >= 0:
			_bow.fingers.append(bone)
	_add_fist(skeleton, "hand.l", true)
	_bow.hand = skeleton.find_bone("hand.l")
	_bow.lower = skeleton.find_bone("lowerarm.l")
	_bow.draw_hand = skeleton.find_bone("hand.r")
	skeleton.add_child(_bow)
	_bow.setup(bow)
	_gear.append(_bow)


## Garras: uma em cada mão ("claw" na direita, "claw2" na esquerda, espelhada como o punho).
func has_claws() -> bool:
	return _class_id == "druid"


func _build_claws() -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found[0]
	for left: bool in [false, true]:
		var side := -1.0 if left else 1.0
		var bone := "hand.l" if left else "hand.r"
		if skeleton.find_bone(bone) < 0:
			push_warning("Herói sem o osso %s: sem garra" % bone)
			continue
		var basis := Basis(Vector3.UP, Vector3.LEFT * side, Vector3.BACK)
		var at := Vector3(SWORD_GRIP_AT.x * side, SWORD_GRIP_AT.y, SWORD_GRIP_AT.z)
		_attach(skeleton, bone, _skin_path(CLAWS_PATH), "claw2" if left else "claw",
				skeleton.get_bone_global_rest(skeleton.find_bone(bone)) * Transform3D(basis, at))
		var grip := HandGrip.new()
		for finger: String in ["thumb", "index", "middle", "ring", "pinky"]:
			var index := skeleton.find_bone(finger + (".01.l" if left else ".01.r"))
			if index >= 0:
				grip.fingers.append(index)
		_add_fist(skeleton, bone, left)
		grip.hand = skeleton.find_bone(bone)
		grip.tip = at + basis * _claw_tip()
		for x: float in [0.10, 0.18, 0.26, 0.34]:
			for y: float in [-0.055, 0.0, 0.06]:
				grip.blades.append(at + basis * Vector3(x, y, 0.07 - maxf(x - 0.18, 0.0) * 0.5))
		for limb: Array in [["upperleg.r", "lowerleg.r", 0.09], ["lowerleg.r", "foot.r", 0.06], ["upperleg.l", "lowerleg.l", 0.09], ["lowerleg.l", "foot.l", 0.06]]:
			var from := skeleton.find_bone(limb[0])
			var to := skeleton.find_bone(limb[1])
			if from >= 0 and to >= 0:
				grip.legs.append([from, to, limb[2]])
		skeleton.add_child(grip)
		_gear.append(grip)


func _claw_tip() -> Vector3:
	return _rig.get("tip", CLAWS_TIP)


## Garruchas e minibestas: uma em cada mão ("gun" na direita, "gun2" na esquerda).
func has_sidearms() -> bool:
	return bool(_rig.get("sidearm", false))


## Ponta do cano no mundo (Vector3.INF se a arma não estiver na mão).
func muzzle(left: bool) -> Vector3:
	var gun := _gear_items.get("gun2" if left else "gun") as Node3D
	if gun == null or not gun.is_inside_tree():
		return Vector3.INF
	return gun.global_transform * (_rig.get("muzzle", Vector3.ZERO) as Vector3)


## O cano segue o antebraço (+Y da mão = dedos) e o alto da arma fica do lado do polegar.
func _build_sidearms(skeleton: Skeleton3D) -> void:
	for left: bool in [false, true]:
		var side := -1.0 if left else 1.0
		var bone := "hand.l" if left else "hand.r"
		var basis := Basis(Vector3.UP, Vector3.LEFT * side, Vector3.BACK * side).scaled_local(Vector3.ONE * SIDEARM_SCALE)
		var at := Vector3(SWORD_GRIP_AT.x * side, SWORD_GRIP_AT.y, SWORD_GRIP_AT.z)
		_attach(skeleton, bone, _skin_path(""), "gun2" if left else "gun",
				skeleton.get_bone_global_rest(skeleton.find_bone(bone)) * Transform3D(basis, at))
		var grip := HandGrip.new()
		for finger: String in ["thumb", "index", "middle", "ring", "pinky"]:
			var index := skeleton.find_bone(finger + (".01.l" if left else ".01.r"))
			if index >= 0:
				grip.fingers.append(index)
		_add_fist(skeleton, bone, left)
		grip.hand = skeleton.find_bone(bone)
		grip.tip = at + basis * (_rig["muzzle"] as Vector3)
		skeleton.add_child(grip)
		_gear.append(grip)


## Pose do arco na animação atual; a corda é puxada até a flecha sair.
func _update_bow() -> void:
	if _bow == null:
		return
	var pose: Array = BOW_POSES.get(_current, [0.12, 0.5])
	_bow.cant = float(pose[0])
	_bow.lean = float(pose[1])
	var done := 1.0 - _action_left / maxf(_action_length, 0.01)
	_bow.aiming = _action_left > 0.0 and _current in ["BowShot", "BowDraw"]
	_bow.pulling = _action_left > 0.0 and ((_current == "BowShot" and done < 0.23)
			or (_current == "BowDraw" and done > (0.2 if _string_free < 0.0 else 0.05) and (_string_free < 0.0 or done < _string_free)))


## Punho fechado no lugar da mão esculpida; do lado esquerdo, o direito espelhado.
func _add_fist(skeleton: Skeleton3D, bone: String, mirrored: bool) -> void:
	var packed := load(GRIP_HAND_PATH) as PackedScene
	if packed == null:
		push_warning("Punho não encontrado: " + GRIP_HAND_PATH)
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	holder.set_meta("fist", 2 if mirrored else 1)
	skeleton.add_child(holder)
	var fist := packed.instantiate() as Node3D
	if mirrored:
		fist.scale = Vector3(-1, 1, 1)
	holder.add_child(fist)
	_gear.append(holder)
	for mi: MeshInstance3D in fist.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)     # pega a cor de pele escolhida, como o resto do corpo
		_fist_meshes.append(mi)
	_apply_materials()


## Posição do braço e do cajado para a animação atual, e a faísca no cristal ao lançar.
func _update_staff(delta: float) -> void:
	if _crystal_light != null:
		_crystal_light.light_energy = move_toward(_crystal_light.light_energy, 0.5, delta * 6.0)
	if has_claws() and _cast_spark > 0.0:
		_cast_spark -= delta
		if _cast_spark <= 0.0 and in_world:
			for key: String in ["claw", "claw2"]:
				var claw := _gear_items.get(key) as Node3D
				if claw != null and claw.is_visible_in_tree():
					PixelFx.emit(get_tree().current_scene, claw.global_transform * _claw_tip(), "thorn_hit")
	if _grip == null or not _grip.staff:
		return
	var pose: Array = STAFF_POSES.get(_current, [0.0, 0.6, 0.2])
	_grip.hold = move_toward(_grip.hold, float(pose[0]), delta * 6.0)
	_grip.upright = move_toward(_grip.upright, float(pose[1]), delta * 8.0)
	_grip.lean = move_toward(_grip.lean, float(pose[2]), delta * 8.0)
	if _cast_spark > 0.0:
		_cast_spark -= delta
		var staff := _gear_items.get("staff") as Node3D
		if _cast_spark <= 0.0 and staff != null and staff.is_visible_in_tree():
			if _crystal_light != null:
				_crystal_light.light_energy = 3.0
			if in_world:
				PixelFx.emit(get_tree().current_scene, staff.global_transform * _staff_crystal, {"fire": "fire_spark", "thunder": "thunder_spark", "grove": "thorn_hit"}.get(_style, "cast_spark"))


## As posições são calculadas no esqueleto em descanso: a espada no espaço da mão,
## o escudo a partir do antebraço.
func _build_guardian_gear() -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found[0]
	var rest := func(bone: String) -> Vector3:
		return skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin
	for bone: String in ["hand.r", "lowerarm.l", "hand.l"]:
		if skeleton.find_bone(bone) < 0:
			push_warning("Herói sem o osso %s: sem espada e escudo" % bone)
			return
	# Espada: cabo atravessando o punho, lâmina saindo pelo lado do polegar, fio
	# na direção dos nós dos dedos.
	var tilt := deg_to_rad(SWORD_TILT)
	var y_axis := Vector3(cos(tilt), -sin(tilt), 0.0)   # pomo do lado do mindinho
	var z_axis := Vector3.BACK
	var basis := Basis(y_axis.cross(z_axis), y_axis, z_axis).scaled_local(Vector3.ONE * SWORD_SCALE)
	var hand := skeleton.get_bone_global_rest(skeleton.find_bone("hand.r"))
	_attach(skeleton, "hand.r", _skin_path(SWORD_PATH), "sword",
			hand * Transform3D(basis, SWORD_GRIP_AT - basis * Vector3(0, SWORD_GRIP_Y, 0)))
	_close_grip(skeleton)
	if _offhand:
		_build_offhand(skeleton, basis)
		return
	# Escudo: por fora do antebraço esquerdo, face para fora.
	var elbow: Vector3 = rest.call("lowerarm.l")
	var wrist: Vector3 = rest.call("hand.l")
	var up := (elbow - wrist).normalized()
	var turn := deg_to_rad(SHIELD_TURN)
	var facing := Vector3(cos(turn), 0.0, sin(turn))    # +X = lado de fora, +Z = frente
	var out := (facing - up * facing.dot(up)).normalized()
	var sbasis := Basis(up.cross(out), up, out).scaled_local(Vector3.ONE * SHIELD_SCALE)
	_attach(skeleton, "lowerarm.l", SHIELD_PATH if _shield_skin.is_empty() else "res://assets/weapons/%s.glb" % _shield_skin, "shield", Transform3D(sbasis, elbow.lerp(wrist, 0.65) + out * SHIELD_OUT))
	_shield_arm = ShieldArm.new()
	_shield_arm.upper = skeleton.find_bone("upperarm.l")
	_shield_arm.lower = skeleton.find_bone("lowerarm.l")
	_shield_arm.hand = skeleton.find_bone("hand.l")
	_shield_arm.face = skeleton.get_bone_global_rest(_shield_arm.lower).basis.inverse() * out
	skeleton.add_child(_shield_arm)
	_gear.append(_shield_arm)


## Troca a mão direita pelo punho fechado e segura a lâmina acima do chão (só com a espada).
func _close_grip(skeleton: Skeleton3D) -> void:
	# os dedos da escultura encolhem para dentro do punho novo
	var grip := HandGrip.new()
	_grip = grip
	for finger: String in ["thumb", "index", "middle", "ring", "pinky"]:
		var bone := skeleton.find_bone(finger + ".01.r")
		if bone >= 0:
			grip.fingers.append(bone)
	_add_fist(skeleton, "hand.r", false)
	grip.hand = skeleton.find_bone("hand.r")
	var tilt := deg_to_rad(SWORD_TILT)
	grip.tip = SWORD_GRIP_AT + Vector3(-cos(tilt), sin(tilt), 0.0) * (SWORD_GRIP_Y + 0.5) * SWORD_SCALE
	skeleton.add_child(grip)
	_gear.append(grip)


## Postura: as animações do Mixamo deixam o peito aberto e os ombros para trás. Por cima de
## qualquer clipe, curva a coluna um pouco para a frente e traz os ombros para a frente.
func _add_posture(root_node: Node) -> void:
	var found := root_node.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found[0]
	var posture := Posture.new()
	posture.name = "Postura"
	_posture = posture
	skeleton.add_child(posture)
	skeleton.move_child(posture, 0)    # antes das empunhaduras, que dependem do braço
	_head_lift = HeadLift.new()
	_head_lift.name = "HeadLift"
	# A camera isometrica fica acima do heroi; NPCs e previews mantem a pose anterior.
	if in_world and _belongs_to_player():
		_head_lift.lift_degrees = HeadLift.HERO_LIFT_DEGREES
	_head_lift.wanted = in_world and animate
	skeleton.add_child(_head_lift)
	skeleton.move_child(_head_lift, 1)
	_legs = LegPlant.new()
	_legs.name = "Pisada"
	skeleton.add_child(_legs)
	skeleton.move_child(_legs, 1)      # depois da postura
	_stance = HeroStance.new()
	_stance.name = "Porte"
	skeleton.add_child(_stance)
	skeleton.move_child(_stance, 2)    # os braços seguem as pernas já corrigidas
	_flow = HeroFlow.new()
	_flow.name = "Embalo"
	skeleton.add_child(_flow)
	skeleton.move_child(_flow, 3)
	if is_in_group("npc_bodies"):
		_legs.active = false
		_flow.active = false


## Peso do corpo e lado do passo; as pernas e o tronco leem daqui.
func _update_flow(delta: float) -> void:
	var full_body := _action_left > 0.0 and not _split
	var free := animate and not swimming and not riding and not fallen and _dodge.is_empty()
	_flow.weight = 0.0 if not free else 0.55 if full_body else (0.35 if airborne else (0.6 if _split else 1.0))
	var turn := _legs.get_skeleton().global_basis.orthonormalized() if is_inside_tree() else Basis.IDENTITY
	_flow.feel(ground_speed if free and not full_body else 0.0, move_forward, move_side, turn, free and not airborne and not full_body, delta)
	if _was_airborne and not airborne and free:
		_flow.land(_fall)
	_was_airborne = airborne
	_legs.way = _flow.way
	_legs.shift = _flow.shift
	_legs.dip = maxf(_flow.dip, 0.0)
	_stance.shift = _flow.shift.x


## Diz à pisada em que clipe as pernas estão e a que altura está o chão sob cada pé.
func _update_legs() -> void:
	_legs.clip = _loco_name()
	_legs.pace = ground_speed / maxf(model.scale.y, 0.1) * (-1.0 if _flow.back else 1.0)
	_legs.grounded = animate and not airborne and not swimming and not riding and not fallen and _dodge.is_empty() \
			and not (_action_left > 0.0 and not _split and _legs.clip in AIR_CLIPS) and _legs.clip != "Dance_Festa"
	if not (in_world and _legs.grounded and is_inside_tree()) or not _belongs_to_player():
		_legs.ground = [0.0, 0.0]
		return
	var space := get_world_3d().direct_space_state
	var at := _legs.get_skeleton().global_transform
	var base := global_position.y
	for i in 2:
		var foot := at * (_legs.feet[i] as Vector3)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(foot.x, base + 0.45, foot.z), Vector3(foot.x, base - 0.45, foot.z), 1)
		var hit := space.intersect_ray(ray)
		# sem chão por perto (beira de um degrau alto) o pé fica na altura do corpo
		_legs.ground[i] = (hit["position"].y - base) / maxf(model.scale.y, 0.1) if not hit.is_empty() and hit["normal"].y > 0.6 else 0.0


class Posture extends SkeletonModifier3D:
	const SPINE := 2.0       # graus de inclinação para a frente
	const CHEST := 3.0
	const SHOULDER := 9.0   # graus que cada ombro vem para a frente
	## As corridas do Mixamo dobram o tronco demais (42 graus com escudo, 65 com arco) e empinam
	## o quadril. Quantos graus cada parte volta para trás: [quadril, coluna, peito, pescoço, cabeça].
	const UPRIGHT := {
		"Run": [3.0, 5.0, 6.0, 6.0, 2.0],
		"GuardRun": [13.0, 31.0, 36.0, 31.0, 11.0],
		"BowRun": [13.0, 38.0, 54.0, 51.0, 20.0],
	}
	const ARMS_KEEP := 0.7      # quanto o braço fica onde o clipe o pôs em vez de subir com o peito
	const UPRIGHT_SPEED := 6.0  # a correção entra e sai junto com a mistura dos clipes
	var _back: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]

	## Num golpe andando só o quadril vem da corrida: o resto do corpo acompanha a volta dele.
	func follow(clip: String, split: bool, delta: float) -> void:
		var want: Array = UPRIGHT.get(clip, [0.0, 0.0, 0.0, 0.0, 0.0])
		var weight := 1.0 - exp(-UPRIGHT_SPEED * 2.0 * delta)
		for i in _back.size():
			_back[i] = lerpf(_back[i], float(want[0 if split else i]), weight)

	func _straighten(skeleton: Skeleton3D) -> void:
		if absf(_back[0]) + absf(_back[2]) < 0.05:
			return
		var legs := _bases(skeleton, ["upperleg.l", "upperleg.r"])
		var arms := _bases(skeleton, ["upperarm.l", "upperarm.r"])
		var done := 0.0
		for i in _back.size():
			_turn(skeleton, ["hips", "spine", "chest", "neck", "head"][i], Basis(Vector3.RIGHT, -deg_to_rad(_back[i] - done)))
			done = _back[i]
		for bone: int in legs:      # a passada continua a do clipe
			_aim(skeleton, bone, legs[bone])
		var extra := _back[2] - _back[0]
		if extra > 0.05:
			for bone: int in arms:
				_aim(skeleton, bone, Basis(Vector3.RIGHT, -deg_to_rad(_back[0] + extra * (1.0 - ARMS_KEEP))) * (arms[bone] as Basis))

	func _bases(skeleton: Skeleton3D, names: Array) -> Dictionary:
		var out := {}
		for bone_name: String in names:
			var bone := skeleton.find_bone(bone_name)
			if bone >= 0:
				out[bone] = skeleton.get_bone_global_pose(bone).basis
		return out

	func _aim(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
		skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * basis).get_rotation_quaternion())

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		_straighten(skeleton)
		_turn(skeleton, "spine", Basis(Vector3.RIGHT, deg_to_rad(SPINE)))
		_turn(skeleton, "chest", Basis(Vector3.RIGHT, deg_to_rad(CHEST)))
		# a cabeça não acompanha a curva: o olhar continua na linha do horizonte
		_turn(skeleton, "neck", Basis(Vector3.RIGHT, -deg_to_rad(CHEST)))
		_turn(skeleton, "head", Basis(Vector3.RIGHT, -deg_to_rad(SPINE)))
		# esquerda = +X, direita = -X, frente = +Z: a ponta do ombro gira para +Z
		_turn(skeleton, "shoulder.l", Basis(Vector3.UP, -deg_to_rad(SHOULDER)))
		_turn(skeleton, "shoulder.r", Basis(Vector3.UP, deg_to_rad(SHOULDER)))

	func _turn(skeleton: Skeleton3D, bone_name: String, turn: Basis) -> void:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			return
		var at := skeleton.get_bone_global_pose(bone)
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
		skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * turn * at.basis).get_rotation_quaternion())


class HandGrip extends SkeletonModifier3D:
	var fingers: Array[int] = []   # raízes dos dedos da escultura
	var hand := -1
	var tip := Vector3.ZERO  # ponta da lâmina, no espaço da mão
	const FLOOR := 0.03      # altura mínima da ponta (o esqueleto tem os pés em 0)
	var staff := false       # cajado: o braço e o punho o mantêm em pé
	var upper := -1
	var lower := -1
	var hold := 0.0          # quanto o braço fica na pose de segurar o cajado
	var upright := 0.0       # quanto o cajado é endireitado
	var lean := 0.0          # quanto o cristal inclina para a frente
	var legs: Array = []     # garras: [osso, osso seguinte, raio] que a lâmina não pode atravessar
	var blades: PackedVector3Array = []   # garras: pontos das lâminas, no espaço da mão

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		for bone in fingers:
			skeleton.set_bone_pose_scale(bone, Vector3.ONE * 0.01)
		if staff:
			_hold_staff(skeleton)
		if not legs.is_empty():
			_keep_off_legs(skeleton)
		_keep_above_ground(skeleton)

	## Braço dobrado com o cotovelo junto ao corpo (lado direito = -X, frente = +Z) e
	## cajado em pé; nos golpes o braço é o da animação e o cajado só se inclina.
	func _hold_staff(skeleton: Skeleton3D) -> void:
		if hold > 0.0:
			_point(skeleton, upper, lower, Vector3(-0.46, -0.89, 0.04), hold)
			_point(skeleton, lower, hand, Vector3(-0.36, -0.14, 0.92), hold)
		if upright <= 0.0:
			return
		var at := skeleton.get_bone_global_pose(hand)
		var up := Vector3(-0.13, 1.0, lean).normalized()
		var wanted := Basis(Quaternion((-at.basis.x).normalized(), up)) * at.basis.orthonormalized()
		if hold > 0.0:     # punho na linha do antebraço, polegar para cima
			var forearm := (at.origin - skeleton.get_bone_global_pose(lower).origin).normalized()
			var fingers_to := (forearm - up * forearm.dot(up)).normalized()
			var natural := Basis(-up, fingers_to, (-up).cross(fingers_to))
			wanted = Basis(wanted.get_rotation_quaternion().slerp(natural.get_rotation_quaternion(), hold))
		var now := at.basis.get_rotation_quaternion()
		_set_global(skeleton, hand, Basis(now.slerp(wanted.get_rotation_quaternion(), upright)))

	## Gira o osso para que o seguinte (end) fique na direção pedida.
	func _point(skeleton: Skeleton3D, bone: int, end: int, to: Vector3, weight: float) -> void:
		var at := skeleton.get_bone_global_pose(bone)
		var from := (skeleton.get_bone_global_pose(end).origin - at.origin).normalized()
		var turn := Quaternion.IDENTITY.slerp(Quaternion(from, to.normalized()), weight)
		_set_global(skeleton, bone, Basis(turn) * at.basis)

	func _set_global(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
		skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * basis).get_rotation_quaternion())

	## Alguns golpes baixam a mão rente à coxa: o punho abre só o quanto a lâmina entraria.
	func _keep_off_legs(skeleton: Skeleton3D) -> void:
		for turn in 8:
			var at := skeleton.get_bone_global_pose(hand)
			var deepest := 0.0
			var arm := Vector3.ZERO
			var out := Vector3.ZERO
			for leg: Array in legs:
				var a := skeleton.get_bone_global_pose(leg[0]).origin
				var b := skeleton.get_bone_global_pose(leg[1]).origin
				for point in blades:
					var blade := at * point
					var off := blade - Geometry3D.get_closest_point_to_segment(blade, a, b)
					var into := float(leg[2]) - off.length()
					if into > deepest and off.length() > 0.001:
						deepest = into
						arm = blade - at.origin
						out = off.normalized()
			var axis := arm.cross(out)
			if deepest <= 0.0 or axis.length() < 0.01:
				return
			var angle := minf(deepest / axis.length(), 0.5)
			_set_global(skeleton, hand, Basis(axis.normalized(), angle) * at.basis)

	## Nos golpes agachados a lâmina longa entraria no chão: o punho a levanta.
	func _keep_above_ground(skeleton: Skeleton3D) -> void:
		var at := skeleton.get_bone_global_pose(hand)
		var point := at * tip
		if point.y >= FLOOR:
			return
		var blade := point - at.origin
		var flat := Vector3(blade.x, 0.0, blade.z)
		if flat.length_squared() < 0.0001:
			flat = Vector3(at.basis.z.x, 0.0, at.basis.z.z)
		var rise := clampf(FLOOR - at.origin.y, -blade.length(), blade.length())
		var wanted := flat.normalized() * sqrt(maxf(blade.length_squared() - rise * rise, 0.0)) + Vector3.UP * rise
		var turned := Basis(Quaternion(blade.normalized(), wanted.normalized())) * at.basis
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(hand))
		skeleton.set_bone_pose_rotation(hand, (parent.basis.inverse() * turned).get_rotation_quaternion())


## Bloqueio: ergue o braço esquerdo e vira o escudo para a frente por cima de qualquer clipe.
class ShieldArm extends HandGrip:
	var weight := 0.0
	var thrust := 0.0          # empurrão da aparada
	var face := Vector3.RIGHT  # frente do escudo, no espaço do antebraço

	func _process_modification_with_delta(_delta: float) -> void:
		if weight <= 0.0:
			return
		var skeleton := get_skeleton()
		_point(skeleton, upper, lower, Vector3(0.05, -0.5 + 0.35 * thrust, 0.87), weight)
		_point(skeleton, lower, hand, Vector3(-0.85, -0.12 + 0.1 * thrust, 0.42 + 0.5 * thrust), weight)
		var at := skeleton.get_bone_global_pose(lower)
		var axis := (skeleton.get_bone_global_pose(hand).origin - at.origin).normalized()
		var now := at.basis.orthonormalized() * face
		now = (now - axis * now.dot(axis)).normalized()
		var front := (Vector3.BACK - axis * Vector3.BACK.dot(axis)).normalized()   # +Z = frente do modelo
		_set_global(skeleton, lower, Basis(axis, now.signed_angle_to(front, axis) * weight) * at.basis)


func _attach(skeleton: Skeleton3D, bone: String, path: String, key: String, at: Transform3D) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("Arma não encontrada: " + path)
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	skeleton.add_child(holder)
	var item := packed.instantiate() as Node3D
	item.transform = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).affine_inverse() * at
	holder.add_child(item)
	_gear_items[key] = item
	_gear.append(holder)
	# O modelo vem 100% metálico: sem reflexo de ambiente, o metal sai preto.
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			var mat := src.duplicate() as BaseMaterial3D
			mat.metallic = 0.15
			mat.metallic_texture = null
			mat.roughness = 0.55
			if key == "shield" and not _shield_skin.is_empty():   # escudos novos pintados por vértice
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = Color.WHITE
			mat.roughness_texture = null
			mat.emission_enabled = true          # um pouco da própria cor, como o cel do herói
			mat.emission_texture = mat.albedo_texture
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission = Color.WHITE
			mat.emission_energy_multiplier = 0.22
			if "Glow" in str(src.resource_name):     # armas novas: gemas, runas e veios acesos
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
				mat.emission = Color.BLACK       # soma só a textura: com branco a pedra estourava
				mat.emission_energy_multiplier = 1.1
			elif mat.albedo_texture == null and not mat.vertex_color_use_as_albedo:       # cajado: cor lisa; o cristal brilha
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
				mat.emission = mat.albedo_color
				mat.emission_energy_multiplier = 0.9 if "Crystal" in src.resource_name else 0.22
			if in_world and _xray_enabled:
				mat.next_pass = _xray_pass()   # aparecem com o herói atrás do cenário
			mi.set_surface_override_material(i, mat)
	AnimeInk.ink(item)


## A silhueta atrás dos galhos usa a cor do grupo, para cada jogador se achar.
func set_party_color(color: Color) -> void:
	var c := color.lerp(Color(1, 1, 1), 0.35)
	_xray_pass().set_shader_parameter("xray_color", Color(c, 0.6))
