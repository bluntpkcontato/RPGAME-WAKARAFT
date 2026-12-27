extends RefCounted

const USER_PRESETS_PATH := "user://character_presets.cfg"

const OPTIONS := {
	"race": {
		"human": "Humano / Human",
		"dwarf": "Anão / Dwarf",
		"elf": "Elfo / Elf",
		"orc": "Orc / Orc",
	},
	"body_type": {
		"male": "Masculino / Male",
		"female": "Feminino / Female",
	},
	"class": {
		"guardian": "Guardião / Guardian",
		"arcanist": "Arcanista / Arcanist",
		"ranger": "Patrulheiro / Ranger",
		"druid": "Druida / Druid",
		"necromancer": "Necromante / Necromancer",
	},
	"hair": {
		"short": "Curto / Short",
		"tied": "Preso / Tied",
		"long": "Longo / Long",
		"bald": "Careca / Bald",
	},
	"hair_color": {
		"chestnut": "Castanho / Chestnut",
		"black": "Preto / Black",
		"blonde": "Loiro / Blonde",
		"copper": "Ruivo / Copper",
		"silver": "Prateado / Silver",
		"azure": "Azul / Blue",
		"auburn": "Mogno / Auburn",
		"ash": "Cinza / Ash",
		"gold": "Dourado / Gold",
		"emerald": "Esmeralda / Emerald",
		"crimson": "Carmesim / Crimson",
		"obsidian": "Obsidiana / Obsidian",
	},
	"beard": {
		"none": "Sem barba / None",
		"trimmed": "Aparada / Trimmed",
		"long": "Longa / Long",
	},
	"eyebrows": {
		"standard": "Padrão / Standard",
		"thick": "Espessa / Thick",
		"arched": "Arqueada / Arched",
		"scarred": "Cicatriz / Scarred",
	},
	"skin": {
		"fair": "Clara / Fair",
		"tan": "Bronzeada / Tan",
		"brown": "Morena / Brown",
		"deep": "Escura / Deep",
		"porcelain": "Porcelana / Porcelain",
		"ivory": "Marfim / Ivory",
		"peach": "Pêssego / Peach",
		"olive": "Oliva / Olive",
		"bronze": "Bronze / Bronze",
		"chestnut": "Castanha / Chestnut",
		"umber": "Âmbar Escuro / Umber",
		"ebony": "Ébano / Ebony",
	},
	"outfit": {
		"pine": "Verde pinho / Pine",
		"slate": "Azul ardósia / Slate",
		"ember": "Vermelho brasa / Ember",
		"plum": "Ameixa / Plum",
		"ochre": "Ocre / Ochre",
		"linen": "Linho / Linen",
		"charcoal": "Carvão / Charcoal",
		"royal": "Azul real / Royal",
	},
	"starter_shirt": {
		"peasant_tunic": "Túnica de Camponês / Peasant Tunic",
		"traveller_shirt": "Camisa de Viajante / Traveller Shirt",
		"scout_vest": "Colete de Batedor / Scout Vest",
		"acolyte_robe": "Veste de Acólito / Acolyte Robe",
	},
	"starter_pants": {
		"linen_trousers": "Calça de Linho / Linen Trousers",
		"ranger_breeches": "Calça de Couro Leve / Breeches",
		"padded_leggings": "Calça Acolchoada / Padded Leggings",
	},
	"starter_boots": {
		"leather_boots": "Botas de Couro / Leather Boots",
		"traveller_shoes": "Sapatos de Viajante / Traveller Shoes",
		"tall_boots": "Botas Altas / Tall Boots",
	},
	"eyes": {
		"standard": "Padrão / Standard",
		"fierce": "Firme / Fierce",
		"bright": "Alegre / Bright",
		"wise": "Sábio / Wise",
	},
	"eye_color": {
		"brown": "Castanho / Brown",
		"blue": "Azul / Blue",
		"green": "Esmeralda / Green",
		"amber": "Âmbar / Amber",
		"violet": "Violeta / Violet",
		"crimson": "Carmesim / Crimson",
		"hazel": "Avelã / Hazel",
		"gold": "Ouro / Gold",
		"ice": "Gelo / Ice",
		"jade": "Jade / Jade",
		"obsidian": "Ônix / Obsidian",
		"silver": "Prata / Silver",
	},
	"ears": {
		"auto": "Da raça / By race",
		"human": "Humana / Human",
		"pointed": "Pontiaguda / Pointed",
		"long": "Longa / Long",
	},
	"nose": {
		"straight": "Reto / Straight",
		"broad": "Largo / Broad",
		"pointed": "Pontudo / Pointed",
	},
	"mouth": {
		"neutral": "Neutra / Neutral",
		"smile": "Sorriso / Smile",
		"stern": "Séria / Stern",
		"fangs": "Presas / Fangs",
	},
}

