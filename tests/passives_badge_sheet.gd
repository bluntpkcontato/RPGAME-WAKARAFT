extends SceneTree
## Foto do medalhão das quatro classes, vazio, pela metade, pronto e gastando (sem carregar o mundo).
##   godot --path . --script res://tests/passives_badge_sheet.gd -- <arquivo.png>

const Badge = preload("res://scripts/ui/passive_badge.gd")


class Fake extends Node:
	var class_id := ""
	var passive_points := 0
	var passive_wait := 0.0


func _initialize() -> void:
	root.size = Vector2i(520, 520)
	var back := ColorRect.new()
	back.color = Color("#4c5a3a")
	back.size = Vector2(520, 520)
	root.add_child(back)
	for row in 4:
		for col in 4:
			var hero := Fake.new()
			hero.class_id = ["guardian", "arcanist", "ranger", "druid"][row]
			hero.passive_points = roundi(Badge.Passives.most(hero.class_id) * [0.0, 0.5, 1.0, 0.0][col])
			hero.passive_wait = [4.0, 2.0, 0.0, 4.0][col]
			var badge := Badge.new()
			root.add_child(badge)
			badge.scale = Vector2(2, 2)
			badge.position = Vector2(20 + col * 125, 15 + row * 125)
			badge.size = Vector2(50, 50)
			badge.show_player(hero)
			badge._fill = badge._goal
			badge.set_meta("late", col == 3)
			hero.free()
	for i in 20:
		await process_frame
	for badge: Node in root.get_children():
		if badge is Badge and badge.get_meta("late"):
			badge.burst()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
