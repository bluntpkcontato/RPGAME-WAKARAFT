extends RefCounted

const OPTIONS := {
	"race": {
		"human": "Humano / Human",
		"dwarf": "Anão / Dwarf",
		"elf": "Elfo / Elf",
		"orc": "Orc / Orc",
	},
	"class": {
		"guardian": "Guardião / Guardian",
		"arcanist": "Arcanista / Arcanist",
		"ranger": "Patrulheiro / Ranger",
		"druid": "Druida / Druid",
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
	},
	"beard": {
		"none": "Sem barba / None",
		"trimmed": "Aparada / Trimmed",
		"long": "Longa / Long",
	},
	"skin": {
		"fair": "Clara / Fair",
		"tan": "Bronzeada / Tan",
		"brown": "Morena / Brown",
		"deep": "Escura / Deep",
	},
	"outfit": {
		"pine": "Verde pinho / Pine",
		"slate": "Azul ardósia / Slate",
		"ember": "Vermelho brasa / Ember",
		"plum": "Ameixa / Plum",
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
}

# Orcs reuse the same four skin choices, mapped to green tones.
const ORC_SKIN_COLORS := {
	"fair": Color("#9fb57c"),
	"tan": Color("#7f9a5a"),
	"brown": Color("#667f45"),
	"deep": Color("#4b5f35"),
}

const HAIR_COLORS := {
	"chestnut": Color("#48312a"),
	"black": Color("#1f1c1d"),
	"blonde": Color("#c9a25a"),
	"copper": Color("#9a4a26"),
	"silver": Color("#b9bcc4"),
	"azure": Color("#3f5fb0"),
}

const EYE_COLORS := {
	"brown": Color("#5c3a22"),
	"blue": Color("#2f7ad6"),
	"green": Color("#369e5c"),
	"amber": Color("#d68e28"),
	"violet": Color("#8852cc"),
	"crimson": Color("#c23838"),
}

const OUTFIT_COLORS := {
	"pine": Color("#3c7660"),
	"slate": Color("#496b96"),
	"ember": Color("#a34c3e"),
	"plum": Color("#73598b"),
}


static func normalize(requested: Dictionary) -> Dictionary:
	var profile := {}
	for field: String in OPTIONS:
		var options: Dictionary = OPTIONS[field]
		var choice: Variant = requested.get(field)
		profile[field] = choice if choice is String and options.has(choice) else options.keys()[0]
	return profile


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
