extends RefCounted
## Render a snapshot, never the editable rig. Every run owns a new directory.
const Settings=preload("res://addons/anchor/rendering/render_settings.gd")
const Stage=preload("res://addons/anchor/rendering/stage.gd")
const Bake=preload("res://editor/export/bake.gd")
const Rig=preload("res://addons/anchor/rigging/rig.gd")
signal progress(text,fraction)
var cancelled=false
var folder=""
var path=""
var problem=""
var completed=0
var rig
var config
var fmt
var count
var camera
var sheet
var save_sequence=true
var include_markers=false

func _init(source,format,settings,title=""):
	rig=Rig.new()
	rig.native.frozen=true
	rig.mode=source.mode
	rig.points=source.points.duplicate(true)
	rig.layers=source.layers.duplicate(true)
	rig.current=source.current if title=="" else title
	rig.clips={rig.current:source.clips[rig.current].duplicate(true)}
	config=settings.duplicate()
	fmt=format

func cancel():
	cancelled=true

func run(host,parent):
	problem=Settings.validate(config,rig.duration)
	if not problem.is_empty(): return false
	if fmt not in ["png","webp","gif","mp4","motion"]:
		problem="不支持的输出格式"
		return false
	if fmt=="mp4" and (config.width%2 or config.height%2):
		problem="MP4 的宽和高必须为偶数"
		return false
	if not rig.layers.any(func(l): return l.visible):
		problem="请先显示至少一个图层"
		return false
	count=Settings.limit(config,rig.duration)-config.start
	camera=Settings.bounds(config)
	var slug=Time.get_datetime_string_from_system(false,true).replace(":","").replace(" ","_")
	for i in 100:
		var candidate=parent.path_join("Anchor_"+slug+("_%02d"%i if i else ""))
		if DirAccess.dir_exists_absolute(candidate): continue
		if DirAccess.make_dir_absolute(candidate)==OK: folder=candidate
		break
	if folder.is_empty():
		problem="无法创建新的输出目录"
		return false
	if fmt=="motion":
		return await bake(host)
	if not await sequence(host): return false
	if fmt=="png":
		path=folder
		return true
	return await transcode(host)

func bake(host):
	path=folder.path_join("clip.motion.json")
	var f=Bake.start(rig,path,config.start,count,include_markers)
	if not f:
		problem="动作文件创建失败"
		return false
	for i in count:
		if cancelled: break
		if not Bake.append(f,rig,config.start+i,config.start):
			problem="写入动作帧失败，请检查磁盘空间"
			break
		completed+=1
		if i%6==0:
			progress.emit("烘焙网格  %d / %d"%[completed,count],float(completed)/count)
			await host.get_tree().process_frame
	if cancelled or not problem.is_empty():
		f.close()
		DirAccess.remove_absolute(path+".tmp")
		return false
	if not Bake.finish(f,path):
		problem="无法完成动作包写入"
		return false
	return true

func sequence(host):
	var vp=SubViewport.new()
	vp.size=Vector2i(config.width,config.height)
	vp.transparent_bg=true
	vp.disable_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	host.add_child(vp)
	var canvas=Stage.new()
	vp.add_child(canvas)
	canvas.size=Vector2(vp.size)
	canvas.zoom=config.height/float(config.view_height)
	canvas.pan=-camera.get_center()*canvas.zoom
	canvas.clean=true
	canvas.rig=rig
	for i in count:
		if cancelled: break
		rig.sample(config.start+i,1.0,false,false,true)
		canvas.refresh()
		progress.emit("渲染  %d / %d   ·   %d × %d"%[i+1,count,config.width,config.height],float(i)/count)
		await RenderingServer.frame_post_draw
		if cancelled: break
		var img=vp.get_texture().get_image()
		if not img or img.is_empty() or img.get_size()!=vp.size:
			problem="图形设备没有返回所需尺寸的帧"
			break
		if sheet and not sheet.push(img,rig,i):
			problem="写入图集失败 · "+folder
			break
		var err=img.save_png(folder.path_join("%04d.png"%i)) if save_sequence else OK
		if err!=OK:
			problem="写入第 %d 帧失败 · "%i+error_string(err)
			break
		completed+=1
	vp.queue_free()
	return not cancelled and problem.is_empty() and completed==count

func transcode(host):
	path=folder.path_join("animation."+fmt)
	var args=["-nostdin","-n","-loglevel","error","-framerate",str(rig.fps),"-i",folder.path_join("%04d.png")]
	var audio_path=""
	if fmt=="gif":
		args+=["-filter_complex","split[p][q];[p]palettegen[g];[q][g]paletteuse","-loop","0"]
	elif fmt=="webp": args+=["-c:v","libwebp_anim","-loop","0"]
	elif fmt=="mp4":
		if config.audio and rig.clips[rig.current].has("guide"):
			audio_path=folder.path_join("reference.mp3")
			var audio=FileAccess.open(audio_path,FileAccess.WRITE)
			if not audio:
				problem="无法写临时音轨"
				return false
			audio.store_buffer(Marshalls.base64_to_raw(rig.clips[rig.current].guide))
			audio.close()
			args+=["-ss",str(config.start/float(rig.fps)),"-i",audio_path,"-c:a","aac","-af","apad","-t",str(count/float(rig.fps))]
		args+=["-pix_fmt","yuv420p","-c:v","libx264","-movflags","+faststart"]
	progress.emit("编码 "+fmt.to_upper()+"   ·   PNG 已完成",1.0)
	var proc=OS.create_process("ffmpeg",args+[path])
	var code=-1
	if proc>0:
		while OS.is_process_running(proc):
			if cancelled:
				OS.kill(proc)
				break
			await host.get_tree().create_timer(0.1).timeout
		if not cancelled: code=OS.get_process_exit_code(proc)
	if not audio_path.is_empty(): DirAccess.remove_absolute(audio_path)
	if cancelled or code!=0 or not FileAccess.file_exists(path):
		if cancelled and FileAccess.file_exists(path): DirAccess.remove_absolute(path)
		problem="FFmpeg 编码未完成，PNG 已保留"
		return false
	return true
