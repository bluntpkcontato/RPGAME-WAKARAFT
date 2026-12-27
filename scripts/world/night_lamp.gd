extends OmniLight3D
## Lampião da praça: acende ao anoitecer (grupo "night_lights").

func _ready() -> void:
	omni_range = maxf(omni_range, 8.0)
	omni_attenuation = 1.5
	light_color = Color("#ffaa52")
	light_volumetric_fog_energy = 1.5

func set_night(amount: float) -> void:
	var k := clampf(amount * 1.5, 0.0, 1.0)
	light_energy = 3.2 * k
	light_volumetric_fog_energy = 1.6 * k
