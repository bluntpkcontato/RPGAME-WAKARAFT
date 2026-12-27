extends SceneTree
## Valida que todos os construtos 3D modelados no Blender carregam sem erro no Godot
## e que os scripts de VFX dos poderes compilam e executam corretamente.
##   godot --headless --path . --script res://tests/power_models_smoke.gd

const PowerModels = preload("res://scripts/combat/power_models.gd")
const PowerFx = preload("res://scripts/combat/power_fx.gd")
const FireFx = preload("res://scripts/combat/fire_fx.gd")
const ThunderFx = preload("res://scripts/combat/thunder_fx.gd")
const BladeFx = preload("res://scripts/combat/blade_fx.gd")
const GunFx = preload("res://scripts/combat/gun_fx.gd")


func _initialize() -> void:
	var failures := 0
	for name: String in PowerModels.MODELS:
		var mesh := PowerModels.get_mesh(name)
		if mesh == null or mesh.get_surface_count() == 0:
			print("FAIL model missing or empty: ", name)
			failures += 1
		else:
			var aabb := mesh.get_aabb()
			print("OK model %-18s surfaces=%d size=%s" % [name, mesh.get_surface_count(), str(aabb.size.snapped(Vector3.ONE * 0.01))])

	var host := Node3D.new()
	root.add_child(host)
	await process_frame
	PowerModels.judgment_sword_drop(host, Vector3.ZERO, 0.78, 3.2)
	PowerModels.judgment_mini_sword(host, Vector3(2, 0, 0))
	PowerModels.aegis_charge(host, Vector3.FORWARD, 0.4)
	PowerModels.war_crest_burst(host, Vector3.ZERO, 5.0)
	PowerModels.crater_burst(host, Vector3.ZERO, 2.5, Color.GRAY, Color.GOLD, 0.5)
	PowerModels.crescent_slash(host, Vector3.ZERO, 0.0, 2.6, Color.SKY_BLUE, Color.WHITE)
	PowerModels.phantom_blade_orbit(host, host, Vector3.ZERO, 0.8)
	PowerModels.phantom_cross_slash(host, Vector3.ZERO, Vector3.FORWARD, 1.1)
	PowerModels.ice_spire_burst(host, Vector3.ZERO, 1.0, 0.5)
	PowerModels.arcane_ward_orbit(host, 0.8)
	PowerModels.arcane_sigil_lens(host, Vector3.ZERO, Vector3.FORWARD, 1.0, 0.5, Color.CYAN, true)
	PowerModels.magma_fang_ring(host, Vector3.ZERO, 2.5, 6, 0.5, 1.0)
	PowerModels.thunder_spear_drop(host, Vector3.ZERO, 1.0, 0.4)
	PowerModels.gun_blast_cone(host, Vector3.ZERO, Vector3.FORWARD, 1.4, 0.2)
	PowerModels.gun_deathspin_ring(host, 0.8)
	PowerModels.frost_nova_sphere(host, Vector3.ZERO, 3.6)
	PowerModels.aegis_bastion(host, Vector3.ZERO, Vector3.FORWARD, 4.4)
	PowerModels.druid_grove_fx(host, Vector3.ZERO, 3.5, 2.0)
	PowerModels.druid_bear_burst(host, Vector3.ZERO)
	PowerModels.hunter_trap_snap(host, Vector3.ZERO, 2.4)
	PowerModels.shadow_vortex_burst(host, Vector3.ZERO)
	PowerModels.magma_mantle_orbit(host, 2.6, 1.5)

	if host.get_child_count() == 0:
		print("FAIL no 3D constructs spawned")
		failures += 1
	else:
		print("OK spawned constructs: ", host.get_child_count())

	host.free()
	print("POWER_MODELS_SMOKE ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
