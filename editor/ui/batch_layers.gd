extends ConfirmationDialog
const PROPS=["visible","locked","soft","opacity","group","protect"]
const LABELS=["显示","锁定","柔性","透明度","图层组","防翻转"]
var host
var choices=[]
var flags=[]
var desc=[]
var prop=OptionButton.new()
var value=CheckBox.new()
var amount=SpinBox.new()
var group=LineEdit.new()
var status=Label.new()
var jobs=[]
var all=Button.new()
var none=Button.new()

static func open(e):
	if e.r.layers.is_empty():return
	var d=load("res://editor/ui/batch_layers.gd").new()
	d.build(e)

func build(e):
	host=e
	e.playing=false
	e.dialog_open=true
	e.add_child(self)
	name="BatchLayers"
	title="批量编辑图层"
	cancel_button_text="取消"
	var box=VBoxContainer.new()
	add_child(box)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	all.text="全选"
	none.text="全不选"
	all.pressed.connect(select_all.bind(true))
	none.pressed.connect(select_all.bind(false))
	for label in LABELS:prop.add_item(label)
	prop.item_selected.connect(func(_id):preview())
	value.text="开启"
	value.toggled.connect(func(_on):preview())
	amount.min_value=0
	amount.max_value=100
	amount.value=100
	amount.suffix="%"
	amount.value_changed.connect(func(_v):preview())
	group.placeholder_text="留空移出分组"
	group.custom_minimum_size.x=166
	group.text_changed.connect(func(_v):preview())
	for field in [all,none,prop,value,amount,group]:bar.add_child(field)
	var pane=ScrollContainer.new()
	pane.custom_minimum_size=Vector2(480,220)
	pane.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(pane)
	var list=VBoxContainer.new()
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pane.add_child(list)
	choices=e.r.draw_order(-1,true)
	for id in choices:
		var l=e.r.layers[id]
		var row=HBoxContainer.new()
		list.add_child(row)
		var toggle=CheckBox.new()
		toggle.text=l.title
		toggle.icon=l.assets[l.variant].thumbnail
		toggle.clip_text=true
		toggle.tooltip_text=l.title
		toggle.button_pressed=id==e.stage.selected or (e.stage.active>=0 and e.Relations.linked(l,e.stage.active))
		toggle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		toggle.toggled.connect(func(_on):preview())
		row.add_child(toggle)
		flags.append(toggle)
		var detail=Label.new()
		detail.custom_minimum_size.x=230
		detail.clip_text=true
		row.add_child(detail)
		desc.append(detail)
	box.add_child(status)
	confirmed.connect(commit)
	canceled.connect(e.close_dialog.bind(self))
	preview()
	popup_centered_clamped(Vector2i(590,460),0.9)

func select_all(on):
	for f in flags:f.set_pressed_no_signal(on)
	preview()

func incompatible(l,key):
	if key!="locked" and l.get("locked",false):return "图层已锁定"
	if key=="soft" and l.has("strip"):return "连续弯曲组件"
	if key=="protect" and not l.has("coords"):return "未生成网格"
	if key=="opacity":
		for track in l.get("tracks",{}).values():
			if not track.get("opacity",[]).is_empty():return "已有透明度轨道"
	return ""

func format_value(x):
	if x is bool:return "开" if x else "关"
	if x is String:return x if x!="" else "无组"
	return "%.1f%%"%(100*x)

func preview():
	var key=PROPS[prop.selected]
	value.visible=key not in ["group","opacity"]
	group.visible=key=="group"
	amount.visible=key=="opacity"
	var target=group.text.strip_edges() if group.visible else amount.value/100.0 if amount.visible else value.button_pressed
	jobs=[]
	var skipped=0
	for j in choices.size():
		var l=host.r.layers[choices[j]]
		var old=l.get(key,{"group":"","opacity":1.0}.get(key,false))
		var text=format_value(old)
		var reason=incompatible(l,key)
		if flags[j].button_pressed:
			if reason!="":
				text="跳过 · "+reason
				skipped+=1
			elif old!=target:
				text+="  →  "+format_value(target)
				jobs.append([choices[j],key,target])
			else:text+="  ·  无变化"
		desc[j].text=text
		desc[j].tooltip_text=text
		desc[j].modulate=Color("ffc580") if reason!="" else Color.WHITE
	status.text="将修改 %d 层，跳过 %d 层  ·  Ctrl+Z 整批撤销"%[jobs.size(),skipped]
	ok_button_text="应用到 %d 层"%jobs.size()
	get_ok_button().disabled=jobs.is_empty()

func commit():
	if not jobs.is_empty():
		host.remember()
		for job in jobs:
			var layer=host.r.layers[job[0]]
			layer[job[1]]=job[2]
			if job[1]=="opacity":layer.base_opacity=job[2]
		host.panels.stale=true
		host.refresh("已更新 %d 个图层"%jobs.size())
	host.close_dialog(self)
