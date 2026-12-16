extends SceneTree
## Gather the notices from the exact engine binary being bundled.
func _initialize():
	var args=OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var out=FileAccess.open(args[0],FileAccess.WRITE)
	if not out:
		quit(1)
		return
	out.store_line("Godot Engine "+str(Engine.get_version_info().string))
	out.store_line(Engine.get_license_text())
	out.store_line("Third-party notices")
	for item in Engine.get_copyright_info():
		out.store_line("\n"+item.name)
		for part in item.parts:
			for line in part.copyright: out.store_line(line)
			out.store_line("License: "+part.license)
	var licenses=Engine.get_license_info()
	for title in licenses:
		out.store_line("\n"+title+"\n"+licenses[title])
	out.flush()
	print("Godot notices ",licenses.size()," licenses / ",out.get_length()," bytes")
	var ok=out.get_error()==OK and out.get_length()>10000
	out.close()
	quit(0 if ok else 1)
