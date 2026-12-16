extends Node2D
## Attach this script to a Node2D. Supply a saved .anchor.json file.
@export_file("*.json") var source: String
@export var playing=true
@export var speed=1.0
var view=preload("res://stage.gd").new()

func _ready():
	view.clean=true
	view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(view)
	if source!="": load_file(source)

func load_file(path):
	var rig=preload("res://document.gd").decode(FileAccess.get_file_as_string(path))
	if rig==null: return false
	view.rig=rig
	seek(0)
	return true

func seek(frame):
	if not view.rig: return
	view.rig.sample(clampf(frame,0,48))
	view.refresh()

func _process(delta):
	if playing and view.rig:
		seek(fposmod(view.rig.cursor+delta*24*speed,48))
