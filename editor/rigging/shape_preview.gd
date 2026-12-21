extends ConfirmationDialog

const Surface=preload("res://editor/rigging/surface_dialog.gd")
const Cut=preload("res://addons/anchor/rendering/cut.gd")
var host
var rig
var index
var layer
var canvas=Control.new()
var options=VBoxContainer.new()
var note=Label.new()
var rect=Rect2()
var base=[]
var geo=[]
var original=[]
var active=-1
var ready_to_draw=false

func initialize(e,i):
	host=e
	index=i
	rig=e.Rig.new()
	rig.mode=e.r.mode
	rig.cursor=e.r.cursor
	rig.layers=e.r.layers.duplicate(true)
	rig.points=e.r.points.duplicate(true)
	rig.current=e.r.current
	rig.clips=e.r.clips.duplicate(true)
	layer=rig.layers[i]
	original=rig.points.map(func(p):return p.p)
	if not layer.has("coords"):rig.MeshTools.generate(layer,16,true)
	base=rig.geometry_all()
	if base.is_empty():return false
	geo=base
	rect=Rect2(base[i][0],Vector2.ZERO)
	for p in base[i]:rect=rect.expand(p)
	rect=rect.grow(maxf(12,rect.size.length()*0.12))
	host.playing=false
	host.dialog_open=true
	host.add_child(self)
	cancel_button_text="取消"
	ok_button_text="应用"
	dialog_hide_on_ok=false
	canceled.connect(host.close_dialog.bind(self))
	var box=VBoxContainer.new()
	add_child(box)
	var row=HBoxContainer.new()
	box.add_child(row)
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	canvas.name="Canvas"
	canvas.clip_contents=true
	canvas.custom_minimum_size=Vector2(360,310)
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(canvas)
	canvas.draw.connect(draw_view)
	options.custom_minimum_size.x=226
	row.add_child(options)
	note.clip_text=true
	note.custom_minimum_size.y=40
	box.add_child(note)
	return true

static func allowed(e):
	var i=e.stage.selected
	if i<0 or e.r.layers[i].get("locked",false):
		e.refresh("请选中未锁定的图层")
		return false
	if e.r.layers[i].get("seams",[]).any(func(s):return s.get("mode")=="shared" and not s.get("disabled",false)):
		e.refresh("请在共享网格的驱动层编辑")
		return false
	return true

func pin_list(caption,ids,preferred):
	var lbl=Label.new()
	lbl.text=caption
	options.add_child(lbl)
	var field=OptionButton.new()
	field.fit_to_longest_item=false
	for id in ids:
		field.add_item("%d  %s"%[id+1,rig.points[id].get("title","锚点")],id)
	if preferred in ids:field.select(ids.find(preferred))
	options.add_child(field)
	return field

func action(caption,fn):
	var b=Button.new()
	b.text=caption
	b.pressed.connect(fn)
	options.add_child(b)
	return b

func number(caption,lo,hi,start):
	var field=SpinBox.new()
	field.prefix=caption
	field.min_value=lo
	field.max_value=hi
	field.step=0.01
	field.value=start
	options.add_child(field)
	return field

func scale_factor():
	var ratio=canvas.size/rect.size
	return minf(ratio.x,ratio.y)

func screen(p):
	return canvas.size*0.5+(p-rect.get_center())*scale_factor()

func world(p):
	return rect.get_center()+(p-canvas.size*0.5)/scale_factor()

func restore():
	for i in original.size():rig.points[i].p=original[i]

func sample(id,p):
	restore()
	if id>=0 and not rig.points[id].fixed and not rig.locked(id) and not host.locked_point(id):
		rig.solve(id,p)
	geo=rig.geometry_all()
	canvas.queue_redraw()

func draw_view():
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Color("151518"))
	if not ready_to_draw or geo.is_empty():return
	canvas.draw_set_transform(screen(Vector2.ZERO),0,Vector2.ONE*scale_factor())
	Cut.submit(canvas.get_canvas_item(),rig.triangles(layer),geo[index],PackedColorArray([Color.WHITE]),rig.uvs(layer),layer.assets[layer.variant].tex,layer.get("cut",[]))
	canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	draw_controls()

func draw_controls():
	pass

func apply(keys):
	restore()
	if not host.Doc.valid_surface(layer,rig.points.size()) or not rig.native.prepare(rig):
		note.text="请重新检查控制点和贴图分界"
		return
	var target=host.r.layers[index]
	host.remember()
	for key in keys+["coords","tris","weights"]:
		if layer.has(key):target[key]=layer[key].duplicate(true) if layer[key] is Array or layer[key] is Dictionary else layer[key]
	host.close_dialog(self)
	host.panels.stale=true
	host.refresh("已更新 "+target.title+" · Ctrl+Z 撤销")
