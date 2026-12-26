# Dark Inferno shot of Dracula (+0xf479): the shared Dracula-soul object 0x824beaf0 (vtable 0x821eb540, sprite es05) with an enemy owner: power ATK x 1.25 (+0x110),
# contact flags 0x40000001-style (never bit 8: NOT breakable, rule 9; SHOT_FLAGS.md scan). Motion / puffs = AlucardDarkInferno. Outlives its owner (no owner test in the class).
class_name DraculaDarkInferno extends AlucardDarkInferno

var boss: Node = null
var atk := 0.0
var flags := 0x40021102   # soul row 3 (load 0x824bec78): dark, fire, throws back; the row's time only for a player
var harmful := true

func _ready() -> void:
	super._ready()
	z_index = DrawOrder.FRONT

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
