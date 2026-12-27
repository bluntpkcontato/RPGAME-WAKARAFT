## Fotografa os mundos de cima (câmera ortográfica, meio-dia, sem névoa) para o minimapa e o mapa M.
## Sai em assets/ui/map/bruto/; depois tools/tratar_mapa.py acerta a cor e grava a imagem do jogo.
## Refazer quando a vila, o porto ou o terreno mudar:
##   python tools/jogo.py abrir
##   python tools/jogo.py --quem NOME --limite 100 faz "classe guardian" "roda tests/bake_satellite_map.gd [ermo] [neve] [azhar]"
##   python tools/tratar_mapa.py
##   python tools/jogo.py reabrir        (a foto esconde coisas do mundo: não continuar usando o mesmo jogo)
## Zahra, a cidade miragem, não pode aparecer: conferir (80, 66) do deserto na foto nova.
extends RefCounted

const SatMap = preload("res://scripts/ui/satellite_map.gd")
const TILE_PX := 768
const OUT := "res://assets/ui/map/bruto/"
## Miudeza que de cima vira granulado.
const SPECKS := ["grass", "flower", "clover", "fern", "mushroom", "pebble", "tuft", "meadow", "sedge", "swamp_leaf", "swamp_moss", "drops", "footprint", "layer"]
const TREES := ["oak", "pine", "birch", "blossom"]


func run(j: Variant, which: Array = []) -> void:
	var tree: SceneTree = j.player.get_tree()
	var scene := tree.current_scene
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
	var vp := SubViewport.new()
	vp.size = Vector2i(TILE_PX, TILE_PX)
	vp.world_3d = tree.root.world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_8X
	tree.root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = TILE_PX / SatMap.PX_PER_M
	cam.near = 0.5
	cam.far = 260.0
	cam.current = true
	vp.add_child(cam)
	for shot: Array in [["ermo", SatMap.AREA, 1.75, "world"], ["neve", SatMap.SNOW_AREA, 1.05, "snow"], ["azhar", SatMap.Desert.AREA, 1.2, "azhar"]]:
		if not which.is_empty() and not which.has(shot[0]):
			continue
		var area: Rect2 = shot[1]
		var middle := area.get_center()
		# O herói vai junto: há cenário que só existe com alguém perto.
		j.player.global_position = Vector3(-60, 1, 10) if shot[0] == "ermo" else WorldTerrain.snap(Vector3(middle.x, 0, middle.y), 0.3)
		await j.wait(1.5)
		cam.environment = _clear_day(shot[0] == "neve")
		tree.paused = true
		_prepare(scene, float(shot[2]))
		await _photograph(vp, cam, area, OUT + str(shot[3]) + ".png")
		tree.paused = false
		j.say("%s pronto" % shot[0])
	vp.queue_free()


func _photograph(vp: SubViewport, cam: Camera3D, area: Rect2, target: String) -> void:
	var tile_m := TILE_PX / SatMap.PX_PER_M
	var px := Vector2i((area.size * SatMap.PX_PER_M).round())
	var out := Image.create(px.x, px.y, false, Image.FORMAT_RGB8)
	for tz in ceili(area.size.y / tile_m):
		for tx in ceili(area.size.x / tile_m):
			var centre := area.position + Vector2(tx + 0.5, tz + 0.5) * tile_m
			# Câmera olhando reto para baixo; o topo da imagem é o norte (-z).
			cam.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0, 0)), Vector3(centre.x, 120.0, centre.y))
			for i in 4:
				await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			out.blit_rect(img, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(tx, tz) * TILE_PX)
	out.save_png(target)


func _clear_day(snow: bool) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#2d6f86")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9c3d8")
	env.ambient_light_energy = 0.75 if snow else 0.95
	return env


## Meio-dia, sem gente nem letreiros nem miudeza, e tudo visível de longe.
func _prepare(scene: Node, energy: float) -> void:
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
		sun.light_energy = energy
		sun.light_specular = 0.0   # sem clarão repetido no mar a cada bloco
		sun.light_color = Color("#fff2da")
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 260.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	for n: Node in scene.find_children("*", "Node3D", true, false):
		if n is CharacterBody3D or n is Label3D or n is GPUParticles3D or n is CPUParticles3D \
				or n.is_in_group("players") or n.is_in_group("enemies") or (n is Light3D and not (n is DirectionalLight3D)):
			(n as Node3D).visible = false
		elif n is GeometryInstance3D:
			(n as GeometryInstance3D).visibility_range_end = 0.0
			(n as GeometryInstance3D).visibility_range_begin = 0.0
			var title := str(n.name).to_lower()
			if n is MultiMeshInstance3D and SPECKS.any(func(s: String) -> bool: return title.contains(s)):
				(n as Node3D).visible = false
