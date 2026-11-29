extends Node
## Screenshot runner (skill godot-debugging-testing): builds a known state from a preset,
## waits for layout and animation to settle, saves the viewport as PNG, quits.
##   godot --path . --resolution 960x540 res://scenes/dev/capture.tscn -- --preset=encounter --out=captures/x.png
## Presets are rows in PRESETS; a missing situation is a new row, not a new branch.
## Battle presets: `enemy` / `rules` force the hunter of the battle (art review; `--enemy=<ID>` on the
## command line overrides a preset's hunter, its rules follow the enemy row); `squads` summons played by the balance bot's pick through the screen's own
## handlers; `pick` leaves the last pick unsummoned; `roll` presses ROLL; `wait` = seconds of
## playback before the shot (`--wait=<s>` overrides it; `--time_scale=0.1` slows the game so a
## 0.1 s punch can be caught). `--frames=N` records N frame-exact shots of the burning score
## (`--heat=<0..1>` overrides its heat). Saves go to user://sav_capture.

const PRESETS := {
	"title": {"screen": "title"},
	"title_hover": {"screen": "title", "hover": "NewRun"},
	"map_tip_codex": {"screen": "night_map", "seed": "CAPTURE1", "hover": "Codex", "wait": 0.8},
	"night_map": {"screen": "night_map", "seed": "CAPTURE1"},
	"cup": {"screen": "encounter", "seed": "CAPTURE1", "relics": ["RATTLE_DRUM", "EMBER_JAR"]},
	"encounter": {"screen": "encounter", "seed": "CAPTURE1", "relics": ["RATTLE_DRUM", "EMBER_JAR", "CROWN_OF_THE_LICH"],
		"consumables": ["ELIXIR_FIRE", "AMBER"], "squads": 2, "pick": true, "wait": 6.0},
	"rolling": {"screen": "encounter", "seed": "CAPTURE1", "roll": true, "wait": 0.45},
	"summoning": {"screen": "encounter", "seed": "CAPTURE3", "squads": 1, "wait": 1.1,
		"relics": ["RATTLE_DRUM", "HYBRID_VIGOR", "GRAVEDIGGER_LAMP"], "dice": 6},
	"summon_8": {"screen": "encounter", "seed": "CAPTURE4", "squads": 1, "dice": 8, "runes": true, "wait": 0.9,
		"relics": ["EMBER_JAR", "MOSS_CHARM", "LIGHTNING_ROD"]},
	"summon_relics": {"screen": "encounter", "seed": "CAPTURE1", "squads": 1, "wait": 2.0,
		"relics": ["EMBER_JAR", "MOSS_CHARM", "GRAVEDIGGER_LAMP", "LIGHTNING_ROD"], "dice": 6},
	"boss": {"screen": "encounter", "seed": "CAPTURE2", "night": 8, "encounter": 2, "squads": 2, "pick": true,
		"relics": ["BONE_PILE", "BLOOD_MOON", "TACTICIAN_SKULL", "WISP_JAR", "GRAVEDIGGER_LAMP"], "dice": 8, "wait": 6.0},
	"horde": {"screen": "encounter", "seed": "CAPTURE4", "squads": 3, "levels": 6, "dice": 8, "runes": true, "pick": true,
		"relics": ["MOSS_CHARM", "CROWN_OF_THE_LICH", "GRAVEDIGGER_LAMP", "SPIRIT_BOARD", "TRIO_TOTEM"], "wait": 9.0},
	"result": {"screen": "encounter", "seed": "CAPTURE5", "squads": 1, "dice": 6, "hp": 0.01, "wait": 6.0, "attack": true,
		"relics": ["EMBER_JAR", "TRIO_TOTEM"]},
	"charge": {"screen": "encounter", "seed": "CAPTURE5", "squads": 1, "dice": 6, "hp": 0.01, "wait": 2.75, "attack": true,
		"relics": ["EMBER_JAR", "TRIO_TOTEM"]},
	"shop": {"screen": "shop", "seed": "CAPTURE5", "relics": ["RATTLE_DRUM", "OVERGROWTH"], "money": 23,
		"consumables": ["IRON_DRAUGHT"], "dice": 7, "runes": true, "gear": ["GRAVE_BELL", "LOADED_CUP"]},
	"shop_tip": {"screen": "shop", "seed": "CAPTURE5", "money": 23, "hover": "Gear", "wait": 0.8},
	# Burning score (D-P02): the picked group would finish the hunter.
	"blaze": {"screen": "encounter", "seed": "CAPTURE1", "squads": 1, "pick": true, "hp": 0.1, "wait": 1.0},
	"blaze_big": {"screen": "encounter", "seed": "CAPTURE1", "squads": 1, "pick": true, "hp": 0.04, "wait": 1.0},
	# Pressed button (ART_SPEC §7): the slab sinks 2 px; `title_hover` shows the hovered one.
	"title_press": {"screen": "title", "hover": "HowToPlay", "press": true, "wait": 0.5},
	"shop_coffer": {"screen": "shop", "seed": "CAPTURE7", "money": 23, "coffer": "COFFER_POTION_JUMBO"},
	"codex": {"screen": "night_map", "seed": "CAPTURE1", "overlay": "run_info", "levels": 2},
	"codex_units": {"screen": "night_map", "seed": "CAPTURE1", "overlay": "run_info", "page": "units"},
	"codex_trinkets": {"screen": "night_map", "seed": "CAPTURE1", "overlay": "run_info", "page": "trinkets"},
	"codex_runes": {"screen": "night_map", "seed": "CAPTURE1", "overlay": "run_info", "page": "runes"},
	"end": {"screen": "end", "seed": "CAPTURE6"},
	"dice_chart": {"screen": "dice_chart"},
	"hunter": {"screen": "encounter", "seed": "CAPTURE2", "night": 3, "encounter": 2, "enemy": "BOSS_BELL_RINGER",
		"rules": ["BELL_RINGER"], "wait": 1.0},
	"hunter_enraged": {"screen": "encounter", "seed": "CAPTURE2", "night": 8, "encounter": 2,
		"enemy": "BOSS_BELL_RINGER", "rules": ["BELL_RINGER", "ENRAGED"], "wait": 1.0},
	"hunter_pose_hurt": {"screen": "encounter", "seed": "CAPTURE2", "night": 3, "encounter": 2,
		"enemy": "BOSS_BELL_RINGER", "rules": ["BELL_RINGER"], "pose": "hurt", "wait": 1.0},
	"hunter_hurt": {"screen": "encounter", "seed": "CAPTURE5", "enemy": "BOSS_BELL_RINGER", "rules": ["BELL_RINGER"],
		"squads": 1, "dice": 6, "hp": 0.01, "attack": true, "wait": 2.4},
	# Crowd tiers (§4.4): one group per mini; > 60 visible soldiers draw minis, > 240 add LEGION banners.
	"crowd": {"screen": "encounter", "seed": "CAPTURE1", "army": 100, "wait": 1.0},
	"crowd_legion": {"screen": "encounter", "seed": "CAPTURE1", "army": 400, "wait": 1.0},
}
const CROWD_UNITS := ["SKELETON_WARRIOR", "FIRE_IMP", "FROST_BAT", "PUMPKINLING", "VOLT_GHOST", "HAUNTED_ARMOR", "WISP"]

