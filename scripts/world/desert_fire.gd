extends Node3D
## Chama da roda de Azhar: acesa do fim da tarde até tarde da noite, apagada na tempestade.
const Map = preload("res://scripts/world/desert_map.gd")
const Life = preload("res://scripts/world/desert_life.gd")
const Storm = preload("res://scripts/world/desert_storm.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
var _tongues := []
var _light: OmniLight3D
var _heat := 0.
var _t := 0.

func _ready() -> void:
	name = "Fogo"
	position = Map.world(Life.FIRE)
	for i in 5:
		var art := Art.new()
		var h := [1.05,.8,.72,.62,.55][i] as float
		art.gem(Vector3(0,h*.26,0),Vector3(h*.24,h*.3,h*.24),["ff7a1f","ffb02e","ff5418","ffd75a","ff8f2a"][i],7)
		art.rod(Vector3(0,h*.38,0),Vector3(0,h,0),h*.2,.004,["ffb02e","ffe07a","ff7a1f","fff2ad","ffc13d"][i],6)
		var mat := Art.paint()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var mesh := art.finish(self,"Chama%d"%i,mat)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.position = Vector3(cos(i*2.4),0,sin(i*2.4))*(.0 if i==0 else .19)+Vector3.UP*.1
		_tongues.append(mesh)
	_light = OmniLight3D.new()
	_light.position.y = 1.1
	_light.light_color = Color("ff9a45")
	_light.omni_range = 9.
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 45.
	add_child(_light)
	visible = false

func _process(delta: float) -> void:
	var director := get_tree().get_first_node_in_group("director")
	if director==null or not director.call("is_running"):
		return
	var h := Life.hour(director)
	var lit: bool = (h>=17.6 or h<4.6) and Storm.now(director)<.12
	_heat = move_toward(_heat,1. if lit else 0.,delta*.5)
	visible = _heat>.01
	if not visible:
		return
	_t += delta
	for i in _tongues.size():
		var f := .82+.18*sin(_t*(7.+i*1.7)+i*2.)+.09*sin(_t*17.+i)
		_tongues[i].scale = Vector3(1.1-.2*f,f,1.1-.2*f)*_heat
		_tongues[i].rotation = Vector3(.12*sin(_t*3.1+i),_t*.7+i,.12*cos(_t*2.7+i))
	_light.light_energy = _heat*(2.3+.35*sin(_t*9.)+.2*sin(_t*23.))