const SKIN_COLORS := {
	"fair": Color("#e8b89e"),
	"tan": Color("#c98c61"),
	"brown": Color("#a06849"),
	"deep": Color("#764735"),
	"porcelain": Color("#f3d2c1"),
	"ivory": Color("#edd0b4"),
	"peach": Color("#e0a686"),
	"olive": Color("#b89568"),
	"bronze": Color("#b3744b"),
	"chestnut": Color("#8b563c"),
	"umber": Color("#633b2a"),
	"ebony": Color("#46281d"),
}

# Orcs reuse the 12 skin keys mapped to green/ash/moss tones.
const ORC_SKIN_COLORS := {
	"fair": Color("#9fb57c"),
	"tan": Color("#7f9a5a"),
	"brown": Color("#667f45"),
	"deep": Color("#4b5f35"),
	"porcelain": Color("#b8c89e"),
	"ivory": Color("#a9b884"),
	"peach": Color("#8da16b"),
	"olive": Color("#75894f"),
	"bronze": Color("#6f7d47"),
	"chestnut": Color("#556639"),
	"umber": Color("#43522d"),
	"ebony": Color("#353f29"),
}

const HAIR_COLORS := {
	"chestnut": Color("#48312a"),
	"black": Color("#1f1c1d"),
	"blonde": Color("#c9a25a"),
	"copper": Color("#9a4a26"),
	"silver": Color("#b9bcc4"),
	"azure": Color("#3f5fb0"),
	"auburn": Color("#6e2c22"),
	"ash": Color("#7c7d82"),
	"gold": Color("#deb856"),
	"emerald": Color("#2d7854"),
	"crimson": Color("#8f242c"),
	"obsidian": Color("#13141a"),
}

const EYE_COLORS := {
	"brown": Color("#5c3a22"),
	"blue": Color("#2f7ad6"),
	"green": Color("#369e5c"),
	"amber": Color("#d68e28"),
	"violet": Color("#8852cc"),
	"crimson": Color("#c23838"),
	"hazel": Color("#7a6835"),
	"gold": Color("#e6b83c"),
	"ice": Color("#74c9e8"),
	"jade": Color("#2fa88f"),
	"obsidian": Color("#1e1d24"),
	"silver": Color("#b5c2cc"),
}

const OUTFIT_COLORS := {
	"pine": Color("#3c7660"),
	"slate": Color("#496b96"),
	"ember": Color("#a34c3e"),
	"plum": Color("#73598b"),
	"ochre": Color("#a67a38"),
	"linen": Color("#a89a82"),
	"charcoal": Color("#383d42"),
	"royal": Color("#2f4c85"),
}

## Continuous sliders mapped to GLB Blend Shapes (Shape Keys) and skeleton proportions.
const MORPH_ORDER := [
	"face_width", "jaw_width", "chin_length", "cheeks_full",
	"nose_length", "nose_width", "nose_height",
	"eye_height", "eye_open", "eye_tilt",
	"mouth_width", "lip_volume", "brow_ridge", "ear_size",
	"height_scale", "body_muscular", "body_heavy", "shoulders_wide",
]

