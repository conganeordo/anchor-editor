extends SceneTree
## Capture the actual player viewport, in frame order from left to right.
const Player=preload("res://addons/anchor/playback/anchor_player.gd")
const CELL=96
const COLS=12
var folder="res://.local/workflow/"
var player=Player.new()
var failed=false

func _initialize():
	call_deferred("run")

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder+"review"))
	root.add_child(player)
	player.position=Vector2(root.size)*0.5
	player.playing=false
	for name in ["spider","chest","flag","assistant/capsule","prop/hose"]:
		var file=(folder if "/" in name else "res://examples/gallery/")+name+".anchor.json"
		if not player.load_file(ProjectSettings.globalize_path(file)):
			printerr("Missing ",file)
			quit(1)
			return
		player.scale=Vector2.ONE*(0.86 if "/" in name else 1.15)
		var clips=player.view.rig.clips.keys()
		var count=0
		for clip in clips:count+=player.view.rig.clips[clip].length
		var sheet=Image.create_empty(CELL*COLS,CELL*ceili(float(count)/COLS),false,Image.FORMAT_RGB8)
		var index=0
		print(name," ",clips," ",count," frames")
		for clip in clips:
			if not player.play_clip(clip):failed=true
			player.pause()
			for t in player.view.rig.duration:
				player.seek(t)
				await capture(sheet,index)
				index+=1
		if sheet.save_png(folder+"review/"+name.get_file()+".png")!=OK:failed=true
		if clips.size()>1:
			var blend=Image.create_empty(CELL*COLS,CELL,false,Image.FORMAT_RGB8)
			for i in COLS:
				if i==0 or i==4:player.play_clip(clips[0 if i==0 else mini(2,clips.size()-1)],0.15)
				player.pause()
				player.advance(1.0/48)
				await capture(blend,i)
			if blend.save_png(folder+"review/"+name.get_file()+"-interrupt.png")!=OK:failed=true
	if not failed:print("PASS player review sheets")
	quit(int(failed))

func capture(sheet,index):
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image().get_region(Rect2i(Vector2i(player.position)-Vector2i(218,218),Vector2i(436,436)))
	im.convert(Image.FORMAT_RGB8)
	im.resize(CELL,CELL,Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(im,Rect2i(0,0,CELL,CELL),Vector2i(index%COLS,floori(float(index)/COLS))*CELL)
