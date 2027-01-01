extends Node
## The only screen of the old version that tools/build.sh makes for testing: it updates itself at once.

func _ready() -> void:
	await Updater.check()
	if Updater.state == Updater.AVAILABLE:
		await Updater.download()
	if Updater.state == Updater.READY and Updater.install():
		Updater.open_after_quit()
	else:
		FileAccess.open("user://update-problem.txt", FileAccess.WRITE).store_string("%s | %s | %s" % [Updater.state, Updater.problem, Updater.bundle])
	get_tree().quit()
