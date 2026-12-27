extends SceneTree

const Thunder = preload("res://scripts/combat/thunder_fx.gd")

func _initialize() -> void:
	seed(191124)
	var start := Time.get_ticks_usec()
	var vertices := 0
	var triangles := 0
	for i in 100:
		for j in 5:
			var a := Vector3.UP * 9.0 if j == 0 else Vector3.RIGHT * 2.5
			var mesh := Thunder._shape(a, Vector3.ZERO, Vector3(0, 12, 10), 0.2, 3 if j == 0 else 1)
			vertices += mesh.surface_get_array_len(0)
			triangles += maxi(mesh.surface_get_array_index_len(0), mesh.surface_get_array_len(0)) / 3
	print("LIGHTNING ms/strike=", (Time.get_ticks_usec() - start) / 100000.0, " vertices=", vertices, " triangles=", triangles)
	# A geometria conserva todas as faces e compartilha as bordas das faixas.
	quit(0 if triangles == 192000 and vertices <= 160000 else 1)
