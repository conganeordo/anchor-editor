extends Node2D
## Attach this script to a Node2D. Supply a saved .anchor.json file.
@export_file("*.json") var source: String
@export var playing=true
@export var speed=1.0
signal animation_event(event_name)

var transition={}
var fade_duration=0.0
var fade_time=0.0

func play_clip(title,fade_seconds=0.0):
	if not view.rig or not view.rig.clips.has(title): return false
	transition=view.rig.pose()
	fade_duration=maxf(0,fade_seconds)
	fade_time=0.0
	view.rig.current=title
	seek(0)
	playing=true
	return true

var skin=""

func set_skin(title):
	if not view.rig or (title!="" and title not in view.rig.skin_names()): return false
	skin=title
	seek(view.rig.cursor)
	return true

var view=preload("res://stage.gd").new()

func _ready():
	view.clean=true
	view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(view)
	if source!="": load_file(source)

func load_file(path):
	var rig=preload("res://document.gd").decode(FileAccess.get_file_as_string(path))
	if rig==null: return false
	transition={}
	view.rig=rig
	seek(0)
	return true

func seek(frame):
	if not view.rig: return
	view.rig.sample(clampf(frame,0,view.rig.duration))
	if not transition.is_empty() and fade_time<fade_duration:
		for j in view.rig.points.size():
			view.rig.points[j].p=transition.p[j].lerp(view.rig.points[j].p,fade_time/fade_duration)
		view.rig.solve(-1,Vector2.ZERO)
	if skin!="":
		for l in view.rig.layers:
			if l.get("skins",{}).has(skin): l.variant=l.skins[skin]
	view.refresh()

func _process(delta):
	if playing and view.rig:
		var r=view.rig
		var old=r.cursor
		var next=fposmod(old+delta*r.fps*speed,r.duration)
		for event in r.clips[r.current].events:
			var crossed=(old<event.t and event.t<=next) if old<=next else (old<event.t or event.t<=next)
			if crossed and speed>0: animation_event.emit(event.name)
		fade_time+=delta
		seek(next)
