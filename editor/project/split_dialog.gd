extends ConfirmationDialog

const Regions=preload("res://editor/project/regions.gd")
const Layers=preload("res://editor/rigging/layer_actions.gd")
var model=Regions.new()
var host
var index
var source
var image
var preview=Control.new()
var info=Label.new()
var specks=CheckBox.new()
var join=Button.new()
var selected=[]
var tool_id=0
var tools=[]
var grouped=0
var initial=[]
var cursor=Vector2.ZERO

static func launch(e):
	var i=e.stage.selected
	if i<0:return
	var l=e.r.layers[i]
	if l.get("locked",false) or not l.visible:
		e.refresh("请先显示并解锁图层")
		return
	if l.ids.size() or l.has("coords") or l.assets.size()!=1 or l.get("effects",[]).size():
		e.refresh("请在绑定、生成网格或添加其他贴图和效果前拆分")
		return
	if l.get("angle",0.0)!=0 or l.get("turn",0.0)!=0 or l.get("magnify",1.0)!=1:
		e.refresh("请先复位旋转和缩放再拆分")
		return
	var d=load("res://editor/project/split_dialog.gd").new()
	d.build(e,i)

func build(e,i):
	host=e
	index=i
	source=e.r.layers[i]
	image=Image.new()
	image.load_png_from_buffer(Marshalls.base64_to_raw(source.assets[0].png))
	image.convert(Image.FORMAT_RGBA8)
	model.scan(image)
	if model.error!="":
		e.refresh(model.error)
		queue_free()
		return
	initial=model.parts.duplicate(true)
	e.playing=false
	e.dialog_open=true
	name="SplitSheet"
	title="拆分图层  ·  "+source.title
	e.add_child(self)
	ok_button_text="拆分并隐藏原图"
	cancel_button_text="取消"
	var box=VBoxContainer.new()
	add_child(box)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	for j in 3:
		var b=Button.new()
		b.text=["选择","竖切","横切"][j]
		b.toggle_mode=true
		b.pressed.connect(choose_tool.bind(j))
		tools.append(b)
		bar.add_child(b)
	join.text="合并所选"
	join.pressed.connect(merge_selected)
	bar.add_child(join)
	var reset=Button.new()
	reset.text="重置"
	reset.pressed.connect(restart)
	bar.add_child(reset)
	specks.text="就近合并 ≤ 4 像素的碎片"
	specks.button_pressed=true
	specks.tooltip_text="更改此选项会重置手动拆分和合并"
	specks.toggled.connect(func(_on):restart())
	bar.add_child(specks)
	preview.name="Preview"
	preview.custom_minimum_size=Vector2(520,300)
	preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
	preview.draw.connect(paint)
	preview.gui_input.connect(input_preview)
	preview.mouse_exited.connect(func():cursor=Vector2(-1,-1);preview.queue_redraw())
	box.add_child(preview)
	box.add_child(info)
	confirmed.connect(commit)
	canceled.connect(e.close_dialog.bind(self))
	restart()
	popup_centered_clamped(Vector2i(740,590),0.87)

func restart():
	model.parts=initial.duplicate(true)
	grouped=model.collect_specks() if specks.button_pressed else 0
	selected.clear()
	choose_tool(0)

func choose_tool(value):
	tool_id=value
	for j in tools.size():tools[j].set_pressed_no_signal(j==value)
	preview.mouse_default_cursor_shape=Control.CURSOR_CROSS if tool_id else Control.CURSOR_POINTING_HAND
	update_state()

func update_state(hint=""):
	join.disabled=selected.size()<2
	var pixels=0
	for part in model.parts:pixels+=part.box.get_area()
	var oversized=pixels>33554432
	get_ok_button().disabled=model.parts.size()<2 or oversized
	if oversized:hint="裁剪面积过大，请合并重叠部件或裁小原图"
	var note="单击选择，Ctrl 多选后合并" if not tool_id else "单击部件切开，或先选中一件再切"
	if hint!="":note=hint
	info.text="%d 个部件  ·  已选 %d  ·  已归入 %d 个碎片     %s"%[model.parts.size(),selected.size(),grouped,note]
	preview.queue_redraw()

