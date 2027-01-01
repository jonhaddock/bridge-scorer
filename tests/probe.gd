extends Node
func look(what: String) -> void:
	await get_tree().create_timer(14).timeout
	var out := []
	OS.execute("powershell.exe", ["-NoProfile", "-Command", "Get-Process | ? MainWindowTitle | % { $_.Name + ' | ' + $_.MainWindowTitle }; 'edge processes: ' + (Get-Process msedge -ErrorAction SilentlyContinue).Count"], out)
	print(what, " -> ", out)
func _ready() -> void:
	var app = load("res://ui/main.tscn").instantiate()
	add_child(app)
	for n in ["one", "two"]:
		print(Exporter.write(Exporter.folder(), {n + " page.html": "<title>%s</title>hello" % n}))
	var at := Exporter.folder().replace("/", "\\")
	print(OS.shell_open(at + "\\one page.html"))
	await look("shell_open")
	print(OS.create_process("explorer.exe", [at + "\\two page.html"]))
	await look("explorer")
	get_tree().quit()
