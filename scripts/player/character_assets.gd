extends RefCounted
class_name CharacterAssets
## Modular external-asset registry for Ecos do Ermo.
##
## Two sources feed the catalog:
##   1. BASES / ITEMS below: the pieces the game already plans for.
##   2. Manifests: any `*.asset.json` file under res://assets/characters/.
##      Dropping `Hair_Braid_01.glb` + `Hair_Braid_01.asset.json` in hair/
##      adds a new hairstyle to the creator, the network profile and the
##      in-game avatar without touching code. See docs/ASSET_CATALOG.md.
##
## A piece whose GLB is missing falls back to the built-in placeholder mesh of
## modular_hero.glb (named in "fallback") and is reported by catalog_report().

const FALLBACK_BASE_GLB := "res://assets/characters/modular_hero.glb"
const ROOT_DIR := "res://assets/characters"
const MANIFEST_SUFFIX := ".asset.json"

## Body-region mesh names inside external base characters used for anti-clipping.
const BODY_MASK_NODES := {
	"head": "Body_Head",
	"torso": "Body_Torso",
	"upper_arms": "Body_UpperArms",
	"forearms": "Body_Forearms",
	"hands": "Body_Hands",
	"pelvis": "Body_Pelvis",
	"thighs": "Body_Thighs",
	"calves": "Body_Calves",
	"feet": "Body_Feet",
}

## What every slot is for, how it attaches and the production budget an artist
## needs. Used by the asset report and docs/ASSETS_NEEDED.md.
const SLOT_SPECS := {
	"base": {"label": "Corpo base / Base body", "folder": "base", "attach": "root", "tris": "1500-2500 (sem cabeça)", "notes": "Rig KayKit (Opção A) ou humanoide mapeado; malhas Body_* separadas por região; shape keys de corpo."},
	"head": {"label": "Cabeça / Head", "folder": "heads", "attach": "skinned", "tris": "900-1500", "notes": "Skinned ao osso head; shape keys faciais (face_width, jaw_width...); slots Mat_Skin, Mat_Mouth."},
	"eyes": {"label": "Olhos / Eyes", "folder": "facial", "attach": "socket_head", "tris": "60-200", "notes": "Mat_EyeWhite + Mat_EyeIris + Mat_Pupil; pivô no centro da cabeça; acompanha eye_height/eye_tilt."},
	"eyebrows": {"label": "Sobrancelhas / Eyebrows", "folder": "facial", "attach": "socket_head", "tris": "40-160", "notes": "Mat_Brow (tingida pela cor do cabelo); acompanha brow_ridge."},
	"hair": {"label": "Penteado / Hairstyle", "folder": "hair", "attach": "socket_head", "tris": "400-900", "notes": "Mat_Hair; mechas com volume, sem planos soltos; testar com chapéu, capuz e elmo."},
	"beard": {"label": "Barba / Beard", "folder": "facial", "attach": "socket_head", "tris": "150-500", "notes": "Mat_Hair; acompanhar jaw_width e chin_length."},
	"starter_shirt": {"label": "Camisa inicial / Starter shirt", "folder": "clothing", "attach": "skinned", "tris": "700-1500", "notes": "Skinned no mesmo rig; shape keys body_muscular/body_heavy/shoulders_wide; mask das regiões cobertas."},
	"starter_pants": {"label": "Calça inicial / Starter pants", "folder": "clothing", "attach": "skinned", "tris": "500-1200", "notes": "Skinned; shape keys de corpo; mask pelvis/thighs/calves."},
	"starter_boots": {"label": "Botas iniciais / Starter boots", "folder": "clothing", "attach": "skinned", "tris": "200-600", "notes": "Skinned; mask calves/feet."},
	"armor_chest": {"label": "Armadura de peito / Chest armor", "folder": "armor", "attach": "skinned", "tris": "900-1800", "notes": "Skinned; Mat_Metal/Mat_Leather/Mat_Gold; não pode atravessar a capa."},
	"armor_head": {"label": "Cabeça (equip.) / Headgear", "folder": "accessories", "attach": "socket_head", "tris": "300-900", "notes": "Declarar hides_hair quando cobrir o cabelo."},
	"cape": {"label": "Capa / Cape", "folder": "accessories", "attach": "skinned", "tris": "300-800", "notes": "Skinned em chest/spine; 2 lados ou material double-sided."},
	"main_hand": {"label": "Mão principal / Main hand", "folder": "weapons", "attach": "socket_hand_r", "tris": "250-650", "notes": "Pivô no centro da empunhadura, lâmina/ponta em +Y."},
	"off_hand": {"label": "Mão secundária / Off hand", "folder": "weapons", "attach": "socket_hand_l", "tris": "250-650", "notes": "Pivô na alça/empunhadura."},
	"accessory": {"label": "Acessório / Accessory", "folder": "accessories", "attach": "socket_back", "tris": "100-500", "notes": "Bolsas, aljavas, amuletos."},
}

