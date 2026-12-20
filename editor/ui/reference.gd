extends Node2D

# Local workspace metadata, never part of the rig, undo stack or exported scene.
const DEFAULTS={"path":"","x":0.0,"y":0.0,"scale":1.0,"alpha":0.45,"locked":false,
	"show":true,"edges":false,"guides":true,"baseline":200.0,"column":0.0,"height":400.0,"divisions":8}
var state=DEFAULTS.duplicate()
var picture=Sprite2D.new()
var cache_key=""
var path_label:Label

func _ready():
	add_child(picture)
	picture.centered=true
	var shader=Shader.new()
	shader.code="""
shader_type canvas_item;
uniform bool edges;
float delta(vec4 a,vec4 b){
	return length(a.rgb*a.a-b.rgb*b.a)+abs(a.a-b.a);
}
void fragment(){
	if(edges){
		vec2 x=vec2(TEXTURE_PIXEL_SIZE.x,0.);
		vec2 y=vec2(0.,TEXTURE_PIXEL_SIZE.y);
		float d=delta(texture(TEXTURE,UV+x),texture(TEXTURE,UV-x))
			+delta(texture(TEXTURE,UV+y),texture(TEXTURE,UV-y));
		COLOR=vec4(0.35,0.95,1.,smoothstep(0.08,0.45,d)*COLOR.a);
	}
}
"""
	picture.material=ShaderMaterial.new()
	picture.material.shader=shader
	apply()

func key(path):
	return "" if path=="" else "user://reference-"+ProjectSettings.globalize_path(path).simplify_path().sha256_text()+".cfg"

func persist(path):
	cache_key=key(path)
	if cache_key.is_empty(): return
	var cfg=ConfigFile.new()
	for field in state: cfg.set_value("view",field,state[field])
	if cfg.save(cache_key)!=OK: push_warning("无法保存参考图设置")

func restore(path):
	state=DEFAULTS.duplicate()
	cache_key=key(path)
	picture.texture=null
	var cfg=ConfigFile.new()
	if cache_key!="" and cfg.load(cache_key)==OK:
		for field in DEFAULTS:
			var value=cfg.get_value("view",field,DEFAULTS[field])
			if typeof(value)==typeof(DEFAULTS[field]): state[field]=value
		state.divisions=clampi(state.divisions,1,32)
		state.height=clampf(state.height,1,100000)
		state.scale=clampf(state.scale,0.001,100)
		state.alpha=clampf(state.alpha,0,1)
		if state.path!="": load_picture(state.path)
	apply()

func load_picture(path):
	if not FileAccess.file_exists(path): return false
	var image=Image.load_from_file(path)
	if image==null or image.is_empty(): return false
	picture.texture=ImageTexture.create_from_image(image)
	state.path=path
	apply()
	return true

func apply():
	picture.position=Vector2(state.x,state.y)
	picture.scale=Vector2.ONE*state.scale
	picture.modulate.a=state.alpha
	picture.material.set_shader_parameter("edges",state.edges)
	visible=state.show and state.path!=""
	queue_redraw()

func toggle():
	if state.path=="": return settings()
	state.show=not state.show
	apply()
	persist(get_parent().get_parent().session.path)

func _draw():
	var stage=get_parent()
	position=stage.center()
	scale=Vector2.ONE*stage.zoom
	picture.visible=not stage.clean
	if stage.clean or not state.guides: return
	var w=1.0/stage.zoom
	var a=stage.world(Vector2.ZERO)
	var b=stage.world(stage.size)
	var x=state.column
	var c=Color("77ebffb0")
	draw_line(Vector2(x,a.y),Vector2(x,b.y),c,w)
	for i in range(state.divisions+1):
		var y=state.baseline-state.height*i/state.divisions
		var strong=i==0 or i==state.divisions
		draw_line(Vector2(a.x,y),Vector2(b.x,y),c if strong else Color("77ebff3a"),w)
		draw_line(Vector2(x-6*w,y),Vector2(x+6*w,y),c,w)
		var stride=maxi(1,ceili(17*w*state.divisions/state.height))
		if not strong and (i%stride!=0 or state.divisions-i<stride): continue
		draw_set_transform(Vector2(a.x+8*w,y-2*w),0,Vector2.ONE*w)
		draw_string(ThemeDB.fallback_font,Vector2.ZERO,"%d/%d  %.1f"%[i,state.divisions,y],HORIZONTAL_ALIGNMENT_LEFT,-1,12,c)
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func settings():
	var host=get_parent().get_parent()
	if host.dialog_open: return
	host.dialog_open=true
	var d=AcceptDialog.new()
	d.title="参考图  ·  F2 显隐"
	d.ok_button_text="完成"
	var box=VBoxContainer.new()
	d.add_child(box)
	var choose=Button.new()
	choose.text="选择本地图片…"
	box.add_child(choose)
	path_label=Label.new()
	path_label.text=summary()
	box.add_child(path_label)
	var grid=GridContainer.new()
	grid.columns=2
	box.add_child(grid)
	var controls=[choose]
	for row in [["x","中心 X"],["y","中心 Y"],["scale","倍率",0.001,100,0.001],["alpha","透明度",0,1,0.01],["baseline","基线 Y"],["column","辅助线 X"],["height","标尺高度",1,100000,0.1],["divisions","等分",1,32,1]]:
		var label=Label.new()
		label.text=row[1]
		grid.add_child(label)
		var spin=SpinBox.new()
		spin.custom_minimum_size.x=148
		spin.min_value=row[2] if row.size()>2 else -100000
		spin.max_value=row[3] if row.size()>2 else 100000
		spin.step=row[4] if row.size()>2 else 0.1
		var field=row[0]
		spin.value=state[field]
		spin.value_changed.connect(func(v):
			state[field]=int(v) if field=="divisions" else v
			apply())
		grid.add_child(spin)
		if field!="alpha": controls.append(spin)
	for pair in [["show","显示"],["edges","轮廓"],["guides","标尺"],["locked","锁定对齐"]]:
		var check=CheckBox.new()
		var field=pair[0]
		check.text=pair[1]
		check.button_pressed=state[field]
		check.toggled.connect(func(v):
			state[field]=v
			if field=="locked": lock_controls(controls)
			apply())
		grid.add_child(check)
	lock_controls(controls)
	choose.pressed.connect(func():
		var picker=FileDialog.new()
		picker.access=FileDialog.ACCESS_FILESYSTEM
		picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE
		picker.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; 图片"])
		d.add_child(picker)
		picker.file_selected.connect(func(path):
			path_label.text=summary() if load_picture(path) else "加载失败，检查文件"
			picker.queue_free())
		picker.canceled.connect(picker.queue_free)
		picker.popup_centered_ratio(0.7))
	var finish=func():
		persist(host.session.path)
		host.close_dialog(d)
	d.confirmed.connect(finish)
	d.canceled.connect(finish)
	host.add_child(d)
	d.popup(Rect2i(12,64,280,440))

func summary():
	if state.path=="": return "仅保存在本机，不导出"
	return ("文件失效 · " if picture.texture==null else "")+state.path.get_file().left(22)

func lock_controls(controls):
	for control in controls:
		if control is SpinBox: control.editable=not state.locked
		else: control.disabled=state.locked
