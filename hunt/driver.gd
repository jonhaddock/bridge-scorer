extends Node
## Temporary: drives the app to look for a crash. Uses made-up sign-in details only.
var mode := ""
func note(t): print("DRIVER ", Time.get_ticks_msec(), " ", t)
func _ready():
	mode = FileAccess.get_file_as_string("user://drive.txt").strip_edges() if FileAccess.file_exists("user://drive.txt") else ""
	note("mode " + mode + " version " + Updater.version())
	await get_tree().create_timer(2).timeout
	var main = get_tree().current_scene
	if mode == "update":
		await Updater.check(); note("state %d" % Updater.state)
		await Updater.download(); note("state %d %s" % [Updater.state, Updater.problem])
		DirAccess.remove_absolute("user://drive.txt")
		main.restart_to_update()
	elif mode in ["offline", "updates"]:
		await get_tree().create_timer(3).timeout
		note("updater %d" % Updater.state); get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	elif mode == "net":
		Sync.set_up("apiKey: 'fake', projectId: 'demo-none'")
		main.go("settings")
		for i in 12:
			if "_own_certificates" in Sync:
				Sync._own_certificates = i % 2 == 1
				Sync._only_ipv4 = i % 4 >= 2
			var r = await Sync._call_json(Sync.auth_url + "/accounts:signInWithPassword?key=fake", {"email": "a@example.com", "password": "x"})
			note("%d: %d %s" % [i, r.code, r.get("text", "")])
		Sync.config.refresh = "fake"
		for i in 3:
			await Sync.run(); note("run: %d %s" % [Sync.status, Sync.message]); Sync.config.refresh = "fake"
		# what an old certificate list looks like, and an address that never answers
		var u = Sync.auth_url
		for a in ["https://untrusted-root.badssl.com/", "https://10.255.255.1/", "https://nope.invalid/"]:
			var r = await Sync._call_json(a, {}); note("%s %d %s" % [a, r.code, r.get("text", "")])
		get_tree().quit()
	elif mode.begins_with("quit"):
		Sync.set_up("apiKey: 'fake', projectId: 'demo-none'")
		Sync.config.refresh = "fake"
		if "_own_certificates" in Sync: Sync._own_certificates = true; Sync._only_ipv4 = true
		Sync.run()
		await get_tree().create_timer(float(mode.get_slice(" ", 1))).timeout
		note("quitting"); get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
