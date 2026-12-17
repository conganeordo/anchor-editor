extends Node2D
## A host project using only the scripts under addons/anchor and two data files.
var project=preload("res://addons/anchor/playback/anchor_player.gd").new()
var motion=preload("res://addons/anchor/playback/motion_player.gd").new()
var running=true
var speed=1.0

func caption(text,at,size=17):
	var label=Label.new()
	label.text=text
	label.position=at
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",Color("72e2c2"))
	add_child(label)

func _ready():
	add_child(project)
	add_child(motion)
	project.position=Vector2(256,278)
	motion.position=Vector2(768,278)
	project.pause()
	motion.pause()
	if not project.load_file("res://samples/lamp.anchor.json") or not motion.load_file("res://samples/lamp.motion.json"):
		print("FAIL load player examples")
		get_tree().quit(1)
		return
	caption("ANCHOR    /    Editable project",Vector2(95,35),22)
	caption("ANCHOR    /    Baked motion",Vector2(625,35),22)
	caption("SPACE   Play / Pause           R   Reverse           LEFT / RIGHT   Step           HOME   Restart",Vector2(112,514))
	if "--snapshot" in OS.get_cmdline_user_args():
		running=false
		project.seek(24)
		motion.seek(24)
		await RenderingServer.frame_post_draw
		var image=get_viewport().get_texture().get_image()
		image.save_png("res://comparison.png")
		var left=image.get_region(Rect2i(0,80,512,430))
		var right=image.get_region(Rect2i(512,80,512,430))
		var metrics=left.compute_image_metrics(right,false)
		print("Godot render comparison ",metrics)
		if metrics["mean"]>0.0001:
			print("FAIL texture filtering")
			get_tree().quit(1)
			return
		get_tree().quit()
		return
	if "--check" in OS.get_cmdline_user_args():
		for t in motion.data.frames.size():
			project.seek(t)
			motion.seek(t)
			for i in project.view.rig.layers.size():
				var layer=project.view.rig.layers[i]
				var reference=motion.data.frames[t][i]
				if project.view.geo[i]!=reference.xy or layer.variant!=reference.variant:
					print("FAIL player mismatch ",t," / ",i)
					get_tree().quit(1)
					return
		print("PASS isolated Godot player project / ",motion.data.frames.size()," frames")
		get_tree().quit()

func _process(dt):
	if running:
		project.advance(dt*speed)
		motion.advance(dt*speed)

func _unhandled_key_input(ev):
	if not ev is InputEventKey or not ev.pressed: return
	match ev.keycode:
		KEY_SPACE: running=not running
		KEY_R: speed=-speed
		KEY_HOME:
			project.seek(0)
			motion.seek(0)
		KEY_LEFT,KEY_RIGHT:
			running=false
			var t=posmod(roundi(motion.cursor)+(1 if ev.keycode==KEY_RIGHT else -1),motion.data.frames.size())
			project.seek(t)
			motion.seek(t)
