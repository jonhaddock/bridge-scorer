extends Node
## Temporary: drives the app to check how it closes. Made-up names only.
func note(t): print("DRIVER ", Time.get_ticks_msec(), " ", t)
func _ready():
	if not FileAccess.file_exists("user://drive.txt"):
		return
	var mode := FileAccess.get_file_as_string("user://drive.txt").strip_edges()
	DirAccess.remove_absolute("user://drive.txt")
	note("mode " + mode + " version " + Updater.version())
	await get_tree().create_timer(3).timeout
	var main = get_tree().current_scene
	if mode == "menu":
		var m = NativeMenu.get_system_menu(NativeMenu.APPLICATION_MENU_ID)
		for i in NativeMenu.get_item_count(m):
			if NativeMenu.get_item_text(m, i).begins_with("Check for Updates"):
				NativeMenu.get_item_callback(m, i).call(NativeMenu.get_item_tag(m, i))
		note("page %s, updater %d" % [main.page, Updater.state])
		await get_tree().create_timer(3).timeout
	if mode in ["onquit", "restart"]:
		for i in 60:
			if Updater.state in [Updater.READY, Updater.FAILED]: break
			await get_tree().create_timer(0.5).timeout
		note("updater %d %s" % [Updater.state, Updater.problem])
	if mode in ["typed", "onquit", "restart"]:
		var c = Store.club() if Store.club() != null else Store.add_club("Test Club")
		var e = Store.add_event(c, "Close test", "2027-01-05")
		e.movement = Movement.howell(2)
		for i in 4:
			e.pairs.append([Store.add_member(c, "P%d" % i).id, Store.add_member(c, "Q%d" % i).id])
		Store.save()
		main.go("event", e.id, "scores")
		await get_tree().create_timer(1).timeout
		var box = get_viewport().gui_get_focus_owner()
		note("typing into %s" % box)
		for ch in "1NTN=":
			for down in [true, false]:
				var k := InputEventKey.new()
				k.unicode = ch.unicode_at(0) if down else 0
				k.keycode = OS.find_keycode_from_string(ch) as Key
				k.pressed = down
				Input.parse_input_event(k)
		await get_tree().create_timer(0.3).timeout
		note("box says '%s', kept: %s" % [box.text, e.results])
	if mode == "restart":
		main.restart_to_update()
	elif mode == "quit 1":
		Sync.set_up("apiKey: 'fake', projectId: 'demo-none'")
		Sync.config.refresh = "fake"
		Sync.run()
		await get_tree().create_timer(1).timeout
	if mode != "restart":
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
