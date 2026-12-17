extends RefCounted

const Player=preload("res://addons/anchor/playback/anchor_player.gd")

static func open(host):
	host.playing=false
	host.dialog_open=true
	var dialog=AcceptDialog.new()
	dialog.name="TransitionPreview"
	dialog.title="片段过渡 · 点击播放按钮可随时切换"
	dialog.ok_button_text="关闭"
	host.add_child(dialog)
	var body=VBoxContainer.new()
	dialog.add_child(body)
	var canvas=ColorRect.new()
	canvas.color=Color("141418")
	canvas.clip_contents=true
	canvas.custom_minimum_size=Vector2(532,320)
	body.add_child(canvas)
	var actor=Player.new()
	actor.name="PreviewPlayer"
	canvas.add_child(actor)
	actor.view.rig=host.Doc.decode(host.Doc.encode(host.r))
	for clip in actor.view.rig.clips.values():
		if not clip.has("rest"): clip.rest=actor.view.rig.pose()
	actor.view.zoom=host.stage.zoom*minf(532.0/host.stage.size.x,320.0/host.stage.size.y)
	actor.position=Vector2(266,160)+host.stage.pan*actor.view.zoom/host.stage.zoom
	var controls=HBoxContainer.new()
	body.add_child(controls)
	var seconds=SpinBox.new()
	seconds.max_value=5
	seconds.step=0.05
	seconds.value=0.25
	seconds.suffix="秒"
	controls.add_child(seconds)
	var loop=CheckBox.new()
	loop.text="循环"
	loop.button_pressed=true
	loop.toggled.connect(func(on): actor.loop=on)
	controls.add_child(loop)
	var names=host.r.clips.keys()
	for side in 2:
		var pick=OptionButton.new()
		pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		pick.fit_to_longest_item=false
		for title in names: pick.add_item(title)
		pick.select((names.find(host.r.current)+side)%names.size())
		controls.add_child(pick)
		var button=Button.new()
		button.text="播放 A" if side==0 else "播放 B"
		button.pressed.connect(func(): actor.play_clip(names[pick.selected],seconds.value))
		controls.add_child(button)
	actor.play_clip(host.r.current)
	dialog.canceled.connect(host.close_dialog.bind(dialog))
	dialog.confirmed.connect(host.close_dialog.bind(dialog))
	dialog.popup_centered()
