extends SceneTree
## Compila todos os shaders do jogo sem janela: godot --headless --path . --script res://tests/compile_vfx_shaders.gd
func _initialize() -> void:
	for file in DirAccess.get_files_at("res://shaders"):
		if file.ends_with(".gdshader"):
			(load("res://shaders/" + file) as Shader).get_shader_uniform_list()
	print("SHADERS OK")
	quit()