const BASES := {
	"human_male": {"label": "Humano (Masculino) / Human (Male)", "glb": "res://assets/characters/base/SK_Human_Male_Ref.glb", "scale": Vector3(1.0, 1.0, 1.0)},
	"human_female": {"label": "Humano (Feminino) / Human (Female)", "glb": "res://assets/characters/base/SK_Human_Female_Ref.glb", "scale": Vector3(0.95, 0.98, 0.95)},
	"elf_male": {"label": "Elfo (Masculino) / Elf (Male)", "glb": "res://assets/characters/base/SK_Elf_Male_Ref.glb", "scale": Vector3(0.94, 1.06, 0.94)},
	"elf_female": {"label": "Elfo (Feminino) / Elf (Female)", "glb": "res://assets/characters/base/SK_Elf_Female_Ref.glb", "scale": Vector3(0.90, 1.04, 0.90)},
	"dwarf_male": {"label": "Anão (Masculino) / Dwarf (Male)", "glb": "res://assets/characters/base/SK_Dwarf_Male_Ref.glb", "scale": Vector3(1.14, 0.84, 1.10)},
	"dwarf_female": {"label": "Anão (Feminino) / Dwarf (Female)", "glb": "res://assets/characters/base/SK_Dwarf_Female_Ref.glb", "scale": Vector3(1.08, 0.83, 1.05)},
	"orc_male": {"label": "Orc (Masculino) / Orc (Male)", "glb": "res://assets/characters/base/SK_Orc_Male_Ref.glb", "scale": Vector3(1.14, 1.06, 1.12)},
	"orc_female": {"label": "Orc (Feminino) / Orc (Female)", "glb": "res://assets/characters/base/SK_Orc_Female_Ref.glb", "scale": Vector3(1.06, 1.03, 1.05)},
}

