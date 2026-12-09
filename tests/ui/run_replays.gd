extends RefCounted
## Seeded playthroughs driven by the scene controls. The bot only chooses dice.
## Each replay has a fixed encounter limit and logs the seed, damage and HP for repro.

const ROLES := ["MOB", "CHAMPION", "BOSS"]
const NAME_COLOURS := {"MOB": "N7", "CHAMPION": "I2", "BOSS": "G1"}

var _tree: SceneTree
var _check: Callable
var _bot: SimBot
var _context := ""
var _watch_playback := false


func _init(tree: SceneTree, check: Callable) -> void:
	_tree = tree
	_check = check
	_bot = SimBot.new(Game.db)


func early_nights() -> void:
	await _play("SIM1", 6, 1.0)


func through_victory() -> void:
	await _play("UIREEL08", int(Game.db.curve["nights"]) * ROLES.size(), 0.02)


func _play(seed: String, battles: int, hp_mult: float) -> void:
	Game.new_run(seed)
	Game.run.debug_hp_mult = hp_mult
	await _frames()
	for i in battles:
		var night := int(i / ROLES.size()) + 1
		var role: String = ROLES[i % ROLES.size()]
		_watch_playback = hp_mult == 1.0 and i == 0
		_context = "%s Night %d %s" % [seed, night, role]
		if not _expect(_tree.current_scene.name == "NightMap" and Game.run.night == night
				and Game.run.current_encounter()["role"] == role, "Night Map points to the next battle"):
			return
		var map := _tree.current_scene
		var entry := Game.run.current_encounter()
		var card := map.get_node("%Cards").get_child(Game.run.encounter_index)
		_check_hunter_name(card.get_node("%Name"), entry)
		_press(map, "%Fight")
		await _frames()
		if not _expect(_tree.current_scene.name == "Encounter", "Fight opens Battle"):
			return
		if not await _battle(_tree.current_scene):
			return
		if Game.run.phase == RunState.Phase.VICTORY:
			if _expect(i + 1 == battles and _tree.current_scene.name == "End" and not Game.store.has_run(),
					"last boss opens Victory and clears Continue"):
				var title: Label = _tree.current_scene.get_node("%Title")
				_expect(title.text == Game.db.text("title_victory"), "end screen presents Victory")
			return
		if not _expect(_tree.current_scene.name == "Shop", "Spoils opens Crypt Market"):
			return
		await _market(i, hp_mult == 1.0)
	if hp_mult != 1.0:
		_expect(false, "run reached the battle limit without Victory")


func _battle(screen: Node) -> bool:
	var enc: EncounterState = Game.encounter
	_check_hunter_name(screen.get_node("%EnemyName"), enc.entry)
	_expect(screen.get_node_or_null("%Aura") == null, "battlefield has no hunter aura")
	while enc.summons_left > 0:
		_press(screen, "%Roll")
		await _finish_playback(screen)
		if not _expect(enc.phase == EncounterState.Phase.PICK, "Roll opens the pick"):
			return false
		if not await _summon(screen, enc):
			return false
		if enc.army_resolution().damage >= enc.hp:
			break
	var money: int = Game.run.money
	var damage := enc.army_resolution().damage
	print("REPLAY %s damage=%.0f hp=%.0f summons_left=%d" % [_context, damage, enc.hp, enc.summons_left])
	_press(screen, "%Attack")
	await _finish_playback(screen)
	if not _expect(enc.phase == EncounterState.Phase.DONE and enc.win and enc.resolution.damage == damage,
			"Attack resolves at the projected army damage and wins"):
		if enc.phase == EncounterState.Phase.DONE:
			await _tree.create_timer(0.85).timeout
			await _frames()
		return false
	var hp_bar: HpBar = screen.get_node("%HpBar")
	_expect(is_zero_approx(hp_bar.shown_hp), "winning playback leaves zero HP on screen")
	_expect(is_zero_approx(hp_bar.projected), "resolved battle leaves no future HP projection")
	_expect(Game.run.money == money + Economy.total(Game.last_spoils), "Spoils credited once")
	var bonus := Game.last_spoils.filter(func(line: Dictionary) -> bool: return line["key"] == "spoils_unused_summons")
	if enc.summons_left > 0:
		_expect(not bonus.is_empty() and int(bonus[0]["amount"])
			== enc.summons_left * int(Game.db.economy["unused_summon_bonus"]), "early Attack pays unused summons")
	var spoils := screen.get_node("%Overlays").find_child("Spoils", true, false)
	if not _expect(spoils != null, "Spoils overlay opens after playback"):
		return false
	_press(spoils, "%Continue")
	await _frames()
	return true


func _check_hunter_name(title: Label, entry: Dictionary) -> void:
	var enraged: bool = entry["rules"].has("ENRAGED")
	var colour_key: String = "R1" if enraged else NAME_COLOURS[entry["role"]]
	_expect(title.get_theme_color(&"font_color") == Art.colour(colour_key), "hunter title shows its rank")
	if enraged:
		var prefix: String = Game.db.boss_rules["ENRAGED"]["name"] + " "
		_expect(title.text.begins_with(prefix) and not title.text.begins_with(prefix + "The "),
			"Enraged title uses the prefix without a leading article")
	else:
		_expect(title.text == Game.db.enemies[entry["enemy"]]["name"], "ordinary hunter uses the base title")


