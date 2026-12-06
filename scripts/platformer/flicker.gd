class_name Flicker
extends OmniLight3D
## A fire's light: its strength wavers a little.

## All the fires' light times this: less while their level is still
## appearing (PlatformSection.set_shown).
static var gain := 1.0
var _base := -1.0
var _t := 0.0


func _process(delta: float) -> void:
	if _base < 0.0:
		_base = light_energy
		_t = randf() * 10.0
	_t += delta
	light_energy = _base * (0.85 + 0.1 * sin(_t * 9.0) + 0.05 * sin(_t * 23.0)) * gain
