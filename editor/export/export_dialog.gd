extends ConfirmationDialog
## Non-destructive camera/range editor. Only Apply changes the project.
const Settings=preload("res://addons/anchor/rendering/render_settings.gd")
var editor:WeakRef
var fields={}
var audio=CheckBox.new()
var guide=CheckBox.new()
var note=Label.new()
var preview=Label.new()
var previous
var committed=false
var e:
	get: return editor.get_ref()

func init(owner):
	editor=weakref(owner)
	previous=e.stage.camera_frame
	title="导出设置 · "+e.r.current
	ok_button_text="应用设置"
	cancel_button_text="取消"
	dialog_hide_on_ok=false
	var col=VBoxContainer.new()
	add_child(col)
	col.add_theme_constant_override("separation",9)
	var presets=HBoxContainer.new()
	col.add_child(presets)
	for dims in [Vector2i(512,512),Vector2i(1024,1024),Vector2i(1920,1080),Vector2i(1080,1920)]:
		var b=Button.new()
		b.text="%d×%d"%[dims.x,dims.y]
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		presets.add_child(b)
		b.pressed.connect(preset.bind(dims))
	var grid=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",8)
	col.add_child(grid)
	var config=Settings.get_for(e.r)
	for pair in [["width","宽度 px"],["height","高度 px"],["x","中心 X"],["y","中心 Y"],["view_height","取景高度"],["start","起点帧"],["until","终点帧（不含）"]]:
		var lbl=Label.new()
		lbl.text=pair[1]
		grid.add_child(lbl)
		var box=LineEdit.new()
		box.custom_minimum_size.x=108
		box.text=str(config[pair[0]])
		grid.add_child(box)
		fields[pair[0]]=box
		box.text_changed.connect(func(_t): update_preview())
	var reset=Button.new()
	reset.text="整个片段"
	reset.pressed.connect(func():
		fields.start.text="0"
		fields.until.text="0"
		update_preview())
	grid.add_child(reset)
	var tip=Label.new()
	tip.text="终点填 0 表示片段末尾。动作包保留角色空间，不应用取景裁切。"
	col.add_child(tip)
	var options=HBoxContainer.new()
	col.add_child(options)
	var take=Button.new()
	take.text="使用当前画布中心和高度"
	options.add_child(take)
	take.pressed.connect(take_view)
	var origin=Button.new()
	origin.text="重置取景"
	options.add_child(origin)
	origin.pressed.connect(func():
		fields.x.text="0"
		fields.y.text="0"
		fields.view_height.text="512"
		update_preview())
	guide.text="显示取景框"
	guide.button_pressed=true
	guide.toggled.connect(func(_b): update_preview())
	options.add_child(guide)
	audio.text="MP4 包含参考音频（已导入 MP3 时）"
	audio.button_pressed=config.audio
	col.add_child(audio)
	preview.add_theme_color_override("font_color",Color("c2c2ff"))
	col.add_child(preview)
	note.add_theme_color_override("font_color",Color("ffbd82"))
	col.add_child(note)
	confirmed.connect(apply)
	canceled.connect(close)
	update_preview()

func preset(dims):
	fields.width.text=str(dims.x)
	fields.height.text=str(dims.y)
	update_preview()

func take_view():
	var view=Settings.from_view(e.stage)
	for name in view: fields[name].text=str(snappedf(view[name],0.001))
	update_preview()

func read():
	var config={"audio":audio.button_pressed}
	for key in fields:
		var raw=fields[key].text.strip_edges()
		if key in ["x","y","view_height"]:
			if not raw.is_valid_float(): return {}
			config[key]=raw.to_float()
		else:
			if not raw.is_valid_int(): return {}
			config[key]=raw.to_int()
	return config

func update_preview():
	var config=read()
	note.text=Settings.validate(config,e.LAST)
	get_ok_button().disabled=note.text!=""
	if not note.text.is_empty():
		preview.text=""
		return
	var n=Settings.limit(config,e.LAST)-config.start
	preview.text="%d 帧   ·   %.3f 秒   ·   %d fps   ·   %d × %d"%[n,float(n)/e.r.fps,e.r.fps,config.width,config.height]
	e.stage.camera_frame=Settings.bounds(config) if guide.button_pressed else Rect2()
	e.stage.queue_redraw()

func apply():
	var config=read()
	if Settings.validate(config,e.LAST)!="": return
	if config!=Settings.get_for(e.r):
		e.remember()
		e.r.clips[e.r.current].render=config
	e.show_camera=guide.button_pressed
	committed=true
	close()
	e.refresh("导出设置已应用 · 浏览画布不再改变取景")

func close():
	if not committed:
		e.stage.camera_frame=previous
		e.stage.queue_redraw()
	e.close_dialog(self)