## Built-in catalog. attach: "skinned" | "socket_head" | "socket_hand_r" | "socket_hand_l" | "socket_back" | "none".
## Labels use the "Português / English" pair; the UI shows one side only.
const ITEMS := {
	"hair": {
		"short": {"label": "Curto / Short", "glb": "res://assets/characters/hair/Hair_Short_01.glb", "attach": "socket_head", "fallback": "Hair_Short"},
		"tied": {"label": "Preso / Tied", "glb": "res://assets/characters/hair/Hair_Tied_01.glb", "attach": "socket_head", "fallback": "Hair_Tied"},
		"long": {"label": "Longo / Long", "glb": "res://assets/characters/hair/Hair_Long_01.glb", "attach": "socket_head", "fallback": "Hair_Long"},
		"bald": {"label": "Careca / Bald", "glb": "", "attach": "none", "fallback": ""},
	},
	"beard": {
		"none": {"label": "Sem barba / None", "glb": "", "attach": "none", "fallback": ""},
		"trimmed": {"label": "Aparada / Trimmed", "glb": "res://assets/characters/facial/Beard_Trimmed_01.glb", "attach": "socket_head", "fallback": "Beard_Trimmed"},
		"long": {"label": "Longa / Long", "glb": "res://assets/characters/facial/Beard_Long_01.glb", "attach": "socket_head", "fallback": "Beard_Long"},
	},
	"eyes": {
		"standard": {"label": "Padrão / Standard", "glb": "res://assets/characters/facial/Eyes_Standard_01.glb", "attach": "socket_head", "fallback": "Eyes_Standard"},
		"fierce": {"label": "Firme / Fierce", "glb": "res://assets/characters/facial/Eyes_Fierce_01.glb", "attach": "socket_head", "fallback": "Eyes_Fierce"},
		"bright": {"label": "Alegre / Bright", "glb": "res://assets/characters/facial/Eyes_Bright_01.glb", "attach": "socket_head", "fallback": "Eyes_Bright"},
		"wise": {"label": "Sábio / Wise", "glb": "res://assets/characters/facial/Eyes_Wise_01.glb", "attach": "socket_head", "fallback": "Eyes_Wise"},
	},
	"eyebrows": {
		"standard": {"label": "Padrão / Standard", "glb": "res://assets/characters/facial/Brow_Standard_01.glb", "attach": "socket_head", "fallback": ""},
		"thick": {"label": "Espessa / Thick", "glb": "res://assets/characters/facial/Brow_Thick_01.glb", "attach": "socket_head", "fallback": ""},
		"arched": {"label": "Arqueada / Arched", "glb": "res://assets/characters/facial/Brow_Arched_01.glb", "attach": "socket_head", "fallback": ""},
		"scarred": {"label": "Cicatriz / Scarred", "glb": "res://assets/characters/facial/Brow_Scarred_01.glb", "attach": "socket_head", "fallback": ""},
	},
	"starter_shirt": {
		"peasant_tunic": {"label": "Túnica de Camponês / Peasant Tunic", "glb": "res://assets/characters/clothing/Cloth_Shirt_Peasant.glb", "attach": "skinned", "mask": ["torso", "upper_arms"], "fallback": "Cloth_Shirt_Peasant"},
		"traveller_shirt": {"label": "Camisa de Viajante / Traveller Shirt", "glb": "res://assets/characters/clothing/Cloth_Shirt_Traveller.glb", "attach": "skinned", "mask": ["torso", "upper_arms", "forearms"], "fallback": "Cloth_Shirt_Peasant"},
		"scout_vest": {"label": "Colete de Batedor / Scout Vest", "glb": "res://assets/characters/clothing/Cloth_Shirt_Scout.glb", "attach": "skinned", "mask": ["torso"], "fallback": "Cloth_Shirt_Peasant"},
		"acolyte_robe": {"label": "Veste de Acólito / Acolyte Robe", "glb": "res://assets/characters/clothing/Cloth_Shirt_Acolyte.glb", "attach": "skinned", "mask": ["torso", "upper_arms", "pelvis", "thighs"], "fallback": "Cloth_Shirt_Peasant"},
	},
	"starter_pants": {
		"linen_trousers": {"label": "Calça de Linho / Linen Trousers", "glb": "res://assets/characters/clothing/Cloth_Pants_Linen.glb", "attach": "skinned", "mask": ["pelvis", "thighs", "calves"], "fallback": "Cloth_Pants_Peasant"},
		"ranger_breeches": {"label": "Calça de Couro Leve / Breeches", "glb": "res://assets/characters/clothing/Cloth_Pants_Breeches.glb", "attach": "skinned", "mask": ["pelvis", "thighs"], "fallback": "Cloth_Pants_Peasant"},
		"padded_leggings": {"label": "Calça Acolchoada / Padded Leggings", "glb": "res://assets/characters/clothing/Cloth_Pants_Padded.glb", "attach": "skinned", "mask": ["pelvis", "thighs", "calves"], "fallback": "Cloth_Pants_Peasant"},
	},
	"starter_boots": {
		"leather_boots": {"label": "Botas de Couro / Leather Boots", "glb": "res://assets/characters/clothing/Cloth_Boots_Leather.glb", "attach": "skinned", "mask": ["calves", "feet"], "fallback": "Cloth_Boots_Peasant"},
		"traveller_shoes": {"label": "Sapatos de Viajante / Traveller Shoes", "glb": "res://assets/characters/clothing/Cloth_Boots_Shoes.glb", "attach": "skinned", "mask": ["feet"], "fallback": "Cloth_Boots_Peasant"},
		"tall_boots": {"label": "Botas Altas / Tall Boots", "glb": "res://assets/characters/clothing/Cloth_Boots_Tall.glb", "attach": "skinned", "mask": ["calves", "feet"], "fallback": "Cloth_Boots_Peasant"},
	},
	"armor_chest": {
		"none": {"label": "Nenhuma / None", "glb": "", "attach": "none", "mask": [], "fallback": ""},
		"leather": {"label": "Couro / Leather", "glb": "res://assets/characters/armor/Armor_Chest_Leather.glb", "attach": "skinned", "mask": ["torso", "upper_arms"], "fallback": "Armor_Leather"},
		"iron": {"label": "Ferro / Iron", "glb": "res://assets/characters/armor/Armor_Chest_Iron.glb", "attach": "skinned", "mask": ["torso", "upper_arms", "forearms"], "fallback": "Armor_Iron"},
		"runic": {"label": "Rúnica / Runic", "glb": "res://assets/characters/armor/Armor_Chest_Runic.glb", "attach": "skinned", "mask": ["torso", "upper_arms", "forearms"], "fallback": "Armor_Runic"},
	},
	"armor_head": {
		"none": {"label": "Nenhum / None", "glb": "", "attach": "none", "mask": [], "hides_hair": false, "fallback": ""},
		"wizard_hat": {"label": "Chapéu de mago / Wizard hat", "glb": "res://assets/characters/accessories/Acc_WizardHat_01.glb", "attach": "socket_head", "mask": [], "hides_hair": false, "fallback": "Gear_WizardHat"},
		"ranger_hood": {"label": "Capuz / Ranger hood", "glb": "res://assets/characters/accessories/Acc_RangerHood_01.glb", "attach": "socket_head", "mask": [], "hides_hair": false, "fallback": "Gear_RangerHood"},
		"druid_crown": {"label": "Coroa druídica / Druid crown", "glb": "res://assets/characters/accessories/Acc_DruidCrown_01.glb", "attach": "socket_head", "mask": [], "hides_hair": false, "fallback": "Gear_DruidCrown"},
		"iron_helm": {"label": "Elmo de ferro / Iron helm", "glb": "res://assets/characters/armor/Armor_Head_IronHelm.glb", "attach": "socket_head", "mask": [], "hides_hair": true, "fallback": ""},
	},
	"cape": {
		"none": {"label": "Nenhuma / None", "glb": "", "attach": "none", "mask": [], "fallback": ""},
		"hero_cape": {"label": "Capa do herói / Hero cape", "glb": "res://assets/characters/accessories/Cape_Hero_01.glb", "attach": "skinned", "mask": [], "fallback": "Gear_HeroCape"},
		"adventurer_cape": {"label": "Capa de viajante / Adventurer cape", "glb": "res://assets/characters/accessories/Cape_Adventurer_01.glb", "attach": "socket_back", "mask": [], "fallback": ""},
	},
	"main_hand": {
		"none": {"label": "Nada / None", "glb": "", "attach": "none", "fallback": ""},
		"sword": {"label": "Espada / Sword", "glb": "res://assets/characters/weapons/Wep_Sword_01.glb", "attach": "socket_hand_r", "fallback": "1H_Sword"},
		"arcanist_staff": {"label": "Cajado arcano / Arcane staff", "glb": "res://assets/characters/weapons/Wep_Staff_Arcane.glb", "attach": "socket_hand_r", "fallback": "ArcanistStaff"},
		"druid_staff": {"label": "Cajado druídico / Druid staff", "glb": "res://assets/characters/weapons/Wep_Staff_Druid.glb", "attach": "socket_hand_r", "fallback": "DruidStaff"},
	},
	"off_hand": {
		"none": {"label": "Nada / None", "glb": "", "attach": "none", "fallback": ""},
		"shield": {"label": "Escudo / Shield", "glb": "res://assets/characters/weapons/Wep_Shield_01.glb", "attach": "socket_hand_l", "fallback": "Badge_Shield"},
		"bow": {"label": "Arco / Bow", "glb": "res://assets/characters/weapons/Wep_Bow_01.glb", "attach": "socket_hand_l", "fallback": "RangerBow"},
	},
	"accessory": {
		"none": {"label": "Nenhum / None", "glb": "", "attach": "none", "fallback": ""},
	},
}

