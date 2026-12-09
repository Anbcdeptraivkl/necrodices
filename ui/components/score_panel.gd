class_name ScorePanel
extends PanelContainer
## The squad being picked / scored: Power × Count = strength, and the army line "ARMY a / HP"
## (ART_SPEC §6.2). Shows numbers it is given; playback tweens the displayed values with a
## bounce on the box that changed (counters tick, ART_SPEC §8).
## Like Balatro's burning score, both boxes catch fire while the shown numbers would finish the
## hunter (army before this group + Power × Count ≥ HP): the fire grows out of each box in its
## own colours (baked sprite strips) and rises higher the further the HP is passed (D-P02).

const PUNCH := Vector2(1.3, 1.3)
const PUNCH_TIME := 0.12
const FIRE_H := 10      # rows of fire rect above the box; tips stop 2 short, clear of the panel's top border (FireRoom 8)
const FIRE_WIDTH := 48
const FIRE_FRAMES := 8
const FIRE_RATE := 10.0
const FIRE_SHEETS := ["score_power", "score_bulk"]

var _p := 0.0
var _c := 0.0
var _army := 0.0
var _hp := 0.0
var _projected := -1.0
var _base := 0.0        # the army before the group shown in the boxes
var _lethal := false
var _heat := 0.0
var _clock := 0.0
var _fire_frame := -1
var _forced_frame := false
var _frames: Array[Array] = []
@onready var _power: Label = %Power
@onready var _count: Label = %Count
@onready var _total: Label = %Total
@onready var _army_label: Label = %Army
@onready var _power_box: Control = %PowerBox
@onready var _count_box: Control = %CountBox
@onready var _power_fire: TextureRect = %PowerFire
@onready var _count_fire: TextureRect = %CountFire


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
	if lethal and not _lethal:
		_clock = 0.0
	_lethal = lethal
	_power_fire.visible = lethal
	_count_fire.visible = lethal
	set_process(lethal and not _forced_frame and not Settings.get_value("reduce_motion"))
	if not lethal:
		return
	var reach := maxf(maxf(_army, _projected), _base + floorf(_p * _c))
	_heat = clampf(reach / _hp - 1.0, 0.0, 1.0)
	_place_fire(_power_fire, _power_box)
	_place_fire(_count_fire, _count_box)
	_show_frame(int(_clock * FIRE_RATE), _heat)


func _place_fire(fire: TextureRect, box: Control) -> void:
	fire.size = Vector2(box.size.x, FIRE_H + 1)
	fire.global_position = (box.global_position - Vector2(0, FIRE_H)).round()


func _show_frame(frame: int, heat: float) -> void:
	var index := roundi(clampf(heat, 0.0, 1.0) * 2.0) * FIRE_FRAMES + frame % FIRE_FRAMES
	if index == _fire_frame:
		return
	_fire_frame = index
	_power_fire.texture = _frames[0][index]
	_count_fire.texture = _frames[1][index]


func _process(delta: float) -> void:
	_clock += delta
	_show_frame(int(_clock * FIRE_RATE), _heat)


## Capture tooling uses discrete frames, with an optional heat override.
func capture_blaze(frame: int, heat: float) -> void:
	_forced_frame = true
	set_process(false)
	_show_frame(frame, _heat if heat < 0.0 else heat)


func _ready() -> void:
	# Build and upload the small atlases before the first lethal pick, during scene entry.
	for name: String in FIRE_SHEETS:
		var frames: Array[Texture2D] = []
		for i in FIRE_FRAMES * 3:
			frames.append(Art.vfx(name, FIRE_WIDTH, i))
		_frames.append(frames)
	_show_frame(0, 0.0)
	set_process(false)
	resized.connect(_update_blaze)
