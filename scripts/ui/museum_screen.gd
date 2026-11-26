extends Screen
## Museum: one display of everything dug up so far, with real counts from the
## save file. The display can be decorated: which fossil stands on the centre
## plinth, and which backdrop hangs behind it (backdrops open as the fossil
## collection grows; they are never bought).

var _case: Control
var _list: VBoxContainer


func _enter() -> void:
	App.set_state("HOME")
	add_child(ShaftBackdrop.new(0.8))

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Museum", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var count_row := UI.hbox(4)
	count_row.custom_minimum_size.x = 52
	count_row.alignment = BoxContainer.ALIGNMENT_END
	count_row.add_child(Glyph.new("fossil", 24.0, {"id": "trilobite"}))
	var count := UI.label(str(Progress.total_fossils(Save.data)), 20, Pal.OCHER, true)
	count.name = "FossilCount"
	count_row.add_child(count)
	header.add_child(count_row)

	_list = UI.vbox(10)
	_list.name = "MuseumList"
	col.add_child(UI.scroll(_list))
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	# the display case
	_case = Control.new()
	_case.name = "DisplayCase"
	_case.custom_minimum_size = Vector2(0, 190)
	_case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case.draw.connect(_draw_case)
	_list.add_child(_case)
	var total := Progress.total_fossils(Save.data)
	var caption := UI.label("Nothing on show yet. Fossils hide in pale, brittle seams." if total == 0 else "%d fossil%s and %d gems on show" % [total, "" if total == 1 else "s", _total_gems()], 14, Pal.CREAM, true)
	caption.name = "CaseCaption"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(caption)

	_list.add_child(UI.label("CENTRE PIECE", 14, Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT))
	for f in GameData.fossils():
		_list.add_child(_fossil_card(f))
	_list.add_child(UI.label("BACKDROP", 14, Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT))
	for b in GameData.backdrops():
		_list.add_child(_backdrop_card(b))
	var foot := UI.label("Everything here was dug up on your own digs. Backdrops open as the fossil collection grows.", 13, Pal.TEXT_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(foot)


func _total_gems() -> int:
	var n := 0
	for id in Save.data["museum_gems"]:
		n += int(Save.data["museum_gems"][id])
	return n


func _fossil_card(f: Dictionary) -> Control:
	var id := str(f["id"])
	var have := Progress.fossil_count(Save.data, id)
	var shown := str(Save.data["display"]["centre"]) == id
	var card := UI.card(12.0, Pal.SURFACE_ALT if shown else Pal.SURFACE, false)
	card.name = "Card_" + id
	if shown:
		var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = Pal.OCHER
		sb.set_border_width_all(2)
	var row := UI.hbox(12)
	card.add_child(row)
	row.add_child(Glyph.new("fossil", 52.0, {"id": id, "faded": have == 0}))
	var info := UI.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_label := UI.label(str(f["name"]) if have > 0 else "Not found yet", 18, Pal.CREAM if have > 0 else Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.name = "Title"
	info.add_child(name_label)
	var status := UI.label("On the centre plinth" if shown else ("Found %d time%s" % [have, "" if have == 1 else "s"] if have > 0 else "0 found"), 13, Pal.OCHER if have > 0 else Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT)
	status.name = "Status"
	info.add_child(status)
	var text := UI.label(str(f["text"]), 13, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(text)
	row.add_child(info)
	var action: KitButton
	if shown:
		action = UI.icon_button("check", 52.0, "secondary")
		action.disabled = true
	elif have > 0:
		action = UI.button("Show", "secondary")
		action.pressed.connect(func() -> void:
			if Progress.set_centre(Save.data, id):
				Save.commit()
				Audio.play("equip")
				_rebuild())
	else:
		action = UI.icon_button("lock", 52.0, "ghost")
		action.sound = "deny"
		action.pressed.connect(func() -> void: App.toast("Break into pale, brittle rock to find fossils"))
	action.name = "Action_" + id
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)
	return card


func _backdrop_card(b: Dictionary) -> Control:
	var id := str(b["id"])
	var owned := Progress.owns(Save.data, id)
	var used := str(Save.data["display"]["backdrop"]) == id
	var short := int(b["need"]) - Progress.total_fossils(Save.data)
	var card := UI.card(12.0, Pal.SURFACE_ALT if used else Pal.SURFACE, false)
	card.name = "Card_" + id
	if used:
		var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = Pal.OCHER
		sb.set_border_width_all(2)
	var row := UI.hbox(12)
	card.add_child(row)
	var swatch := Control.new()
	swatch.custom_minimum_size = Vector2(52, 52)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.draw.connect(func() -> void:
		Draw.rounded_rect(swatch, Rect2(Vector2.ZERO, swatch.size), Pal.DEEP, 12.0)
		Draw.rounded_rect(swatch, Rect2(Vector2(4, 4), swatch.size - Vector2(8, 8)), Pal.hex(b["wall"]), 9.0)
		swatch.draw_rect(Rect2(4, swatch.size.y - 16.0, swatch.size.x - 8.0, 6.0), Pal.hex(b["trim"]))
		if not owned:
			Draw.rounded_rect(swatch, Rect2(Vector2(4, 4), swatch.size - Vector2(8, 8)), Draw.alpha(Pal.DEEP, 0.55), 9.0))
	row.add_child(swatch)
	var info := UI.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_child(UI.label(str(b["name"]), 18, Pal.CREAM, true, HORIZONTAL_ALIGNMENT_LEFT))
	var status := UI.label("In use" if used else ("Open" if owned else "%d more fossil%s to open" % [short, "" if short == 1 else "s"]), 13, Pal.OCHER if owned else Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT)
	status.name = "Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(status)
	row.add_child(info)
	var action: KitButton
	if used:
		action = UI.icon_button("check", 52.0, "secondary")
		action.disabled = true
	elif owned:
		action = UI.button("Use", "secondary")
		action.pressed.connect(func() -> void:
			if Progress.set_backdrop(Save.data, id):
				Save.commit()
				Audio.play("equip")
				_rebuild())
	else:
		action = UI.icon_button("lock", 52.0, "ghost")
		action.sound = "deny"
		action.pressed.connect(func() -> void: App.toast("%d more fossil%s open %s" % [short, "" if short == 1 else "s", str(b["name"])]))
	action.name = "Action_" + id
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)
	return card


## The display: a wall in the chosen backdrop, the centre plinth, a shelf of gem cushions and a counter for each fossil.
func _draw_case() -> void:
	var c := _case
	var r := Rect2(Vector2.ZERO, c.size)
	var back := GameData.find("backdrops", str(Save.data["display"]["backdrop"]))
	var wall := Pal.hex(back.get("wall", "513B32"))
	var trim := Pal.hex(back.get("trim", "DFA552"))
	Draw.rounded_rect(c, r, Pal.DEEP, 16.0)
	var inner := r.grow(-5.0)
	Draw.rounded_rect(c, inner, wall, 12.0)
	c.draw_rect(Rect2(inner.position.x, inner.end.y - 46.0, inner.size.x, 46.0), Draw.darken(wall, 0.3))
	c.draw_rect(Rect2(inner.position.x, inner.end.y - 50.0, inner.size.x, 5.0), trim)
	# the centre plinth
	var mid := Vector2(r.get_center().x, inner.position.y + 62.0)
	c.draw_rect(Rect2(mid.x - 44.0, mid.y + 40.0, 88.0, 32.0), Draw.lighten(wall, 0.18))
	c.draw_rect(Rect2(mid.x - 52.0, mid.y + 36.0, 104.0, 8.0), trim)
	var centre := str(Save.data["display"]["centre"])
	if not centre.is_empty() and Progress.fossil_count(Save.data, centre) > 0:
		Draw.rounded_rect(c, Rect2(mid.x - 38.0, mid.y - 44.0, 76.0, 80.0), Color("CDEBE3"), 8.0)
		DigArt.fossil(c, mid + Vector2(0, -4.0), 30.0, centre, Color("6A5A4A"))
	else:
		Draw.rounded_rect(c, Rect2(mid.x - 38.0, mid.y - 44.0, 76.0, 80.0), Draw.alpha(Pal.CREAM, 0.1), 8.0)
		if UI.font_bold != null:
			c.draw_string(UI.font_bold, Vector2(mid.x - 38.0, mid.y + 2.0), "?", HORIZONTAL_ALIGNMENT_CENTER, 76.0, UI.fs(28), Pal.TEXT_DIM)
	# gem cushions along the bottom, two each side of the plinth
	var gems := GameData.gems()
	for i in gems.size():
		var side := -1.0 if i < 2 else 1.0
		var slot := float(i % 2)
		var gx := mid.x + side * (86.0 + slot * 44.0) * minf(1.0, inner.size.x / 360.0)
		var at := Vector2(gx, inner.end.y - 70.0)
		var n := Progress.gem_count(Save.data, str(gems[i]["id"]))
		Draw.ellipse(c, at + Vector2(0, 12.0), Vector2(17.0, 6.0), Draw.darken(wall, 0.4))
		DigArt.gem(c, at, 12.0, gems[i] if n > 0 else {"color": "5A4A44", "shape": gems[i]["shape"]})
		if UI.font_bold != null:
			c.draw_string(UI.font_bold, Vector2(at.x - 22.0, inner.end.y - 28.0), "x%d" % n, HORIZONTAL_ALIGNMENT_CENTER, 44.0, UI.fs(13), Pal.CREAM if n > 0 else Pal.TEXT_DIM)
	# fossil counters in the top corners
	var fossils := GameData.fossils()
	for i in fossils.size():
		var fid := str(fossils[i]["id"])
		var n2 := Progress.fossil_count(Save.data, fid)
		var at2 := Vector2(inner.position.x + 30.0 if i == 0 else inner.end.x - 30.0, inner.position.y + 30.0)
		c.draw_circle(at2, 20.0, Draw.alpha(Pal.DEEP, 0.55))
		DigArt.fossil(c, at2, 12.0, fid, Pal.CREAM if n2 > 0 else Color("5A4A44"))
		if UI.font_bold != null:
			c.draw_string(UI.font_bold, Vector2(at2.x - 22.0, at2.y + 38.0), "x%d" % n2, HORIZONTAL_ALIGNMENT_CENTER, 44.0, UI.fs(13), Pal.CREAM if n2 > 0 else Pal.TEXT_DIM)


func on_back() -> bool:
	App.go("home")
	return true
