extends RefCounted

static func export_dialog(host):
	host.playing=false
	host.dialog_open=true
	var dialog=preload("res://editor/export/export_dialog.gd").new()
	host.add_child(dialog)
	dialog.init(host)
	dialog.popup_centered(Vector2i(575,420))

static func format_menu(host):
	var menu=PopupMenu.new()
	menu.name="OutputFormats"
	host.add_child(menu)
	var formats=["png","gif","webp","mp4","motion"]
	var labels=["PNG · 透明序列","GIF · 循环动图","WebP · 动图","MP4 · 视频","Motion · 独立动作包"]
	for i in formats.size():
		menu.add_radio_check_item(labels[i],i)
		menu.set_item_checked(i,host.output_format==formats[i])
	menu.add_separator()
	menu.add_item("批量导出与图集…",formats.size())
	menu.id_pressed.connect(func(i):
		if i==formats.size():
			preload("res://editor/export/batch_dialog.gd").new().show_for(host)
			return
		host.output_format=formats[i]
		host.queue_redraw())
	menu.popup_hide.connect(menu.queue_free)
	menu.position=Vector2i(host.get_screen_transform()*Vector2(host.size.x-194,39))
	menu.popup()

static func export_frames(host,dir,batch=null):
	if host.exporting: return
	host.playing=false
	host.exporting=true
	host.current_job=batch if batch else preload("res://editor/export/render_job.gd").new(host.r,host.output_format,host.RenderSettings.get_for(host.r))
	var overlay=AcceptDialog.new()
	overlay.title="批量导出" if batch else "导出 "+host.output_format.to_upper()
	overlay.ok_button_text="停止导出"
	overlay.dialog_hide_on_ok=false
	host.add_child(overlay)
	overlay.confirmed.connect(host.cancel_export)
	overlay.canceled.connect(host.cancel_export)
	var box=VBoxContainer.new()
	overlay.add_child(box)
	var label=Label.new()
	box.add_child(label)
	var bar=ProgressBar.new()
	bar.max_value=1
	bar.step=0.001
	box.add_child(bar)
	host.current_job.progress.connect(func(content,fraction):
		label.text=content
		bar.value=fraction)
	overlay.popup_centered(Vector2i(424,146))
	var success=await host.current_job.run(host,dir)
	host.last_folder=host.current_job.folder
	var result=""
	if host.current_job.cancelled:
		result="已停止导出，保留已写入的文件 "+host.last_folder
	elif success:
		result="已导出 %d 帧到 "%host.current_job.completed+host.current_job.path
	else:
		result=host.current_job.problem+" "+host.last_folder
	overlay.hide()
	overlay.queue_free()
	host.exporting=false
	host.current_job=null
	host.refresh(result)

static func cancel_export(host):
	if host.current_job: host.current_job.cancel()
