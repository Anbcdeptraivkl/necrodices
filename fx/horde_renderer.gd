class_name HordeRenderer
extends Node2D
## Draws the army on the battlefield (GAME_SPEC §11): one column per squad, left → right.
## Horde squads show their Count as soldiers (linear to 12, log beyond, cap 40); render tiers
## by total visible (≤60 full 16×16 sprites, ≤240 8×8 minis, else 240 minis + LEGION banners).
## Special groups use one outlined body, scaled by Bulk around a fixed bottom-centre pivot.
## Jitter is seeded by group index and affects placement only.
## Sprite pools are allocated once; nothing is instantiated during playback.
## Pure view: it shows counts it is given and never reads the model.

const POOL := 260
const FULL_LIMIT := 60
const MINI_LIMIT := 240
const IDLE_FPS := 3.0

var db: ContentDb
var area := Vector2(224, 140)
## Per squad: {unit, elements, count (true), display, visible}
var groups: Array[Dictionary] = []
var reduce_motion := false

var _sprites: Array[Sprite2D] = []
var _assign: Array = []          # squad index -> Array[int] sprite indices
var _base_pos: PackedVector2Array = []
var _phase: PackedFloat32Array = []
var _sprite_group: PackedInt32Array = []
var _tier := 0                   # 0 full, 1 minis, 2 legion
var _time := 0.0
var _banners: Node2D
var _outlined := {}
var _idle_frame := PackedInt32Array()


func _ready() -> void:
	for i in POOL:
		_sprites.append(_new_sprite())
	_banners = Node2D.new()
	_banners.draw.connect(_draw_banners)
	add_child(_banners)
	_idle_frame.resize(POOL)
	_base_pos.resize(POOL)
	_phase.resize(POOL)
	_sprite_group.resize(POOL)


func _new_sprite() -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.visible = false
	add_child(s)
	return s


## GAME_SPEC §11 (horde squads)
static func visible_for(count: float) -> int:
	if count <= 0.0:
		return 0
	if count <= 12.0:
		return int(ceilf(count))
	return mini(12 + int(floor(6.0 * log(count / 12.0) / log(2.0))), 40)


func clear_army() -> void:
	groups.clear()
	_relayout()


func add_group(unit_id: String, elements: PackedStringArray, count: float) -> Array[Sprite2D]:
	groups.append({"unit": unit_id, "elements": elements, "count": count, "display": db.display_of(unit_id),
		"visible": 0})
	return _relayout()


## Sets one squad's true Count; returns the sprites that just appeared (for a pop tween).
func set_count(gi: int, count: float) -> Array[Sprite2D]:
	groups[gi]["count"] = count
	return _relayout()


func relayout() -> void:
	_relayout()


func group_sprites(gi: int) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	if gi < _assign.size():
		for i: int in _assign[gi]:
			out.append(_sprites[i])
	return out


## One hover / tap target per group, including groups rendered with many minis.
func group_rect(gi: int) -> Rect2:
	var bounds := Rect2()
	for sprite in group_sprites(gi):
		var box := Rect2(sprite.position + sprite.offset * sprite.scale, sprite.texture.get_size() * sprite.scale)
		bounds = bounds.merge(box) if bounds.has_area() else box
	return bounds


func all_sprites() -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for s in _sprites:
		if s.visible:
			out.append(s)
	return out


## Resting position of a sprite (tweens return here; skip snaps here).
func rest_position(s: Sprite2D) -> Vector2:
	return _base_pos[_sprites.find(s)]


func reset_pose() -> void:
	for i in POOL:
		var s := _sprites[i]
		s.scale = Vector2.ONE
		s.modulate = Color.WHITE
		s.position = _base_pos[i]
	_relayout()


func _relayout() -> Array[Sprite2D]:
	var before := {}
	for s in _sprites:
		if s.visible:
			before[s] = true
	var counts: Array[int] = []
	var total := 0
	for g in groups:
		var v := visible_for(g["count"]) if g["display"] == "horde" else 1
		counts.append(v)
		total += v
	_tier = 0 if total <= FULL_LIMIT else (1 if total <= MINI_LIMIT else 2)
	if _tier == 2:
		counts = _scale_counts(counts, MINI_LIMIT)
	_assign.clear()
	var next := 0
	var columns := _columns(counts)
	for gi in groups.size():
		var ids: Array[int] = []
		if groups[gi]["display"] == "horde":
			next = _place_horde(gi, counts[gi], columns[gi], next, ids)
		elif next < POOL:
			_place_single(gi, columns[gi], next)
			ids.append(next)
			next += 1
		_assign.append(ids)
		groups[gi]["visible"] = counts[gi]
	for i in range(next, POOL):
		_sprites[i].visible = false
	_banners.queue_redraw()
	var appeared: Array[Sprite2D] = []
	for i in next:
		if not before.has(_sprites[i]):
			appeared.append(_sprites[i])
	return appeared