var _args := {}
var _overrides := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):  # screenshot.cmd also forwards its positional arguments
			continue
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_detach.call_deferred()


func _detach() -> void:
	var tree := get_tree()
	var placeholder := Node.new()
	tree.root.add_child(placeholder)
	tree.current_scene = placeholder
	reparent(tree.root)
	_capture.call_deferred()


func _capture() -> void:
	var game := get_node("/root/Game")
	var db := ContentDb.new()
	db.load_all()
	game.db = db
	game.store = SaveStore.new("user://sav_capture")
	game.profile = game.store.load_profile()
	game.profile["tutorial"] = {"tut_first_roll": true, "tut_first_summon": true, "tut_first_shop": true}
	var preset: Dictionary = PRESETS[_args.get("preset", "title")].duplicate()
	if _args.has("enemy"):
		if not db.enemies.has(_args["enemy"]):
			push_error("capture: unknown enemy %s" % _args["enemy"])
			get_tree().quit(1)
			return
		var rule: Variant = db.enemies[_args["enemy"]]["rule"]
		preset["enemy"] = _args["enemy"]
		preset["rules"] = [rule] if rule != null else []
	Engine.time_scale = float(_args.get("time_scale", 1.0))
	if _args.has("art"):
		_override_art(_args["art"])
	await _build(game, db, preset)
	if preset.get("pose", "") == "hurt":  # hold the hunter's hurt frame (art review, no timing luck)
		await get_tree().process_frame
		get_tree().current_scene.find_child("Stage", true, false).set(&"_hurt", true)
	if preset.has("army"):  # every horde mini on the field at once (art review)
		await get_tree().process_frame
		var horde: HordeRenderer = get_tree().current_scene.find_child("Horde", true, false)
		var units: Array = Array(_args["units"].split(",")) if _args.has("units") else CROWD_UNITS  # --units=A,B
		for unit: String in units:
			horde.add_group(unit, PackedStringArray(["FIRE", "ICE"] if unit == "WISP" else []),
					float(_args.get("army", preset["army"])))
	if preset.has("hover"):
		var target: Control = null
		for i in 30:  # the scene change is deferred: wait until the target exists
			await get_tree().process_frame
			var scene := get_tree().current_scene
			target = scene.find_child(preset["hover"], true, false) if scene != null else null
			if target != null:
				break
		var motion := InputEventMouseMotion.new()
		motion.position = target.get_global_rect().get_center() * Vector2(get_window().size) / get_viewport().get_visible_rect().size
		Input.parse_input_event(motion)
		get_viewport().warp_mouse(target.get_global_rect().get_center())  # tooltips sit at the pointer
		if preset.get("press", false):  # hold the button down: nothing fires before the release
			await get_tree().process_frame
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			down.position = motion.position
			Input.parse_input_event(down)
	await get_tree().create_timer(float(_args.get("wait", preset.get("wait", 0.6)))).timeout
	var out := (_args.get("out", "captures/capture.png") as String).replace("\\", "/")
	if not out.is_absolute_path():
		out = ProjectSettings.globalize_path("res://" + out)
	var status := DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	if status == OK:
		if _args.has("frames"):
			status = await _record(out, int(_args["frames"]))
		else:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			status = img.save_png(out)
			if status == OK:
				print("captured %s %s" % [out, img.get_size()])
	if status != OK:
		push_error("capture: cannot write %s (%s)" % [out, error_string(status)])
	get_tree().quit(0 if status == OK else 1)