## Starter gear each class wears when "class gear" is shown.
const CLASS_KITS := {
	"guardian": {"main_hand": "sword_golden", "off_hand": "shield", "armor_head": "none", "cape": "hero_cape"},
	"arcanist": {"main_hand": "arcanist_staff", "off_hand": "none", "armor_head": "wizard_hat", "cape": "none"},
	"ranger": {"main_hand": "none", "off_hand": "bow", "armor_head": "ranger_hood", "cape": "none"},
	"druid": {"main_hand": "druid_staff", "off_hand": "none", "armor_head": "druid_crown", "cape": "none"},
	"necromancer": {"main_hand": "arcanist_staff", "off_hand": "none", "armor_head": "ranger_hood", "cape": "none"},
}

static var _manifest_cache: Dictionary = {}
static var _manifest_errors: PackedStringArray = PackedStringArray()
static var _scanned := false


## All items of a slot: built-ins merged with manifests (manifests win on the same id).
static func items(slot: String) -> Dictionary:
	_ensure_scanned()
	var out: Dictionary = (ITEMS.get(slot, {}) as Dictionary).duplicate(true)
	var extra: Dictionary = _manifest_cache.get(slot, {})
	for id: String in extra:
		out[id] = extra[id]
	return out


static func slots() -> PackedStringArray:
	return PackedStringArray(SLOT_SPECS.keys())


