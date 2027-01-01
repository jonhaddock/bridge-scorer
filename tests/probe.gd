extends Node
func _ready() -> void:
	var app = load("res://ui/main.tscn").instantiate()
	add_child(app)
	var c = Store.add_club("Probe club")
	app.save()
	print("save failed: ", app.saving_failed, " root ", ProjectSettings.globalize_path(Store.root))
	for p in ["events", "settings", "about"]:
		app.go(p)
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png("probe-%s.png" % p)
	var s := get_window().current_screen
	print("dpi ", DisplayServer.screen_get_dpi(s), " scale ", get_window().content_scale_factor, " screen ", DisplayServer.screen_get_size(s), " api ", RenderingServer.get_video_adapter_api_version(), RenderingServer.get_video_adapter_name())
	print("native dialogs ", DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE))
	print("results in ", Exporter.folder())
	var o := Output.new()
	o.app = app
	add_child(o)
	o.send({"probe é.html": "<title>x</title>hello"}, "probe é.html")
	print("said: ", o.get_children().map(func(x): return x.text))
	print("dialogs: ", app.get_children().filter(func(x): return x is AcceptDialog).map(func(x): return x.dialog_text))
	print("show: ", OS.shell_show_in_file_manager(Exporter.folder().path_join("probe é.html")))
	o.send({"probe é.csv.txt": "hello"}, "probe é.csv.txt")
	print("dialogs: ", app.get_children().filter(func(x): return x is AcceptDialog).map(func(x): return x.dialog_text))
	await get_tree().create_timer(35).timeout
	var out := []
	OS.execute("powershell.exe", ["-NoProfile", "-Command", "Get-Process | ? MainWindowTitle | % { $_.Name + ' | ' + $_.MainWindowTitle }; Get-CimInstance Win32_Process -Filter \"name='msedge.exe'\" | select -First 2 -Expand CommandLine"], out)
	print("windows now: ", out)
	get_tree().quit()
