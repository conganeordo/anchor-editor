extends SceneTree

const Editable=preload("res://addons/anchor/playback/anchor_player.gd")
const Baked=preload("res://addons/anchor/playback/motion_player.gd")
var errors=[]
var players=[]
var delivered=[[],[]]
var elapsed_start=0
var seconds=0
var ticks=0
var last_min=-1
var high_water=0
var event_total=0
var ready=false
var max_cursor_diff=0.0
var base_memory=0
var output
var step_limit=180

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): seconds=clampi(int(arg.split("=")[1]),0,7200)
	if seconds>0: Engine.max_fps=30
	call_deferred("begin")

func check(value,context):
	if not value and errors.size()<8: errors.append(context)

func cursor(i):
	return players[0].view.rig.cursor if i==0 else players[1].cursor

func check_transition():
	var actor=Editable.new()
	root.add_child(actor)
	actor.set_process(false)
	actor.playing=false
	if not actor.load_file("res://examples/gallery/chest.anchor.json"):
		check(false,"chest project")
		return
	var r=actor.view.rig
	var l=r.layers[1]
	l.assets.append(l.assets[0])
	for name in ["open","close"]:
		var a=name=="open"
		for pair in [["turn",350.0 if a else 10.0],["opacity",1.0 if a else 0.0],["magnify",1.0 if a else 2.0],["variant",0 if a else 1]]:
			var track=r.Motion.track(l,name,pair[0],true)
			track.clear()
			r.Motion.put(track,0,pair[1],"step")
	actor.play_clip("open")
	actor.play_clip("close",1.0)
	actor.advance(0.25)
	check(l.variant==0,"hold outgoing texture")
	actor.advance(0.25)
	check(l.variant==1 and l.opacity==0.5 and l.magnify==1.5 and l.turn==360,"halfway shortest arc")
	var mid=actor.view.geo.duplicate(true)
	check(not actor.play_clip("missing"),"reject unknown clip")
	actor.play_clip("open",0.25)
	check(mid==actor.view.geo,"interrupted transform")
	actor.loop=false
	actor.play_clip("close",10.0)
	actor.advance(1.0)
	check(not actor.playing and l.opacity==0.0,"end pose wins over long transition")
	actor.queue_free()

func begin():
	check_transition()
	var dir="res://.local/workflow/"
	players=[Editable.new(),Baked.new()]
	for i in 2:
		var player=players[i]
		root.add_child(player)
		player.set_process(false)
		player.playing=false
		player.animation_event.connect(receive.bind(i))
		var path=dir+("工作灯.anchor.json" if i==0 else "lamp.motion.json")
		if not player.load_file(path):
			print("FAIL create fixtures using workflow.gd -- --export-workflow first")
			quit(1)
			return
	var markers=[{"t":24,"name":"shade"},{"t":0,"name":"start"},{"t":48,"name":"finish"},{"t":12,"name":"bend"}]
	players[0].view.rig.clips.values()[0].events=markers
	players[1].data.events=markers
	for i in 2:
		var p=players[i]
		p.seek(6)
		p.advance(4.5)
		check(delivered[i]==["bend","shade","finish","start","bend","shade","finish","start","bend"],"two wraps forward "+str(delivered[i]))
		delivered[i].clear()
		p.speed=-1
		p.advance(2.75)
		check(delivered[i]==["bend","start","finish","shade","bend","start","finish"],"reverse "+str(delivered[i]))
		p.stop()
		p.loop=false
		p.speed=1
		delivered[i].clear()
		p.play()
		check(delivered[i]==["start"],"restart must emit zero once")
		p.pause()
		p.play(false)
		check(delivered[i]==["start"],"resume must not duplicate zero")
		delivered[i].clear()
		p.advance(3.0)
		check(not p.playing and delivered[i]==["bend","shade","finish"],"single play")
		p.loop=true
		p.play()
		delivered[i].clear()
	var a=players[0]
	var l=a.view.rig.layers[4]
	l.skins={"warm":1}
	check(a.set_skin("warm") and l.variant==1,"override")
	check(a.set_skin("") and l.variant==0,"restore")
	base_memory=OS.get_static_memory_usage()
	elapsed_start=Time.get_ticks_msec()
	if seconds>0:
		output=FileAccess.open("res://.local/playback-soak.csv",FileAccess.WRITE)
		output.store_line("elapsed_seconds,updates,events,memory_bytes,peak_bytes,max_cursor_diff,failures")
	ready=true

func receive(name,i):
	delivered[i].append(name)

func _process(_dt):
	if not ready: return false
	var elapsed=(Time.get_ticks_msec()-elapsed_start)/1000.0
	var block=int(ticks/401)%5
	var speed=[1.0,2.0,0.25,-1.0,0.0][block]
	var dt=[1.0/30.0,1.0/60.0,1.0/24.0,1.0/12.0,0.05][ticks%5]
	if ticks%401==0: dt=4.03
	for p in players:
		p.speed=speed
		if ticks%73==0: p.seek((ticks*71)%48)
		p.advance(dt)
	var diff=absf(cursor(0)-cursor(1))
	max_cursor_diff=maxf(max_cursor_diff,diff)
	check(diff<0.00001,"cursor at tick "+str(ticks))
	check(delivered[0]==delivered[1],"marker delivery "+str(ticks))
	event_total+=delivered[0].size()
	for arr in delivered: arr.clear()
	ticks+=1
	if ticks%30==0: high_water=maxi(high_water,OS.get_static_memory_usage())
	if last_min!=int(elapsed/60.0):
		last_min=int(elapsed/60.0)
		log_row(elapsed)
	if not errors.is_empty() or (ticks>=step_limit if seconds==0 else elapsed>=seconds):
		log_row(elapsed)
		for item in errors: print("FAIL ",item)
		if errors.is_empty(): print("PASS playback consistency: ",ticks," updates, ",event_total," events")
		quit(0 if errors.is_empty() else 1)
	return false

func log_row(elapsed):
	var memory=OS.get_static_memory_usage()
	var line="%.2f,%d,%d,%d,%d,%.9f,%d"%[elapsed,ticks,event_total,memory,maxi(memory,high_water),max_cursor_diff,errors.size()]
	if output:
		output.store_line(line)
		output.flush()
	print(line)