func _summon(screen: Node, enc: EncounterState) -> bool:
	var best := _bot.best_pick(enc)
	while enc.rerolls_left > 0:
		var again := _bot.reroll_set(enc)
		_pick(screen, best)
		var preview := enc.preview()
		if again.is_empty() or preview == null or int(Game.db.combos[preview.combo]["rank"]) \
				>= int(Game.db.combos["TRIO"]["rank"]):
			break
		_pick(screen, best)
		_pick(screen, again)
		await _frames()
		var before := enc.rerolls_left
		_press(screen, "%Reroll")
		await _finish_playback(screen)
		if not _expect(enc.rerolls_left == before - 1 and enc.picked.is_empty(), "Reroll spends one and clears the pick"):
			return false
		best = _bot.best_pick(enc)
	if enc.picked.is_empty():
		_pick(screen, best)
	await _frames()
	var count := enc.squads.size()
	_press(screen, "%Summon")
	await _finish_playback(screen)
	return _expect(enc.squads.size() == count + 1 and enc.phase == EncounterState.Phase.AWAIT_ROLL,
		"Summon adds exactly one group and returns to Roll / Attack")


func _market(battle: int, exercise_resume: bool) -> void:
	var screen := _tree.current_scene
	_expect(Game.run.shop.reroll_count == 0, "market reroll escalation resets per visit")
	if battle == 5:
		var hp_override: float = Game.run.debug_hp_mult
		await _resume_open_coffer(screen)
		if Game.run != null:
			Game.run.debug_hp_mult = hp_override
		if not _expect(_tree.current_scene.name == "Shop", "Continue returned to Crypt Market"):
			return
		screen = _tree.current_scene
	if exercise_resume and battle == 1:
		var before: int = Game.run.money
		var cost: int = Game.run.shop.reroll_cost(Game.db, Game.run)
		_expect(_press(screen, "%Reroll"), "market reroll is affordable")
		await _frames()
		_expect(Game.run.shop.reroll_count == 1 and Game.run.money == before - cost, "paid for a market reroll")
	for card: ShopCard in screen.get_node("%Cards").get_children():
		var item: Dictionary = Game.run.shop.cards[card.slot]
		if item["kind"] == ShopState.KIND_GEM:
			_press(card, "%Use")
		elif item["kind"] == ShopState.KIND_DIE or (item["kind"] == ShopState.KIND_RELIC
				and (battle >= 5 or Game.run.relics.size() < Game.run.relic_slots(Game.db) - 1)):
			_press(card, "%Buy")
		await _frames()
	_press(screen.get_node("%Gear"), "%Buy")
	await _frames()
	var saved: RunState = Game.store.load_run()
	_expect(saved != null and _snapshot(saved) == _snapshot(Game.run), "market changes saved")
	_press(screen, "%Next")
	await _frames()


func _resume_open_coffer(screen: Node) -> void:
	var card: ShopCard = screen.get_node("%Coffers").get_child(0)
	if not _expect(_press(card, "%Buy"), "can open the first Night 3 trinket coffer"):
		return
	await _frames()
	if not _expect(not Game.run.shop.open_coffer.is_empty(), "coffer purchase generated choices"):
		return
	var saved := _snapshot(Game.run)
	Game.abandon_to_title()
	await _frames()
	Game.run = null
	_press(_tree.current_scene, "%Continue")
	await _frames(6)
	if not _expect(Game.run != null and _snapshot(Game.run) == saved, "Continue restores paid coffer and RNG"):
		return
	var coffer := _tree.current_scene.get_node("%Overlays").find_child("Coffer", true, false)
	if not _expect(coffer != null, "Continue reopens the coffer overlay"):
		return
	var before: int = Game.run.relics.size()
	var choice: ShopCard = coffer.get_node("%Choices").get_child(0)
	_press(choice, "%Buy")
	await _frames()
	_expect(Game.run.relics.size() == before + 1, "takes one trinket through coffer UI")
	if not Game.run.shop.open_coffer.is_empty():
		_press(coffer, "%Skip")
		await _frames()
	_expect(Game.run.shop.open_coffer.is_empty(), "coffer closes and play can continue")


func _snapshot(run: RunState) -> String:
	return JSON.stringify(JsonUtil.narrow(run.to_dict()), "", true)


func _pick(screen: Node, indices: PackedInt32Array) -> void:
	for i in indices:
		(screen.get_node("%Tray").get_child(i) as DieView).pressed.emit(i)


func _finish_playback(screen: Node) -> void:
	await _frames(1)
	if _watch_playback:
		var queue: PresentationQueue = screen.get_node("%Queue")
		var deadline := _tree.create_timer(12.0)
		while queue.is_busy() and deadline.time_left > 0.0:
			await _tree.process_frame
		_expect(not queue.is_busy(), "playback completed without skipping")
		if not queue.is_busy():
			await _frames()
			return
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	(screen.get_node("%SkipCatcher") as Control).gui_input.emit(tap)
	await _frames()


func _press(owner: Node, path: String) -> bool:
	var button := owner.get_node_or_null(path) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _expect(ok: bool, message: String) -> bool:
	_check.call(ok, "%s: %s" % [_context, message])
	return ok


func _frames(count: int = 3) -> void:
	for i in count:
		await _tree.process_frame
