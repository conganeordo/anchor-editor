extends ConfirmationDialog

const Player=preload("res://addons/anchor/playback/anchor_player.gd")
var host
var actor
var reference=OptionButton.new()
var axes=OptionButton.new()
var scrub=HSlider.new()
var authored=CheckBox.new()
var info=Label.new()

static func open(editor):
	var dialog=load("res://editor/animation/travel_dialog.gd").new()
	dialog.build(editor)

func build(editor):
	host=editor
	var clip=host.r.clips[host.r.current]
	var saved=clip.get("in_place",{})
	var rig=host.Doc.decode(host.Doc.encode(host.r))
	if not rig:
		free()
		return
	host.playing=false
	host.dialog_open=true
	title="整体位移 · "+host.r.current
	name="ClipTravel"
	host.add_child(self)
	ok_button_text="应用"
	cancel_button_text="取消"
	var body=VBoxContainer.new()
	add_child(body)
	var controls=HBoxContainer.new()
	body.add_child(controls)
	for name_text in ["保留位移","原地 · 水平","原地 · 垂直","原地 · 水平和垂直"]:
		axes.add_item(name_text)
	controls.add_child(axes)
	reference.fit_to_longest_item=false
	reference.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in rig.points.size():
		reference.add_item("#%d · %s"%[i+1,rig.points[i].get("title","锚点")])
	controls.add_child(reference)
	if not rig.points.is_empty(): reference.select(saved.get("pin",maxi(0,host.stage.active)))
	axes.select(0 if saved.is_empty() else int(saved.x)+2*int(saved.y))
	axes.disabled=rig.points.is_empty()
	var canvas=ColorRect.new()
	canvas.color=Color("151518")
	canvas.clip_contents=true
	canvas.custom_minimum_size=Vector2(530,300)
	body.add_child(canvas)
	actor=Player.new()
	actor.playing=false
	canvas.add_child(actor)
	actor.install(rig)
	actor.view.zoom=host.stage.zoom*minf(530.0/host.stage.size.x,300.0/host.stage.size.y)
	actor.position=Vector2(265,150)+host.stage.pan*actor.view.zoom/host.stage.zoom
	scrub.max_value=rig.duration
	scrub.value=host.frame
	scrub.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var bottom=HBoxContainer.new()
	body.add_child(bottom)
	bottom.add_child(scrub)
	authored.text="对照原始位移"
	bottom.add_child(authored)
	body.add_child(info)
	reference.item_selected.connect(func(_i): configure())
	axes.item_selected.connect(func(_i): configure())
	scrub.value_changed.connect(func(_t):preview())
	authored.toggled.connect(func(_on):preview())
	confirmed.connect(apply_settings)
	canceled.connect(host.close_dialog.bind(self))
	configure()
	popup_centered()

func configure():
	reference.disabled=axes.selected==0
	var rig=actor.view.rig
	if rig==null: return
	set_rule(rig.clips[rig.current])
	rig.native.clear()
	preview()

func set_rule(clip):
	if axes.selected<=0 or reference.selected<0:
		clip.erase("in_place")
	else:
		clip.in_place={"pin":reference.selected,"x":bool(axes.selected&1),"y":bool(axes.selected&2)}

func preview():
	actor.show_authored_motion=authored.button_pressed
	actor.seek(scrub.value)
	info.text="第 %d 帧 · 以第 0 帧为参考。选一个代表整体移动的锚点。"%scrub.value

func apply_settings():
	var clip=host.r.clips[host.r.current]
	var before=clip.get("in_place",{}).duplicate()
	var next={"in_place":before}
	set_rule(next)
	if before!=next.get("in_place",{}):
		host.remember()
		set_rule(clip)
	host.close_dialog(self)
	host.refresh("已应用片段位移设置")