static func item_label(slot: String, item_id: String) -> String:
	var item: Dictionary = items(slot).get(item_id, {})
	return str(item.get("label", item_id.capitalize()))


static func base_key(race: String, body_type: String) -> String:
	var key := "%s_%s" % [race, body_type]
	if BASES.has(key):
		return key
	return "human_male"


static func has_external_base(race: String, body_type: String) -> bool:
	var key := base_key(race, body_type)
	var path := str(BASES[key]["glb"])
	return not path.is_empty() and ResourceLoader.exists(path)


static func resolve_base_glb(race: String, body_type: String) -> String:
	var key := base_key(race, body_type)
	var path := str(BASES[key]["glb"])
	if not path.is_empty() and ResourceLoader.exists(path):
		return path
	# Female variants fall back to Human Male Ref if external human ref is present and race/female isn't yet.
	var human_ref := str(BASES["human_male"]["glb"])
	if key != "human_male" and ResourceLoader.exists(human_ref):
		return human_ref
	return FALLBACK_BASE_GLB


static func base_fallback_scale(race: String, body_type: String) -> Vector3:
	var key := base_key(race, body_type)
	return BASES[key]["scale"]


static func resolve_item(slot: String, item_id: String) -> Dictionary:
	var item: Dictionary = items(slot).get(item_id, {})
	if item.is_empty():
		return {}
	var out := item.duplicate(true)
	var path := str(out.get("glb", ""))
	out["external_available"] = not path.is_empty() and ResourceLoader.exists(path)
	return out


## Body regions covered by a built-in placeholder mesh: the mask of the first
## item of the slot that uses it (e.g. every shirt falls back to the short-
## sleeved peasant tunic, which leaves the forearms bare).
static func fallback_mask(slot: String, fallback: String) -> Array:
	if fallback.is_empty():
		return []
	var table: Dictionary = ITEMS.get(slot, {})
	for id: String in table:
		if str(table[id].get("fallback", "")) == fallback:
			return table[id].get("mask", [])
	return []


## True when a piece shows its intended art (an external GLB or nothing by design).
static func is_final_art(slot: String, item_id: String) -> bool:
	var item := resolve_item(slot, item_id)
	return item.is_empty() or str(item.get("glb", "")).is_empty() or bool(item.get("external_available", false))


