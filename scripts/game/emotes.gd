extends RefCounted
## Danças e emojis (tecla O, emote_menu.gd). A dança é um campo replicado do jogador, então
## quem entra depois também vê; o emoji é um aviso solto, que some em segundos.

const ART := "res://assets/ui/emotes/%s.svg"
const EMOJIS := [
	["riso", "Rindo / Laughing"], ["amor", "Apaixonado / In love"], ["estilo", "Estiloso / Cool"], ["joia", "Joia / Thumbs up"],
	["coracao", "Coração / Heart"], ["fogo", "Fogo / Fire"], ["choro", "Chorando / Crying"], ["raiva", "Bravo / Angry"],
	["susto", "Susto / Scared"], ["duvida", "Dúvida / Question"], ["sono", "Sono / Sleepy"], ["caveira", "Caveira / Skull"],
]
## Nome das danças feitas em tools/blender/dance_clips.py. As do Mixamo usam o nome do arquivo.
const NAMES := {
	"Dance_Passinho": "Passinho / Side step", "Dance_Robo": "Robô / Robot", "Dance_Gangorra": "Gangorra / Swing",
	"Dance_Festa": "Festa / Party jump", "Dance_Giro": "Giro / Spin", "Dance_Acenar": "Tchau / Wave",
}
const SHOW := 3.2           # segundos do emoji sobre a cabeça
const PAUSE_MS := 700       # intervalo entre emojis do mesmo jogador


static func is_emoji(id: String) -> bool:
	return EMOJIS.any(func(e: Array) -> bool: return e[0] == id)


static func dance_name(clip: String) -> String:
	return NAMES.get(clip, clip.trim_prefix("Dance_").replace("_", " "))


## Feitas aqui primeiro, na ordem de NAMES; depois as outras.
static func dances(clips: Array) -> Array:
	var out: Array = NAMES.keys().filter(func(n: String) -> bool: return n in clips)
	for clip: String in clips:
		if clip.begins_with("Dance_") and not clip in out:
			out.append(clip)
	return out


## Emoji que estala sobre o herói, balança e some. Um por jogador: o novo tira o velho.
static func pop(player: Node3D, id: String) -> void:
	var old := player.get_node_or_null("Emoji")
	if old != null:
		old.name = "EmojiVelho"
		old.queue_free()
	var label := player.get("name_label") as Node3D
	var sprite := Sprite3D.new()
	sprite.name = "Emoji"
	sprite.texture = load(ART % id)
	sprite.pixel_size = 0.0042
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.no_depth_test = true
	sprite.render_priority = 20
	sprite.shaded = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var top := label.position.y + 0.85
	sprite.position = Vector3(0, top - 0.35, 0)
	sprite.scale = Vector3.ONE * 0.05
	player.add_child(sprite)
	var t := sprite.create_tween()
	t.set_parallel()
	t.tween_property(sprite, "scale", Vector3.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(sprite, "position:y", top, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.chain().tween_method(func(k: float) -> void: sprite.position.y = top + sin(k * TAU * 2.0) * 0.05, 0.0, 1.0, SHOW - 0.72)
	t.chain().tween_property(sprite, "modulate:a", 0.0, 0.4)
	t.tween_property(sprite, "position:y", top + 0.3, 0.4)
	t.chain().tween_callback(sprite.queue_free)
