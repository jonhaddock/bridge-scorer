class_name Output
extends HBoxContainer
## Saves printouts and spreadsheets, opens them, and shows where they went in case nothing opens.

const SHOW := {"macOS": "Show in Finder", "Windows": "Show in File Explorer"}

var app

func send(files: Dictionary, open: String) -> void:
	var dir := Exporter.folder()
	if Store.data.results_folder != "" and not DirAccess.dir_exists_absolute(dir):
		app.tell("The results folder isn't there any more, so nothing was saved:\n%s\nReconnect its disk, or choose another folder in Settings." % dir)
		return
	if Store.data.print_pdf and open.ends_with(".html"):
		var page: String = files[open]
		open = open.get_basename() + ".pdf"
		files = {open: Pdf.from_html(page)}
	elif open.ends_with(".html"):
		files[open] = Exporter.titled(files[open], open.get_basename())
	var err := Exporter.write(dir, files)
	if err != "":
		app.tell(err)
		return
	show_saved(dir, open)
	if open.ends_with(".csv"):
		OS.shell_show_in_file_manager(dir.path_join(open))
	else:
		app.open_path(dir.path_join(open))

func show_saved(dir: String, file: String) -> void:
	Ui.clear(self)
	var home := OS.get_environment("USERPROFILE" if OS.get_name() == "Windows" else "HOME").replace("\\", "/")
	var shown := dir.trim_prefix(home + "/") if home != "" else dir
	add_child(Ui.label("Saved as %s in %s" % [file, shown.replace("/", " > ")], Ui.MUTED, 13, true))
	add_child(Ui.button(SHOW.get(OS.get_name(), "Show in folder"), func(): OS.shell_show_in_file_manager(dir.path_join(file))))

func pdf_tick() -> CheckBox:
	var tick := CheckBox.new()
	tick.text = "Print straight to PDF"
	tick.tooltip_text = "Makes a PDF file and opens it, instead of a page in your web browser"
	tick.button_pressed = Store.data.print_pdf
	tick.toggled.connect(func(on):
		Store.data.print_pdf = on
		app.save())
	return tick
