extends SceneTree
## Fotos rápidas (com janela, sem carregar o mundo) da tela do herói nas 4 classes.
##   godot --path . --resolution 1600x900 --script res://tests/power_tree_sheet.gd -- <pasta>

const Talents = preload("res://scripts/game/talents.gd")
const Attributes = preload("res://scripts/game/attributes.gd")


class FakePlayer extends Node3D:
	var class_id := "guardian"
	var inventory_open := false
	func peer_id() -> int: return 1
	func is_alive() -> bool: return true


class FakeDirector extends Node:
	var hero := "guardian"
	var xp := 0
	var progress := {1: {}}
	var stash := {"essence": 9}
	var talents := {}
	var attrs := {}
	func is_running() -> bool: return true
	func xp_of(_p: int) -> int: return xp
	func level_of(_p: int) -> int: return Talents.level_for(xp)
	func talents_of(_p: int) -> Dictionary: return talents
	func attrs_of(_p: int) -> Dictionary: return attrs
	func equipped_powers(_p: int, _c: String) -> Array: return ["", "", "", "", ""]
	func shelter_healing(_at: Vector3) -> float: return 1.0
	var asked: Array[String] = []
	func learn_problem(_p: int, id: String) -> String:
		asked.append(id)
		return "só anota"
	func attr_problem(_p: int, id: String) -> String:
		asked.append(id)
		return "só anota"
	func respec_problem(_p: int, _at: Vector3) -> String: return ""


func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	await process_frame # antes disso os nós ainda não recebem _ready
	var back := ColorRect.new()
	back.color = Color("#5d6b4a")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	for hero: String in Talents.TREES:
		var ids: Array = Talents.TREES[hero]["nodes"].keys()
		for stage: Array in [[5, {ids[0]: 2, ids[1]: 1, ids[5]: 1}, ids[6]], [13, {ids[0]: 1, ids[5]: 2, ids[6]: 2, ids[7]: 1, ids[8]: 1}, ids[2]]]:
			var player := FakePlayer.new()
			player.class_id = hero
			var director := FakeDirector.new()
			for level in range(1, int(stage[0])):
				director.xp += Talents.xp_to_next(level)
			director.talents = stage[1]
			director.attrs = {Attributes.PRIMARY[hero]: 5, "con": 2}
			root.add_child(player)
			root.add_child(director)
			var window: Control = load("res://scripts/ui/talent_window.gd").new()
			root.add_child(window)
			window.call("open_for", player, director)
			window.get("_tree").emit_signal("looked", "talent", stage[2])
			await create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("folha_%s_nv%d.png" % [hero, stage[0]]))
			# Clique de verdade no primeiro poder e na Constituição.
			for key: String in ["talent:" + ids[0], "attr:con"]:
				var spot: Control = window.get("_tree").nodes[key]
				for down: bool in [true, false]:
					var click := InputEventMouseButton.new()
					click.button_index = MOUSE_BUTTON_LEFT
					click.pressed = down
					click.position = root.get_final_transform() * spot.get_global_rect().get_center()
					click.global_position = click.position
					root.push_input(click)
					await process_frame
			print("  ok  " if director.asked == [ids[0], "con"] else "FAIL  ", "clique chega no poder e no atributo (%s nv %d) %s" % [hero, stage[0], director.asked])
			for node: Node in [window, player, director]:
				node.queue_free()
			await process_frame
	quit()
