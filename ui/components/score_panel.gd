class_name ScorePanel
extends PanelContainer
## The squad being picked / scored: Power × Count = strength, and the army line "ARMY a / HP"
## (ART_SPEC §6.2). Shows numbers it is given; playback tweens the displayed values with a
## bounce on the box that changed (counters tick, ART_SPEC §8).
## Like Balatro's burning score, both boxes catch fire while the shown numbers would finish the
## hunter (army before this group + Power × Count ≥ HP): the fire grows out of each box in its
## own colours (`fx/score_fire.gdshader`) and rises higher the further the HP is passed (D-P02).

const PUNCH := Vector2(1.3, 1.3)
const PUNCH_TIME := 0.12
const FIRE_H := 10      # rows of fire rect above the box; tips stop 2 short, clear of the panel's top border (FireRoom 8)
const POWER_FIRE := ["I1", "I2", "N7"]   # face, mid, hot
const COUNT_FIRE := ["R1", "F1", "F2"]
const FIRE_SEEDS := [23.0, 40.0]           # noise offsets chosen on previews: fat, separate tongues

var _p := 0.0
var _c := 0.0
var _army := 0.0
var _hp := 0.0
var _projected := -1.0
var _base := 0.0        # the army before the group shown in the boxes
var _lethal := false
@onready var _power: Label = %Power
@onready var _count: Label = %Count
@onready var _total: Label = %Total
@onready var _army_label: Label = %Army
@onready var _power_box: Control = %PowerBox
@onready var _count_box: Control = %CountBox
@onready var _power_fire: ColorRect = %PowerFire
@onready var _count_fire: ColorRect = %CountFire


func show_squad(p: float, c: float) -> void:
	_p = p
	_c = c
	_base = _army
	_render()


func show_army(army: float, hp: float, projected: float = -1.0) -> void:
	_army = army
	_base = army
	_hp = hp
	_projected = projected
	_render()


## Ticks P and C to the new values over `dur`; the box whose value changes bounces.
func tween_squad(t: Tween, p: float, c: float, dur: float) -> void:
	if p != _p:
		_punch(t, _power_box)
		t.tween_method(func(v: float) -> void:
			_p = roundf(v)
			_render(), _p, p, dur * 0.6)
	if c != _c:
		_punch(t, _count_box)
		t.tween_method(func(v: float) -> void:
			_c = roundf(v)
			_render(), _c, c, dur * 0.6)


func tween_army(t: Tween, from: float, to: float, dur: float) -> void:
	_projected = -1.0
	_punch(t, _army_label)
	t.tween_method(func(v: float) -> void:
		_army = roundf(v)
		_render(), from, to, dur)


## Rest look after a skipped playback: no box left mid-punch.
func reset_fx() -> void:
	for box: Control in [_power_box, _count_box, _army_label]:
		box.scale = Vector2.ONE
	_update_blaze()


func _punch(t: Tween, box: Control) -> void:
	if Settings.get_value("reduce_motion"):
		return
	box.pivot_offset = (box.size / 2.0).floor()
	t.tween_property(box, "scale", Vector2.ONE, PUNCH_TIME).from(PUNCH).set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


func _render() -> void:
	_power.text = Settings.fmt(_p)
	_count.text = Settings.fmt(_c)
	_total.text = "= %s" % Settings.fmt(floorf(_p * _c))
	# A preview (the squad being picked) shows in gold; reaching the HP turns it green.
	var preview := _projected > _army
	var shown := _projected if preview else _army
	_army_label.text = "%s / %s" % [Settings.fmt(shown), Settings.fmt(_hp)]
	var colour := Art.colour("G1") if preview else Art.colour("N7")
	if shown >= _hp and _hp > 0:
		colour = Art.colour("L2")
	_army_label.add_theme_color_override(&"font_color", colour)
	_update_blaze()


## Balatro's burning score: the group in the boxes (on top of the army before it), the army so
## far, or the projected damage reaches the hunter's HP. An empty group never burns.
static func burning(base: float, p: float, c: float, army: float, projected: float, hp: float) -> bool:
	if hp <= 0.0 or p * c <= 0.0:
		return false
	return maxf(maxf(army, projected), base + floorf(p * c)) >= hp


func _update_blaze() -> void:
	var lethal := burning(_base, _p, _c, _army, _projected, _hp)
	_lethal = lethal
	var reach := maxf(maxf(_army, _projected), _base + floorf(_p * _c))
	var heat := clampf(reach / _hp - 1.0, 0.0, 1.0) if lethal else 0.0
	for b in 2:
		var fire: ColorRect = [_power_fire, _count_fire][b]
		fire.visible = lethal
		if lethal:
			_place_fire(fire, [_power_box, _count_box][b], [POWER_FIRE, COUNT_FIRE][b], heat, FIRE_SEEDS[b])


## The fire rect is the box's first child (top level, so the container leaves it alone): it covers
## FIRE_H rows above the box and the box's top outline row, which the fire paints over; nothing
## lower, so the number stays clear.
func _place_fire(fire: ColorRect, box: Control, keys: Array, heat: float, seed: float) -> void:
	fire.size = Vector2(box.size.x, FIRE_H + 1)
	fire.global_position = (box.global_position - Vector2(0, FIRE_H)).round()
	var m := fire.material as ShaderMaterial
	m.set_shader_parameter(&"size_px", fire.size)
	m.set_shader_parameter(&"fire_h", float(FIRE_H))
	m.set_shader_parameter(&"heat", heat)
	m.set_shader_parameter(&"seed", seed)
	m.set_shader_parameter(&"frozen", bool(Settings.get_value("reduce_motion")))
	m.set_shader_parameter(&"col_face", Art.colour(keys[0]))
	m.set_shader_parameter(&"col_mid", Art.colour(keys[1]))
	m.set_shader_parameter(&"col_hot", Art.colour(keys[2]))
	m.set_shader_parameter(&"col_line", Art.colour("N0"))


func _ready() -> void:
	resized.connect(_update_blaze)