const MORPH_SPECS := {
	"face_width": {"label": "Largura do rosto / Face width", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"jaw_width": {"label": "Maxilar / Jaw width", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"chin_length": {"label": "Queixo / Chin length", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"cheeks_full": {"label": "Bochechas / Cheeks", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"nose_length": {"label": "Tamanho do nariz / Nose length", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"nose_width": {"label": "Largura do nariz / Nose width", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"nose_height": {"label": "Altura do nariz / Nose height", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"eye_height": {"label": "Altura dos olhos / Eye height", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"eye_open": {"label": "Abertura dos olhos / Eye open", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"eye_tilt": {"label": "Inclinação dos olhos / Eye tilt", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"mouth_width": {"label": "Largura da boca / Mouth width", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"lip_volume": {"label": "Volume dos lábios / Lip volume", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"brow_ridge": {"label": "Sobrancelha / Brow ridge", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"ear_size": {"label": "Tamanho da orelha / Ear size", "category": "face", "min": -1.0, "max": 1.0, "default": 0.0},
	"height_scale": {"label": "Altura / Height", "category": "body", "min": 0.90, "max": 1.12, "default": 1.0},
	"body_muscular": {"label": "Musculatura / Muscular", "category": "body", "min": 0.0, "max": 1.0, "default": 0.2},
	"body_heavy": {"label": "Volume corporal / Body mass", "category": "body", "min": 0.0, "max": 1.0, "default": 0.0},
	"shoulders_wide": {"label": "Largura dos ombros / Shoulders", "category": "body", "min": -0.5, "max": 0.5, "default": 0.0},
}

const PRESETS := {
	"assassin": {
		"label": "Assassino do Ermo / Wilds Assassin",
		"profile": {
			"race": "human", "body_type": "male", "class": "ranger",
			"hair": "short", "hair_color": "black", "beard": "trimmed", "eyebrows": "scarred",
			"skin": "tan", "outfit": "charcoal", "starter_shirt": "scout_vest", "starter_pants": "ranger_breeches", "starter_boots": "leather_boots",
			"eyes": "fierce", "eye_color": "amber", "ears": "human", "nose": "straight", "mouth": "stern",
			"morphs": {"jaw_width": 0.2, "eye_tilt": 0.25, "body_muscular": 0.45, "shoulders_wide": 0.12},
		},
	},
	"guardian": {
		"label": "Guardião Veterano / Veteran Guardian",
		"profile": {
			"race": "human", "body_type": "male", "class": "guardian",
			"hair": "short", "hair_color": "chestnut", "beard": "trimmed", "eyebrows": "thick",
			"skin": "bronze", "outfit": "ember", "starter_shirt": "traveller_shirt", "starter_pants": "padded_leggings", "starter_boots": "tall_boots",
			"eyes": "standard", "eye_color": "blue", "ears": "human", "nose": "straight", "mouth": "stern",
			"morphs": {"jaw_width": 0.35, "body_muscular": 0.65, "shoulders_wide": 0.25, "height_scale": 1.04},
		},
	},
	"elf_ranger": {
		"label": "Patrulheira Élfica / Elven Ranger",
		"profile": {
			"race": "elf", "body_type": "female", "class": "ranger",
			"hair": "long", "hair_color": "gold", "beard": "none", "eyebrows": "arched",
			"skin": "porcelain", "outfit": "pine", "starter_shirt": "scout_vest", "starter_pants": "ranger_breeches", "starter_boots": "tall_boots",
			"eyes": "bright", "eye_color": "green", "ears": "long", "nose": "pointed", "mouth": "smile",
			"morphs": {"face_width": -0.2, "ear_size": 0.2, "height_scale": 1.03, "body_muscular": 0.15},
		},
	},
	"arcanist": {
		"label": "Arcanista do Vale / Vale Arcanist",
		"profile": {
			"race": "human", "body_type": "female", "class": "arcanist",
			"hair": "tied", "hair_color": "azure", "beard": "none", "eyebrows": "arched",
			"skin": "ivory", "outfit": "royal", "starter_shirt": "acolyte_robe", "starter_pants": "linen_trousers", "starter_boots": "traveller_shoes",
			"eyes": "wise", "eye_color": "ice", "ears": "human", "nose": "straight", "mouth": "neutral",
			"morphs": {"face_width": -0.15, "eye_open": 0.15, "body_muscular": 0.05},
		},
	},
	"dwarf_warden": {
		"label": "Anão Guardião da Forja / Forge Warden",
		"profile": {
			"race": "dwarf", "body_type": "male", "class": "guardian",
			"hair": "tied", "hair_color": "copper", "beard": "long", "eyebrows": "thick",
			"skin": "peach", "outfit": "ochre", "starter_shirt": "peasant_tunic", "starter_pants": "padded_leggings", "starter_boots": "leather_boots",
			"eyes": "fierce", "eye_color": "gold", "ears": "human", "nose": "broad", "mouth": "stern",
			"morphs": {"jaw_width": 0.45, "nose_width": 0.4, "body_muscular": 0.75, "body_heavy": 0.35, "shoulders_wide": 0.3},
		},
	},
}


static func default_morphs() -> Dictionary:
	var out := {}
	for key: String in MORPH_ORDER:
		out[key] = float(MORPH_SPECS[key]["default"])
	return out


static func normalize_morphs(raw: Variant) -> Dictionary:
	var out := default_morphs()
	if not raw is Dictionary:
		return out
	var src: Dictionary = raw
	for key: String in MORPH_ORDER:
		if not src.has(key):
			continue
		var val: Variant = src[key]
		if val is float or val is int:
			var spec: Dictionary = MORPH_SPECS[key]
			out[key] = snappedf(clampf(float(val), float(spec["min"]), float(spec["max"])), 0.01)
	return out


## Fields whose choices are modular asset pieces: new pieces added with an
## `.asset.json` manifest show up here automatically.
const ASSET_FIELDS := ["hair", "beard", "eyes", "eyebrows", "starter_shirt", "starter_pants", "starter_boots"]


## Choices of a profile field (id -> "Português / English" label), including
## external pieces registered through asset manifests.
static func options(field: String) -> Dictionary:
	var out: Dictionary = (OPTIONS.get(field, {}) as Dictionary).duplicate()
	if field in ASSET_FIELDS:
		var Assets: GDScript = load("res://scripts/player/character_assets.gd")
		var table: Dictionary = Assets.call("items", field)
		for id: String in table:
			if not out.has(id):
				out[id] = str(table[id].get("label", id.capitalize()))
	return out


static func normalize(requested: Dictionary) -> Dictionary:
	var profile := {}
	for field: String in OPTIONS:
		var choices: Dictionary = options(field)
		var choice: Variant = requested.get(field)
		profile[field] = choice if choice is String and choices.has(choice) else choices.keys()[0]
	profile["morphs"] = normalize_morphs(requested.get("morphs", {}))
	# Aparência do criador de personagem 3D (hero_appearance.gd), quando houver.
	if requested.get("appearance") is Dictionary:
		var Appearance: GDScript = load("res://scripts/player/hero_appearance.gd")
		profile["appearance"] = Appearance.call("normalize", requested["appearance"])
	if requested.get("account") is String and not str(requested["account"]).strip_edges().is_empty():
		profile["account"] = str(requested["account"]).strip_edges()
	# Elemento escolhido na criação (GameData.CLASS_STYLES); o anfitrião confere de novo.
	if requested.get("style") is String and str(requested["style"]).length() <= 16:
		profile["style"] = str(requested["style"])
	return profile


static func randomize_profile(rng: RandomNumberGenerator = null) -> Dictionary:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var req := {}
	for field: String in OPTIONS:
		var keys: Array = options(field).keys()
		req[field] = keys[r.randi() % keys.size()]
	var morphs := {}
	for key: String in MORPH_ORDER:
		var spec: Dictionary = MORPH_SPECS[key]
		var lo := float(spec["min"])
		var hi := float(spec["max"])
		morphs[key] = snappedf(lerpf(lo, hi, r.randf_range(0.25, 0.75)), 0.01)
	req["morphs"] = morphs
	return normalize(req)


static func load_user_presets(path := USER_PRESETS_PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section("presets"):
		return {}
	var out := {}
	for key: String in cfg.get_section_keys("presets"):
		var raw: Variant = cfg.get_value("presets", key, {})
		if raw is Dictionary:
			out[key] = normalize(raw)
	return out


static func save_user_preset(preset_name: String, profile: Dictionary, path := USER_PRESETS_PATH) -> Error:
	var clean := preset_name.strip_edges().left(24)
	if clean.is_empty():
		return ERR_INVALID_PARAMETER
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("presets", clean, normalize(profile))
	return cfg.save(path)


static func delete_user_preset(preset_name: String, path := USER_PRESETS_PATH) -> Error:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return OK
	if cfg.has_section_key("presets", preset_name):
		cfg.erase_section_key("presets", preset_name)
	return cfg.save(path)


static func skin_color(profile: Dictionary) -> Color:
	var table: Dictionary = ORC_SKIN_COLORS if profile.get("race") == "orc" else SKIN_COLORS
	return table.get(profile.get("skin", "tan"), SKIN_COLORS["tan"])


static func eye_color(profile: Dictionary) -> Color:
	return EYE_COLORS.get(profile.get("eye_color", "brown"), EYE_COLORS["brown"])


static func resolved_ears(profile: Dictionary) -> String:
	var choice: String = str(profile.get("ears", "auto"))
	if choice != "auto":
		return choice
	var race: String = str(profile.get("race", "human"))
	if race in ["elf", "orc"]:
		return "pointed"
	return "human"