## `--frames=N`: N shots of the burning score, one per 0.1 s step of its clock (set directly, so no
## step is skipped or doubled); `--heat=<0..1>` overrides its heat. Saved as <out>_000.png ...
func _record(out: String, frames: int) -> Error:
	var fires: Array[ShaderMaterial] = []
	for fire_name in ["PowerFire", "CountFire"]:
		var node := get_tree().current_scene.find_child(fire_name, true, false) as CanvasItem
		if node != null and node.material is ShaderMaterial:
			fires.append(node.material)
	for k in frames:
		for m in fires:
			m.set_shader_parameter(&"clock", k * 0.1 + 0.05)
			if _args.has("heat"):
				m.set_shader_parameter(&"heat", float(_args["heat"]))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var path := "%s_%03d.png" % [out.trim_suffix(".png"), k]
		var status := get_viewport().get_texture().get_image().save_png(path)
		if status != OK:
			return status
	print("recorded %d frames to %s_*.png" % [frames, out.trim_suffix(".png")])
	return OK


## `--art=<dir>`: shows proposed art in the game without writing assets/ (ART_SPEC §9.4). Every
## PNG under <dir>, laid out like assets/, replaces the texture at its res://assets path for this
## run: the theme's style boxes are re-pointed and later loads come from the resource cache.
func _override_art(dir: String) -> void:
	var base := ProjectSettings.globalize_path("res://") + dir
	var swapped := {}
	for rel in _png_files(base, ""):
		swapped["res://assets/" + rel] = ImageTexture.create_from_image(Image.load_from_file(base + "/" + rel))
	if swapped.is_empty():
		push_error("capture: no PNG under %s" % dir)
		get_tree().quit(1)
		return
	var theme := ThemeDB.get_project_theme()
	for type in theme.get_stylebox_type_list():
		for box_name in theme.get_stylebox_list(type):
			var box := theme.get_stylebox(box_name, type) as StyleBoxTexture
			if box != null and box.texture != null and swapped.has(box.texture.resource_path):
				box.texture = swapped[box.texture.resource_path]
	for path: String in swapped:
		swapped[path].take_over_path(path)
	Art._cache.clear()
	_overrides = swapped  # the resource cache does not keep them alive
	print("capture: %d art files overridden from %s" % [swapped.size(), dir])


