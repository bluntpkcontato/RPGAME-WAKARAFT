extends RefCounted
## O barulho de cada roupa: do que o peitoral é feito. Os sons são "gear_<material>" (cada passo)
## e "gearmove_<material>" (golpe, esquiva, pancada), receitas em tools/sfx_recipes.py.
## Roupa comum (camisa, gibão...) não faz barulho: o som é parte do prêmio.

const MATERIAL := {
	"ceifador": "star",
	"ossario": "plate",
	"ferro": "plate", "cavaleiro": "plate", "carmesim": "plate", "alvorada": "plate",
	"real": "royal", "safira": "royal",
	"dragao": "scale", "dragao_espiritual": "scale", "serpe": "scale", "violeta": "scale",
	"couro": "leather", "sombrio": "leather", "noturno": "leather", "andarilho": "leather", "patrulheiro": "leather", "cacador": "leather",
	"mago": "cloth", "feiticeiro": "cloth", "arcano": "cloth",
	"pelagem": "fur", "urso": "fur", "tigre": "fur",
	"falcao": "feather", "aguia": "feather",
	"musgo": "leaf", "raizes": "leaf",
	"golfinho": "shell", "astral": "star", "fenix": "ember", "lunar": "dew",
	"jade_lendario": "royal", "onix_lendario": "plate", "mare_lendaria": "scale",
	"medico_cobre": "ember", "lobo_boreal": "fur", "oraculo_violeta": "star", "oni_rubro": "scale", "colosso_magma": "plate",
	"jarl_gelo": "plate", "escafandro": "ember",
}


## "" quando a roupa não faz barulho (ou o Druida está em forma de bicho).
static func material(body: Node) -> String:
	if body == null or not str(body.get("form") if body.get("form") != null else "").is_empty():
		return ""
	var hero: Variant = body
	var avatar: Variant = body.get("avatar")
	if avatar is Node:
		hero = (avatar as Node).get("_created")
	elif body.has_node("Model"):
		hero = body.get_node("Model")
	if not is_instance_valid(hero):
		return ""
	var look: Variant = (hero as Node).get("appearance")
	return str(MATERIAL.get(str((look as Dictionary).get("top", "")), "")) if look is Dictionary else ""
