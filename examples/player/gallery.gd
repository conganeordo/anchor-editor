extends Node2D
const Player=preload("res://addons/anchor/playback/anchor_player.gd")
const SETS=[["spider","idle","run"],["chest","open","close"],["flag","breeze","gust"]]
var actors=[]
var sides=[0,0,0]
var check_mode=false
var errors=[]

func _ready():
	check_mode="--trace" in OS.get_cmdline_user_args()
	for i in SETS.size():
		var names=SETS[i]
		var actor=Player.new()
		actor.playing=false
		actor.loop=i!=1
		add_child(actor)
		actor.position=Vector2(175+i*337,300)
		if not actor.load_file("res://samples/"+names[0]+".anchor.json"):
			get_tree().quit(1)
			return
		actors.append(actor)
		actor.play_clip(names[1])
		var button=Button.new()
		button.position=Vector2(41+i*337,456)
		button.size=Vector2(268,42)
		button.text="%d    %s   /   %s"%[i+1,names[1],names[2]]
		button.pressed.connect(toggle.bind(i))
		add_child(button)
		var heading=Label.new()
		heading.text=names[0].to_upper()
		heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		heading.position=Vector2(41+i*337,64)
		heading.size.x=268
		heading.add_theme_font_size_override("font_size",21)
		add_child(heading)
		if check_mode: trace(actor,names)
	if "--gallery-snapshot" in OS.get_cmdline_user_args():
		for actor in actors:
			actor.set_process(false)
			actor.seek(12)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://gallery.png")
		get_tree().quit()
	if check_mode:
		if errors.is_empty(): print("PASS gallery transitions and events")
		else: print("FAIL ",errors)
		get_tree().quit(0 if errors.is_empty() else 1)

func toggle(i):
	sides[i]=1-sides[i]
	actors[i].play_clip(SETS[i][1+sides[i]],0.25)

func _unhandled_key_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1,KEY_2,KEY_3]:
		toggle(event.keycode-KEY_1)

func trace(actor,names):
	actor.set_process(false)
	var events=[]
	actor.animation_event.connect(func(marker): events.append(marker))
	var records=[]
	var fixed=actor.view.geo[0].duplicate()
	var starts=actor.view.rig.points[0].p
	var moved=false
	if actor.play_clip("missing"): errors.append("accepted unknown clip")
	for cmd in [[1,0.0,53],[2,0.25,2],[1,0.25,3],[2,0.25,53],[1,0.25,52]]:
		var previous=actor.view.geo.duplicate(true)
		actor.play_clip(names[cmd[0]],cmd[1])
		if events!=[names[cmd[0]]+".enter"]: errors.append("entry")
		if cmd[1]>0 and previous!=actor.view.geo: errors.append("jump on interrupt "+names[0])
		for j in range(cmd[2]+1):
			if j>0 and actor.playing: actor.advance(1.0/24)
			if names[0]!="spider":
				if actor.view.geo[0]!=fixed or actor.view.rig.points[0].p!=starts: errors.append("base drift")
			if j>0 and actor.view.geo!=previous: moved=true
			var pins=[]
			for pin in actor.view.rig.points: pins.append([pin.p.x,pin.p.y])
			var layers=[]
			for i in actor.view.geo.size():
				var xy=[]
				for v in actor.view.geo[i]: xy.append([v.x,v.y])
				var l=actor.view.rig.layers[i]
				layers.append([l.get("opacity",1.0),l.variant,xy])
			records.append({"pins":pins,"clip":names[cmd[0]] if j==0 else "","fade":cmd[1],"events":events.duplicate(),"layers":layers,"frame":actor.view.rig.cursor,"playing":actor.playing})
			events.clear()
		if not actor.loop and cmd[2]>18 and actor.playing: errors.append("did not stop")
	if not moved: errors.append("static sample")
	if not actor.loop and actor.view.rig.layers[1].turn!=-68.0: errors.append("wrong end pose")
	actor.seek(10)
	actor.speed=-2.0
	actor.advance(1.0/24)
	if actor.view.rig.cursor!=8: errors.append("reverse speed")
	var file=FileAccess.open("res://"+names[0]+".trace.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(records))