func _place_horde(gi: int, n: int, col: Rect2, next: int, ids: Array[int]) -> int:
	var cell := Vector2(11, 12) if _tier == 0 else Vector2(7, 7)
	var sprite_size := 16 if _tier == 0 else 8
	var per_row := maxi(1, int(col.size.x / cell.x))
	var rng := RandomNumberGenerator.new()
	rng.seed = gi * 7919 + 13
	for k in n:
		if next >= POOL:
			break
		var row := k / per_row
		var c := k % per_row
		var x := col.position.x + c * cell.x + rng.randi_range(-1, 1) + (row % 2) * floorf(cell.x / 2.0)
		var y := area.y - sprite_size - row * cell.y + rng.randi_range(-1, 1)
		_place(next, gi, Vector2(roundf(x + sprite_size / 2.0), roundf(maxf(12.0, y) + sprite_size)))
		ids.append(next)
		next += 1
	return next


static func special_size(bulk: float) -> float:
	return 32.0 * minf(2.0, 1.0 + maxf(0.0, bulk) * 0.01)


func _place_single(gi: int, col: Rect2, i: int) -> void:
	var extent := floorf(minf(special_size(groups[gi]["count"]), minf(col.size.x, area.y - 4.0)))
	var anchor := Vector2(roundf(col.get_center().x), floorf(area.y - 2.0))
	_place(i, gi, anchor, maxf(1.0, extent))


func _place(i: int, gi: int, anchor: Vector2, extent: float = 0.0) -> void:
	var s := _sprites[i]
	var outlined := extent > 0.0
	s.texture = _texture(groups[gi], 0)
	var size := s.texture.get_size()
	var rim := 1.0 if outlined else 0.0
	s.offset = Vector2(-size.x * 0.5, -size.y + rim)
	s.scale = Vector2.ONE * (extent / size.x) if outlined else Vector2.ONE
	s.position = anchor
	s.visible = true
	_base_pos[i] = anchor
	_sprite_group[i] = gi
	_idle_frame[i] = 0
	_phase[i] = fmod(float(i) * 0.37, 1.0)


func _texture(g: Dictionary, f: int) -> Texture2D:
	if g["display"] == "horde":
		return Art.unit(g["unit"], f, g["elements"]) if _tier == 0 else Art.mini(db, g["unit"], f, g["elements"])
	var key := "%s:%d" % [g["unit"], f]
	if not _outlined.has(key):
		var frame := Art.unit(g["unit"], f, g["elements"]) as AtlasTexture
		var source := frame.atlas.get_image().get_region(Rect2i(frame.region))
		var size := source.get_size()
		var rim := Image.create(size.x + 2, size.y + 2, false, Image.FORMAT_RGBA8)
		var kind: String = db.units[g["unit"]]["kind"]
		var tint := Art.colour({"ELITE": "I1", "RITUAL": "L1", "PARADE": "N6", "LEGEND": "G1"}.get(kind, "G1"))
		for y in size.y:
			for x in size.x:
				if source.get_pixel(x, y).a <= 0.0:
					continue
				var p := Vector2i(x + 1, y + 1)
				for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					rim.set_pixelv(p + dir, tint)
		rim.blit_rect_mask(source, source, Rect2i(Vector2i.ZERO, size), Vector2i.ONE)
		_outlined[key] = ImageTexture.create_from_image(rim)
	return _outlined[key]


## Allocate real sprite widths before spreading hordes over the remaining space.
func _columns(counts: Array[int]) -> Array[Rect2]:
	var widths: Array[float] = []
	var desired := 0.0
	var horde_weight := 0.0
	for gi in counts.size():
		var horde: bool = groups[gi]["display"] == "horde"
		var width := clampf(14.0 * sqrt(maxi(1, counts[gi])), 20.0, 54.0) if horde \
			else special_size(groups[gi]["count"]) + 2.0
		widths.append(width)
		desired += width
		if horde:
			horde_weight += width
	var available := maxf(1.0, area.x - 4.0)
	var extra := maxf(0.0, available - desired) if horde_weight >= 54.0 else 0.0
	var shrink := minf(1.0, available / maxf(desired, 1.0))
	var x := floorf((area.x - (desired + extra) * shrink) * 0.5)
	var out: Array[Rect2] = []
	for gi in widths.size():
		var width := widths[gi] * shrink
		if horde_weight > 0.0 and groups[gi]["display"] == "horde":
			width += extra * widths[gi] / horde_weight
		out.append(Rect2(x, 0.0, maxf(1.0, width - 2.0), area.y))
		x += width
	return out


static func _scale_counts(counts: Array[int], limit: int) -> Array[int]:
	var total := 0
	for v in counts:
		total += v
	var out: Array[int] = []
	for v in counts:
		out.append(maxi(1, int(floor(float(v) * limit / total))))
	return out


func _process(delta: float) -> void:
	if reduce_motion:
		return
	_time += delta
	for i in POOL:
		var s := _sprites[i]
		if not s.visible:
			continue
		var frame := int(_time * IDLE_FPS + _phase[i] * 2.0) % 2
		if frame != _idle_frame[i]:
			_idle_frame[i] = frame
			s.texture = _texture(groups[_sprite_group[i]], frame)


func _draw_banners() -> void:
	if _tier < 2:
		return
	var banner := Art.tex("res://assets/sprites/units/legion_banner.png")
	for gi in groups.size():
		var ids: Array = _assign[gi]
		var g := groups[gi]
		if g["display"] == "horde" and not ids.is_empty():
			var pos := _base_pos[ids[0]] - Vector2(8, 22)
			_banners.draw_texture(banner, pos)
			_banners.draw_texture(Art.mini(db, g["unit"], 0, g["elements"]), pos + Vector2(4, 2))