## Lists external GLB files that are still awaiting artist delivery.
static func missing_reference_assets() -> PackedStringArray:
	var missing := PackedStringArray()
	for key: String in BASES:
		var path := str(BASES[key]["glb"])
		if not ResourceLoader.exists(path):
			missing.append(path)
	for slot: String in SLOT_SPECS:
		var table := items(slot)
		for item_id: String in table:
			var path := str(table[item_id].get("glb", ""))
			if not path.is_empty() and not ResourceLoader.exists(path):
				missing.append(path)
	return missing


## Human-readable status of every catalog piece, for the audit and QA.
static func catalog_report() -> PackedStringArray:
	var lines := PackedStringArray()
	var ok := 0
	var missing := 0
	lines.append("[base]")
	for key: String in BASES:
		var path := str(BASES[key]["glb"])
		var has := ResourceLoader.exists(path)
		ok += int(has)
		missing += int(not has)
		lines.append("  %-8s %-14s %s" % ["OK" if has else "MISSING", key, path])
	for slot: String in SLOT_SPECS:
		if slot == "base":
			continue
		var table := items(slot)
		if table.is_empty():
			continue
		lines.append("[%s]" % slot)
		for item_id: String in table:
			var path := str(table[item_id].get("glb", ""))
			if path.is_empty():
				lines.append("  %-8s %-14s (sem malha / no mesh)" % ["-", item_id])
				continue
			var has := ResourceLoader.exists(path)
			ok += int(has)
			missing += int(not has)
			var src := "manifest" if bool(table[item_id].get("from_manifest", false)) else "built-in"
			lines.append("  %-8s %-14s %s (%s)" % ["OK" if has else "MISSING", item_id, path, src])
	for err: String in _manifest_errors:
		lines.append("  MANIFEST ERROR " + err)
	lines.append("TOTAL ok=%d missing=%d" % [ok, missing])
	return lines


## Re-reads manifests (call after adding files while the game runs, e.g. in the editor).
static func rescan() -> void:
	_scanned = false
	_ensure_scanned()


static func _ensure_scanned() -> void:
	if _scanned:
		return
	_scanned = true
	_manifest_cache.clear()
	_manifest_errors.clear()
	_scan_dir(ROOT_DIR)


static func _scan_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if not sub.begins_with("."):
			_scan_dir(dir_path.path_join(sub))
	for file: String in dir.get_files():
		if file.ends_with(MANIFEST_SUFFIX):
			_load_manifest(dir_path.path_join(file))


## Manifest format (UTF-8 JSON):
## {
##   "slot": "hair", "id": "braid", "label": "Trança / Braid",
##   "glb": "Hair_Braid_01.glb",            # relative to the manifest or res://
##   "attach": "socket_head",               # optional, defaults to the slot's
##   "mask": [], "hides_hair": false,       # optional
##   "races": ["elf", "human"],             # optional filter, empty = all
##   "body_types": ["female"]               # optional filter, empty = all
## }
static func _load_manifest(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		_manifest_errors.append("%s: JSON inválido / invalid JSON" % path)
		return
	var entry: Dictionary = data
	var slot := str(entry.get("slot", ""))
	var id := str(entry.get("id", ""))
	if not SLOT_SPECS.has(slot) or slot == "base" or id.is_empty() or not id.is_valid_identifier():
		_manifest_errors.append("%s: slot/id inválido / bad slot or id" % path)
		return
	var glb := str(entry.get("glb", ""))
	if not glb.is_empty() and not glb.begins_with("res://"):
		glb = path.get_base_dir().path_join(glb)
	var item := {
		"label": str(entry.get("label", id.capitalize())),
		"glb": glb,
		"attach": str(entry.get("attach", SLOT_SPECS[slot]["attach"])),
		"mask": entry.get("mask", []),
		"hides_hair": bool(entry.get("hides_hair", false)),
		"races": entry.get("races", []),
		"body_types": entry.get("body_types", []),
		"fallback": "",
		"from_manifest": true,
	}
	if not _manifest_cache.has(slot):
		_manifest_cache[slot] = {}
	(_manifest_cache[slot] as Dictionary)[id] = item