func scale_factor():
	var limit=(preview.size-Vector2(28,28))/Vector2(image.get_size())
	return minf(limit.x,limit.y)

func offset():
	return (preview.size-Vector2(image.get_size())*scale_factor())*0.5

func paint():
	var scale=scale_factor()
	var origin=offset()
	preview.draw_rect(Rect2(Vector2.ZERO,preview.size),Color("17171c"))
	preview.draw_texture_rect(source.assets[0].tex,Rect2(origin,Vector2(image.get_size())*scale),false)
	for i in model.parts.size():
		var box=model.parts[i].box
		var rect=Rect2(origin+Vector2(box.position)*scale,Vector2(box.size)*scale)
		var color=Color("ffbd65") if i in selected else Color("939bff")
		if i in selected:preview.draw_rect(rect,Color(color,0.18))
		preview.draw_rect(rect,color,false,2 if i in selected else 1)
		preview.draw_string(ThemeDB.fallback_font,rect.position+Vector2(2,14),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)
	if tool_id and Rect2(Vector2.ZERO,preview.size).has_point(cursor):
		var axis=Vector2.DOWN if tool_id==1 else Vector2.RIGHT
		preview.draw_line(cursor-axis*cursor,cursor+axis*(preview.size-cursor),Color.WHITE,1)

func input_preview(event):
	if not event is InputEventMouse:return
	cursor=event.position
	if tool_id:preview.queue_redraw()
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return
	var pos=Vector2i(((cursor-offset())/scale_factor()).floor())
	var id=model.hit(pos)
	if tool_id:
		if selected.size()==1:id=selected[0]
		if id<0 or not model.cut(id,tool_id==1,pos.x if tool_id==1 else pos.y):
			update_state("请让切线两侧都有像素")
			return
		selected.clear()
		choose_tool(0)
		return
	if not event.ctrl_pressed:selected.clear()
	if id in selected:selected.erase(id)
	elif id>=0:selected.append(id)
	update_state()

func merge_selected():
	model.merge(selected)
	selected.clear()
	choose_tool(0)

func commit():
	var rig=host.r
	host.remember()
	host.timeline.reset()
	source.visible=false
	var ratio=source.size/Vector2(image.get_size())
	var first=rig.layers.size()
	host.recent_split.clear()
	for j in model.parts.size():
		var part=model.parts[j]
		var pos=source.origin+Vector2(part.box.position)*ratio
		var layer=rig.layer("%s · %02d"%[source.title,j+1],Regions.crop(image,part),pos,[],source.soft)
		layer.size=Vector2(part.box.size)*ratio
		host.recent_split[layer.assets[0].tex.get_instance_id()]=true
		for field in ["group","opacity","base_opacity"]:
			if source.has(field):layer[field]=source[field]
	host.fit_keys()
	# Insert beside the source at every keyed depth, including other clips.
	var ids=range(first)
	for j in model.parts.size():ids.insert(index+1+j,first+j)
	for clip in rig.clips.values():
		for key in clip.get("order",[]):
			key.value.resize(first)
			var at=key.value.find(index)+1
			for j in model.parts.size():key.value.insert(at+j,first+j)
	Layers.remap_order(rig,ids)
	var old=rig.layers.duplicate()
	for j in ids.size():rig.layers[j]=old[ids[j]]
	for pose in rig.poses():
		var variants=pose.v.duplicate()
		for j in ids.size():pose.v[j]=variants[ids[j]]
	host.close_dialog(self)
	host.select(index+1)
	host.refresh("已拆分为 %d 层，原图已隐藏 · Ctrl+Z 撤销"%model.parts.size())
