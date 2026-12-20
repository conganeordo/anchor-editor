extends ConfirmationDialog
const Player=preload("res://addons/anchor/playback/anchor_player.gd")
const Effects=preload("res://addons/anchor/rendering/effects.gd")
const Fields=[["amount","强度",-5000,5000,0.1],["cycles","周期",1,100,1],["damping","阻尼",0.01,5,0.01],["x","延迟 · 帧",0,120,0.25],["y","范围 · px",0.1,10000,1]]
var host
var inputs={}
var layers=ItemList.new()
var preset=OptionButton.new()
var actor=Player.new()
var reset_stack=CheckBox.new()
var original=[]
var preview

static func open(e):
	var d=load("res://editor/animation/secondary.gd").new()
	e.add_child(d)
	d.build(e)
	return d

func build(e):
	host=e
	e.playing=false
	e.dialog_open=true
	title="二次运动 · 选定图层共享本次参数"
	ok_button_text="应用"
	cancel_button_text="取消"
	dialog_hide_on_ok=false
	var box=HBoxContainer.new()
	add_child(box)
	var col=VBoxContainer.new()
	box.add_child(col)
	layers.select_mode=ItemList.SELECT_MULTI
	layers.custom_minimum_size=Vector2(258,140)
	col.add_child(layers)
	var ids=e.stage.multi.duplicate()
	if ids.is_empty() and e.stage.active>=0: ids.append(e.stage.active)
	preview=e.Doc.decode(e.Doc.encode(e.r))
	for i in e.r.layers.size():
		var l=e.r.layers[i]
		var blocked=l.get("locked",false) or l.get("seams",[]).any(func(s):return s.get("mode")=="shared" and not s.get("disabled",false))
		layers.add_item(l.title)
		layers.set_item_disabled(i,blocked)
		if not blocked and (i==e.stage.selected if ids.is_empty() else l.ids.any(func(k):return k in ids)):
			layers.select(i,false)
		original.append(l.get("effects",[]).duplicate(true))
	for id in Effects.SECONDARY: preset.add_item(id)
	col.add_child(preset)
	for spec in Fields:
		var row=HBoxContainer.new()
		col.add_child(row)
		var label=Label.new()
		label.text=spec[1]
		label.custom_minimum_size.x=108
		row.add_child(label)
		var field=SpinBox.new()
		field.min_value=spec[2]
		field.max_value=spec[3]
		field.step=spec[4]
		field.custom_minimum_size.x=140
		row.add_child(field)
		inputs[spec[0]]=field
		field.value_changed.connect(update_preview.unbind(1))
	reset_stack.text="清除所选层的二次运动及其轨道"
	col.add_child(reset_stack)
	var reset=Button.new()
	reset.text="恢复默认参数"
	reset.pressed.connect(defaults)
	col.add_child(reset)
	var canvas=ColorRect.new()
	canvas.custom_minimum_size=Vector2(440,412)
	canvas.color=Color("18181e")
	canvas.clip_contents=true
	box.add_child(canvas)
	canvas.add_child(actor)
	actor.position=canvas.custom_minimum_size/2+e.stage.pan*0.5
	actor.view.zoom=e.stage.zoom*0.5
	actor.playing=true
	layers.multi_selected.connect(update_preview.unbind(2))
	preset.item_selected.connect(defaults.unbind(1))
	reset_stack.toggled.connect(update_preview.unbind(1))
	confirmed.connect(commit)
	canceled.connect(e.close_dialog.bind(self))
	defaults()
	popup_centered()

func defaults():
	var fx=Effects.create(Effects.SECONDARY[preset.selected])
	for k in inputs: inputs[k].set_value_no_signal(fx[k])
	reset_stack.set_pressed_no_signal(false)
	update_preview()

func update_preview():
	if not preview:
		get_ok_button().disabled=true
		return
	var selected=layers.get_selected_items()
	var fx=Effects.create(Effects.SECONDARY[preset.selected])
	for k in inputs: fx[k]=inputs[k].value
	for i in original.size():
		var stack=original[i].duplicate(true)
		if i in selected:
			if reset_stack.button_pressed:
				stack=stack.filter(func(item):return item.id not in Effects.SECONDARY)
			else: stack.append(fx.duplicate(true))
		preview.layers[i].effects=stack
	var t=preview.cursor if actor.view.rig else host.frame
	preview.native.frozen=false
	get_ok_button().disabled=selected.is_empty() or not actor.install(preview)
	if actor.view.rig: actor.seek(t)

func commit():
	if get_ok_button().disabled: return
	host.remember()
	for i in layers.get_selected_items():
		host.r.layers[i].effects=preview.layers[i].effects.duplicate(true)
	host.timeline.detach()
	host.timeline.copied.clear()
	host.seek(host.frame)
	host.close_dialog(self)