func _png_files(base: String, rel: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(base + "/" + rel)
	if dir == null:
		return out
	for d in dir.get_directories():
		out.append_array(_png_files(base, rel.path_join(d)))
	for f in dir.get_files():
		if f.ends_with(".png") and not f.begins_with("_"):  # _*.png are review boards
			out.append(rel.path_join(f))
	return out


func _build(game: Node, db: ContentDb, p: Dictionary) -> void:
	if p["screen"] == "title":
		game.goto("title")
		return
	if p["screen"] == "dice_chart":
		_dice_chart()
		return
	var run := RunFlow.new_run(db, p.get("seed", "CAPTURE"))
	game.run = run
	for id: String in p.get("relics", []):
		run.relics.append(RelicInstance.new(id))
	for id: String in p.get("consumables", []):
		run.consumables.append(id)
	while run.dice.size() < int(p.get("dice", 5)):
		run.dice.append(ShopState.new_die(db, run))
	if p.get("runes", false):
		for d in run.dice.size():
			run.dice[d].faces[1 + d % 5].rune = RulesRegistry.RUNES[d % RulesRegistry.RUNES.size()]
	run.money = int(p.get("money", run.money))
	for id: String in p.get("gear", []):
		run.equipment.append(id)
	if p.has("levels"):
		for c in db.combo_order:
			run.levels[c] = int(p["levels"])
	if p.has("night"):
		run.night = int(p["night"])
		NightGen.generate(db, run)
	run.encounter_index = int(p.get("encounter", 0))
	match p["screen"]:
		"night_map":
			game.goto("night_map")
			if p.has("overlay"):
				await get_tree().process_frame
				await get_tree().process_frame
				var host: OverlayHost = get_tree().current_scene.get_node("%Overlays")
				var o: Control = (load("res://scenes/overlays/%s.tscn" % p["overlay"]) as PackedScene).instantiate()
				host.push(o)
				o.call(&"setup", db, run)
				if p.has("page"):
					o.call(&"show_page", p["page"])
		"shop":
			run.shop = ShopState.open(db, run)
			run.phase = RunState.Phase.SHOP
			if p.has("coffer"):
				run.shop.coffers[0] = {"id": p["coffer"], "price": 6, "sold": false}
				run.shop.buy_coffer(db, run, 0)
			game.goto("shop")
		"end":
			run.phase = RunState.Phase.GAME_OVER
			run.stats["best_damage"] = 1234567.0
			run.record_summon("LICH", 5000.0)
			game.goto("end")
		"encounter":
			var entry: Dictionary = run.night_plan[run.encounter_index]
			if p.has("enemy"):
				entry["enemy"] = p["enemy"]
				entry["rules"] = p.get("rules", [])
			entry["hp"] = float(entry["hp"]) * float(p.get("hp", 1000.0 if p.has("squads") else 1.0))
			game.start_encounter()
			await get_tree().process_frame
			await get_tree().process_frame
			_play(game.encounter, get_tree().current_scene, SimBot.new(db), p)


## Summons through the screen's handlers so the playback runs exactly as in play.
func _play(enc: EncounterState, screen: Node, bot: SimBot, p: Dictionary) -> void:
	var squads := int(p.get("squads", 0))
	for t in squads:
		enc.roll()
		enc.picked = bot.best_pick(enc)
		if t == squads - 1 and p.get("pick", false):
			enc.changed.emit()
			return
		screen.call(&"_on_summon")
	if p.get("roll", false):
		screen.call(&"_on_roll")
	if p.get("attack", false):
		screen.call(&"_do_attack")


## Art review sheet: every rune body (rows) with every element glyph and points badge (columns),
## a picked and a shackled die, then the same faces as 16×16 tiles. Built from the game's own
## DieView / FaceTile, so overlaps show exactly as in play.
func _dice_chart() -> void:
	const COLS := [["BONE", 6], ["FIRE", 1], ["ICE", 2], ["LEAF", 3], ["VOLT", 4], ["METAL", 5], ["FIRE", 9]]
	var runes: Array[String] = [""]
	for r in RulesRegistry.RUNES:
		runes.append(r)
	var bg := ColorRect.new()
	bg.color = Art.colour("N1")
	bg.size = Vector2(480, 270)
	get_tree().root.add_child(bg)
	var heads: Array = []
	for c: Array in COLS:
		heads.append("%s%d" % [String(c[0]).substr(0, 1), c[1]])
	heads.append_array(["PICK", "SHKL"])
	for k in heads.size():
		_chart_label(bg, heads[k], Vector2(52 + k * 26, 4))
	for k in COLS.size():
		_chart_label(bg, heads[k], Vector2(296 + k * 22, 4))
	var die_scene: PackedScene = load("res://ui/components/die_view.tscn")
	for r in runes.size():
		var rune: String = runes[r]
		var y := 16 + r * 27
		_chart_label(bg, rune if rune != "" else "PLAIN", Vector2(4, y + 7))
		for k in COLS.size() + 2:
			var c: Array = COLS[k] if k < COLS.size() else ["FIRE", 3]
			var face := Face.new(c[0], c[1], rune)
			var d: DieView = die_scene.instantiate()
			d.mouse_filter = Control.MOUSE_FILTER_IGNORE
			d.position = Vector2(52 + k * 26, y)
			bg.add_child(d)
			d.show_state(face, k == COLS.size(), k == COLS.size() + 1, false)
			if k < COLS.size():
				var tile := FaceTile.new()
				tile.position = Vector2(296 + k * 22, y + 4)
				bg.add_child(tile)
				tile.show_face(face, 0, k)


func _chart_label(parent: Control, text: String, at: Vector2) -> void:
	var l := Label.new()
	l.text = text
	l.position = at
	l.add_theme_color_override(&"font_color", Art.colour("N5"))
	parent.add_child(l)
