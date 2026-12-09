class_name UpgradeFx
extends RefCounted
## A short, input-transparent receipt after a successful upgrade command.


static func present(host: Control, db: ContentDb, run: RunState, id: String, targets: int) -> void:
	var row: Dictionary = db.consumables[id]
	var title: String
	var body: String
	match row["action"]:
		"level":
			var combo: String = row["combo"]
			var level := run.level_of(combo)
			var delta := db.combo_stats(combo, level) - db.combo_stats(combo, level - 1)
			title = db.text("upgrade_gem_level") % [db.combos[combo]["name"], level - 1, level]
			body = db.text("upgrade_gem_stats") % [Settings.fmt(delta.x), Settings.fmt(delta.y)]
		"rune":
			title = db.runes[row["rune"]]["name"]
			body = db.text("upgrade_rune_one") if targets == 1 else db.text("upgrade_rune_many") % targets
		_:
			return
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.z_index = 30
	var row_view := HBoxContainer.new()
	row_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row_view)
	var icon := TextureRect.new()
	icon.texture = Art.consumable(id)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_view.add_child(icon)
	var copy := RichTextLabel.new()
	copy.theme_type_variation = &"StatText"
	copy.bbcode_enabled = true
	copy.fit_content = true
	copy.scroll_active = false
	copy.autowrap_mode = TextServer.AUTOWRAP_OFF
	copy.custom_minimum_size = Vector2(136, 22)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.text = "[center][color=#ffe066]%s[/color]\n%s[/center]" % [title, InfoText.stat_markup(body)]
	row_view.add_child(copy)
	host.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = ((host.size - panel.get_combined_minimum_size()) / 2.0).round()
	panel.pivot_offset = panel.get_combined_minimum_size() * 0.5
	var reduced: bool = Settings.get_value("reduce_motion")
	var tween := panel.create_tween()
	if not reduced:
		panel.scale = Vector2.ONE * 0.90
		tween.tween_property(panel, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.85)
	tween.tween_property(panel, "modulate:a", 0.0, 0.25)
	tween.tween_callback(panel.queue_free)
