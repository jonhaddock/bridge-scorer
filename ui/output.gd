class_name Output
extends HBoxContainer
## Saves printouts and spreadsheets, opens them, and shows where they went in case nothing opens.

var app

func send(dir: String, files: Dictionary, open: String) -> void:
	if Store.data.print_pdf and open.ends_with(".html"):
		var page: String = files[open]
		open = open.get_basename() + ".pdf"
		files = {open: Pdf.from_html(page)}
	var err := Exporter.write(dir, files)
	if err != "":
		app.tell(err)
		return
	_show_saved(dir, open)
	if open.ends_with(".csv"):
		OS.shell_show_in_file_manager(dir.path_join(open))
	else:
		app.open_path(dir.path_join(open))

func _show_saved(dir: String, file: String) -> void:
	Ui.clear(self)
	var home := OS.get_environment("HOME")
	var shown := dir.trim_prefix(home + "/") if home != "" else dir
	add_child(Ui.label("Saved as %s in %s" % [file, shown.replace("/", " > ")], Ui.MUTED, 13, true))
	add_child(Ui.button("Show in Finder", func(): OS.shell_show_in_file_manager(dir.path_join(file))))

func pdf_tick() -> CheckBox:
	var tick := CheckBox.new()
	tick.text = "Print straight to PDF"
	tick.tooltip_text = "Makes a PDF file and opens it, instead of a page in your web browser"
	tick.button_pressed = Store.data.print_pdf
	tick.toggled.connect(func(on):
		Store.data.print_pdf = on
		app.save())
	return tick
